import EVAKit
import EVAUI
import SwiftUI

/// Reiseplaner (Port von TripPlannerView.vue): Kopfkarte mit Von/Nach, Zeit, Suchen; darunter Ergebniskarten.
struct PlannerView: View {
    @Environment(SettingsStore.self) private var settings
    @Environment(LocationService.self) private var location
    @State private var model = PlannerModel()

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 0) {
                    header.zIndex(1)
                    results.padding(.horizontal, 16).padding(.top, 16).padding(.bottom, 24)
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .toolbar(.hidden, for: .navigationBar)
            .pwaPage()
            .navigationDestination(for: Trip.self) { TripDetailView(trip: $0, origin: model.origin, destination: model.destination, date: model.date) }
            .onAppear { location.start() }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Reiseplaner").font(.system(size: 30, weight: .bold)).tracking(-0.4)
                .foregroundStyle(PWA.label).accessibilityAddTraits(.isHeader)
                .padding(.top, 4)

            VStack(spacing: 0) {
                StationField(label: "Von", placeholder: "Starthaltestelle", stop: $model.origin).zIndex(2)
                Divider().overlay(PWA.separator)
                StationField(label: "Nach", placeholder: "Zielhaltestelle", stop: $model.destination).zIndex(1)
            }
            .background(PWA.background, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(alignment: .trailing) {
                HStack(spacing: 6) {
                    roundButton("location", label: "Mein Standort als Start", busy: model.locationLoading) {
                        Task { await model.useLocationAsOrigin(coordinate: location.coordinate, denied: location.status == .denied) }
                    }
                    roundButton("arrow.up.arrow.down", label: "Start und Ziel tauschen") { model.swap() }
                    if let home = settings.homeStop {
                        roundButton("house", label: "Nach Hause: \(home.stopName)", busy: model.homeLoading) {
                            Task { await model.takeMeHome(home: home, coordinate: location.coordinate, denied: location.status == .denied) }
                        }
                    }
                }
                .padding(.trailing, 12)
            }

            HStack(spacing: 8) {
                HStack(spacing: 0) {
                    modeButton("Abfahrt", on: !model.arrival) { model.arrival = false }
                    modeButton("Ankunft", on: model.arrival) { model.arrival = true }
                }
                .padding(2)
                .background(PWA.background, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(PWA.separator))
                DatePicker("Datum", selection: $model.date, displayedComponents: .date).labelsHidden()
                DatePicker("Uhrzeit", selection: $model.date, displayedComponents: .hourAndMinute).labelsHidden()
                Button("Jetzt") { model.date = Date() }
                    .font(.system(size: 14.4, weight: .medium)).foregroundStyle(PWA.blue).frame(minHeight: 44)
            }
            .environment(\.timeZone, EFA.timeZone)
            .frame(maxWidth: .infinity, alignment: .leading)

            optionsRow
            routesRow

            Button { Task { await model.search() } } label: {
                Group {
                    if model.loading {
                        HStack(spacing: 8) { ProgressView().tint(.white); Text("Suche läuft…") }
                    } else { Text("Verbindungen suchen") }
                }
                .font(.system(size: 16, weight: .semibold)).foregroundStyle(.white)
                .frame(maxWidth: .infinity).padding(.vertical, 12)
                .background(PWA.blue, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .opacity(model.canSearch ? 1 : 0.4)
            }
            .disabled(!model.canSearch)

            if let e = model.homeError {
                Text(e).font(.system(size: 12)).foregroundStyle(.red).frame(maxWidth: .infinity)
            }
        }
        .padding(.horizontal, 16).padding(.bottom, 16)
        .padding(.top, 4)
        .pwaCard(radius: 24)
        .padding(.horizontal, 8)
    }

    /// Max. Umstiege und Umsteigetempo.
    private var optionsRow: some View {
        HStack(spacing: 8) {
            Menu {
                Picker("Umstiege", selection: $model.maxChanges) {
                    Text("Beliebig viele").tag(Int?.none)
                    Text("Direkt").tag(Int?.some(0))
                    Text("Höchstens 1").tag(Int?.some(1))
                    Text("Höchstens 2").tag(Int?.some(2))
                }
            } label: { chip("arrow.triangle.swap", model.maxChanges.map { $0 == 0 ? String(localized: "Direkt") : String(localized: "Max. \($0) Umstiege") } ?? String(localized: "Umstiege"), on: model.maxChanges != nil) }
            Menu {
                Picker("Umsteigetempo", selection: $model.changeSpeed) {
                    Text("Normal").tag(String?.none)
                    Text("Gemütlich").tag(String?.some("slow"))
                    Text("Zügig").tag(String?.some("fast"))
                }
            } label: { chip("figure.walk", model.changeSpeed == "slow" ? String(localized: "Gemütlich") : model.changeSpeed == "fast" ? String(localized: "Zügig") : String(localized: "Tempo"), on: model.changeSpeed != nil) }
            Spacer(minLength: 0)
            if let o = model.origin, let d = model.destination {
                let saved = settings.savedRoutes.contains { $0.from.id == o.id && $0.to.id == d.id }
                Button { settings.saveRoute(from: o, to: d) } label: {
                    chip(saved ? "star.fill" : "star", saved ? String(localized: "Gespeichert") : String(localized: "Route speichern"), on: saved)
                }
                .disabled(saved)
            }
        }
    }

    private func chip(_ symbol: String, _ title: String, on: Bool) -> some View {
        HStack(spacing: 4) {
            Image(systemName: symbol).font(.system(size: 12))
            Text(title).font(.system(size: 13, weight: .medium)).lineLimit(1)
        }
        .foregroundStyle(on ? PWA.blue : PWA.secondary)
        .padding(.horizontal, 10).frame(minHeight: 36)
        .background(PWA.background, in: Capsule())
    }

    /// Gespeicherte Routen als Ein-Tipp-Chips; Lange drücken zum Löschen.
    @ViewBuilder private var routesRow: some View {
        if !settings.savedRoutes.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(settings.savedRoutes) { r in
                        Button { Task { await model.use(r) } } label: { chip("star.fill", r.title, on: true) }
                            .contextMenu { Button("Route löschen", role: .destructive) { settings.removeRoute(id: r.id) } }
                    }
                }
            }
        }
    }

    private func roundButton(_ symbol: String, label: String, busy: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Group { if busy { ProgressView() } else { Image(systemName: symbol).font(.system(size: 15, weight: .semibold)) } }
                .foregroundStyle(PWA.blue).frame(width: 44, height: 44)
                .background(PWA.card, in: Circle())
                .overlay(Circle().stroke(PWA.separator))
                .shadow(color: .black.opacity(0.08), radius: 1.5, y: 1)
        }
        .disabled(busy)
        .accessibilityLabel(Text(label))
    }

    private func modeButton(_ title: LocalizedStringKey, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.system(size: 14.4, weight: on ? .semibold : .regular))
                .foregroundStyle(on ? PWA.blue : PWA.secondary)
                .padding(.horizontal, 12).frame(minHeight: 44)
                .background(on ? PWA.card : .clear, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    @ViewBuilder private var results: some View {
        if let error = model.error {
            ErrorBox(error) { Task { await model.search() } }
        } else if model.searched && !model.loading && model.trips.isEmpty {
            VStack(spacing: 12) {
                Image(systemName: "plus.circle").font(.system(size: 44, weight: .light)).opacity(0.4)
                Text("Keine Verbindungen gefunden.").font(.system(size: 15))
            }
            .foregroundStyle(PWA.secondary).frame(maxWidth: .infinity).padding(.vertical, 48)
        } else if !model.trips.isEmpty {
            VStack(spacing: 12) {
                ForEach(model.trips) { trip in
                    NavigationLink(value: trip) { TripRow(trip: trip) }.buttonStyle(.plain)
                }
                Button { Task { await model.loadLater() } } label: {
                    Text(model.loadingMore ? "Lädt…" : "Spätere Verbindungen")
                        .font(.system(size: 15, weight: .medium)).foregroundStyle(PWA.blue)
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .disabled(model.loadingMore)
            }
        } else if !model.searched && !model.loading {
            VStack(spacing: 4) {
                Image(systemName: "point.topleft.down.to.point.bottomright.curvepath").font(.system(size: 64, weight: .ultraLight))
                    .opacity(0.4).padding(.bottom, 12)
                Text("Wohin möchtest du?").font(.system(size: 15, weight: .medium))
                Text("Gib Start und Ziel ein, um Verbindungen zu finden.").font(.system(size: 13))
            }
            .foregroundStyle(PWA.secondary).multilineTextAlignment(.center).frame(maxWidth: .infinity).padding(.vertical, 56)
        }
    }
}

/// Eingabefeld mit Autocomplete-Dropdown und „Zuletzt verwendet" (Von/Nach-Felder der PWA).
struct StationField: View {
    let label: LocalizedStringKey
    let placeholder: LocalizedStringKey
    @Binding var stop: StopResult?
    var client: EFAClient = .live

    @Environment(SettingsStore.self) private var settings
    @State private var text = ""
    @State private var results: [StopResult] = []
    @State private var searching = false
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.system(size: 12, weight: .semibold)).tracking(0.5).textCase(.uppercase)
                .foregroundStyle(PWA.secondary)
            HStack {
                TextField(placeholder, text: $text)
                    .font(.system(size: 16)).foregroundStyle(PWA.label)
                    .focused($focused).autocorrectionDisabled().textInputAutocapitalization(.never)
                    .padding(.trailing, 100)
                if searching { ProgressView().controlSize(.small) }
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .topLeading) { dropdown.offset(y: 64) }
        .onChange(of: stop) { _, new in if let new, new.name != text { text = new.name } else if new == nil && !focused { } }
        .onChange(of: text) { _, new in if stop != nil && stop?.name != new { stop = nil } }
        .task(id: text) { await search() }
        .onAppear { if let stop { text = stop.name } }
    }

    @ViewBuilder private var dropdown: some View {
        if !results.isEmpty {
            list {
                ForEach(results.prefix(5)) { s in row(s, history: false) }
            }
        } else if focused && !searching && !settings.stationHistory.isEmpty {
            list {
                Text("Zuletzt verwendet").font(.system(size: 11, weight: .semibold)).tracking(0.5).textCase(.uppercase)
                    .foregroundStyle(PWA.secondary).padding(.horizontal, 16).padding(.vertical, 8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                ForEach(settings.stationHistory.prefix(5)) { s in Divider(); row(s, history: true) }
            }
        }
    }

    private func list<C: View>(@ViewBuilder _ c: () -> C) -> some View {
        VStack(spacing: 0, content: c)
            .background(PWA.card, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(PWA.separator))
            .shadow(color: .black.opacity(0.15), radius: 8, y: 4)
            .padding(.top, 4)
            .zIndex(10)
    }

    private func row(_ s: StopResult, history: Bool) -> some View {
        Button {
            settings.addToStationHistory(s)
            stop = s; text = s.name; results = []; focused = false
        } label: {
            HStack(spacing: 8) {
                if history { Image(systemName: "clock").font(.system(size: 14)).foregroundStyle(PWA.secondary) }
                Text(s.name).font(.system(size: 15, weight: .medium)).foregroundStyle(PWA.label)
                if !s.place.isEmpty { Text(s.place).font(.system(size: 13)).foregroundStyle(PWA.secondary) }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 16).frame(minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func search() async {
        let q = text.trimmingCharacters(in: .whitespaces)
        results = []
        guard stop == nil, q.count >= 2 else { searching = false; return }
        searching = true
        try? await Task.sleep(for: .milliseconds(350))
        guard !Task.isCancelled else { return }
        results = (try? await client.searchStops(q)) ?? []
        searching = false
    }
}

struct TripRow: View {
    let trip: Trip

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                time(trip.departure?.dateTime?.label, "Abfahrt", delay: trip.departure?.dateTime?.delayMinutes ?? 0)
                Image(systemName: "arrow.right").font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(PWA.secondary).padding(.bottom, 10)
                time(trip.arrival?.dateTime?.label, "Ankunft", delay: trip.arrival?.dateTime?.delayMinutes ?? 0)
                Spacer(minLength: 0)
                VStack(alignment: .trailing, spacing: 2) {
                    HStack(spacing: 8) {
                        if trip.hasDisruptions {
                            Image(systemName: "exclamationmark.triangle").font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(.yellow).accessibilityLabel(Text("Störungsmeldung"))
                        }
                        Text(trip.durationLabel ?? "–").font(.system(size: 15, weight: .semibold)).foregroundStyle(PWA.label)
                    }
                    Text(changesLabel).font(.system(size: 12)).foregroundStyle(PWA.secondary)
                }
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .bold)).foregroundStyle(PWA.secondary)
            }
            .padding(.horizontal, 16).padding(.top, 16).padding(.bottom, 12)

            Rectangle().fill(PWA.separator).frame(height: 0.5).padding(.horizontal, 16)

            FlowLayout(spacing: 8) {
                ForEach(Array(trip.legs.enumerated()), id: \.offset) { i, leg in
                    HStack(spacing: 6) {
                        if leg.isWalk {
                            Image(systemName: "figure.walk").font(.system(size: 16))
                            Text("Fussweg").font(.system(size: 13))
                        } else {
                            Text(leg.line.isEmpty ? "?" : leg.line).font(.system(size: 13, weight: .bold))
                                .foregroundStyle(leg.style.textColor)
                                .padding(.horizontal, 8).padding(.vertical, 2)
                                .background(leg.style.backgroundColor, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                            Text(leg.modeLabel).font(.system(size: 13, weight: .medium)).foregroundStyle(PWA.label)
                        }
                        if i < trip.legs.count - 1 {
                            Image(systemName: "arrow.right").font(.system(size: 9, weight: .bold)).foregroundStyle(PWA.secondary)
                        }
                    }
                    .foregroundStyle(leg.isWalk ? PWA.secondary : PWA.label)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 16).padding(.vertical, 12)
        }
        .pwaCard()
        .accessibilityElement(children: .combine)
    }

    private func time(_ t: String?, _ caption: LocalizedStringKey, delay: Int = 0) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(t ?? "–").font(.system(size: 26, weight: .bold)).monospacedDigit().foregroundStyle(PWA.label)
                if delay > 0 { Text("+\(delay)").font(.system(size: 13, weight: .semibold)).foregroundStyle(.orange) }
            }
            Text(caption).font(.system(size: 11)).tracking(0.5).textCase(.uppercase).foregroundStyle(PWA.secondary)
        }
    }

    private var changesLabel: String {
        let c = trip.changes
        return c == 0 ? String(localized: "Direkt") : c == 1 ? String(localized: "1 Umstieg") : String(localized: "\(c) Umstiege")
    }
}

#Preview {
    PlannerView()
        .environment(SettingsStore(persistence: .init(suiteName: "preview-planner")))
        .environment(LocationService())
}
