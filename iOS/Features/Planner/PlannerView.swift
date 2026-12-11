import EVAKit
import EVAUI
import SwiftUI

/// Reiseplaner (Port von TripPlannerView.vue).
struct PlannerView: View {
    @Environment(SettingsStore.self) private var settings
    @Environment(LocationService.self) private var location
    @State private var model = PlannerModel()
    @State private var picking: Field?

    enum Field: Identifiable { case origin, destination; var id: Self { self } }

    var body: some View {
        NavigationStack {
            List {
              Group {
                Section {
                    stationRow("Von", model.origin, .origin)
                    stationRow("Nach", model.destination, .destination)
                    Button { model.swap() } label: {
                        Label("Tauschen", systemImage: "arrow.up.arrow.down").frame(minHeight: 44)
                    }
                    .disabled(model.origin == nil && model.destination == nil)
                    if let home = settings.homeStop {
                        Button {
                            Task { await model.takeMeHome(home: home, coordinate: location.coordinate,
                                                          denied: location.status == .denied) }
                        } label: {
                            HStack {
                                Label("Nach Hause (\(home.stopName))", systemImage: "house.fill")
                                if model.homeLoading { Spacer(); ProgressView() }
                            }
                            .frame(minHeight: 44)
                        }
                        .disabled(model.homeLoading)
                    }
                }
                Section {
                    Picker("Zeit gilt für", selection: $model.arrival) {
                        Text("Abfahrt").tag(false)
                        Text("Ankunft").tag(true)
                    }
                    .pickerStyle(.segmented)
                    DatePicker("Zeitpunkt", selection: $model.date)
                        .environment(\.timeZone, EFA.timeZone)
                    Button { Task { await model.search() } } label: {
                        HStack { Spacer(); Text("Verbindungen suchen").bold(); Spacer() }.frame(minHeight: 44)
                    }
                    .disabled(!model.canSearch)
                }
                results
              }
              .listRowBackground(PWA.card)
            }
            .pwaScreen("Reiseplaner")
            .navigationDestination(for: Trip.self) { TripDetailView(trip: $0, origin: model.origin, destination: model.destination, date: model.date) }
            .sheet(item: $picking) { field in
                StationPicker(title: field == .origin ? "Von" : "Nach") { s in
                    if field == .origin { model.origin = s } else { model.destination = s }
                }
            }
            .onAppear { location.start() }
        }
    }

    private func stationRow(_ label: String, _ stop: StopResult?, _ field: Field) -> some View {
        Button { picking = field } label: {
            HStack {
                Text(LocalizedStringKey(label)).foregroundStyle(.secondary).frame(width: 48, alignment: .leading)
                Text(stop?.name ?? String(localized: "Haltestelle wählen"))
                    .foregroundStyle(stop == nil ? .secondary : .primary)
                Spacer()
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("\(label): \(stop?.name ?? String(localized: "nicht gewählt"))"))
        .accessibilityHint(Text("Zum Ändern doppeltippen"))
    }

    @ViewBuilder private var results: some View {
        if model.loading {
            Section { HStack { Spacer(); ProgressView("Suche Verbindungen…"); Spacer() } }
        } else if let error = model.error {
            Section { ErrorBox(error) { Task { await model.search() } } }
        } else if model.searched && model.trips.isEmpty {
            Section { Text("Keine Verbindungen gefunden").foregroundStyle(.secondary) }
        } else if !model.trips.isEmpty {
            Section("Verbindungen") {
                ForEach(model.trips) { trip in
                    NavigationLink(value: trip) { TripRow(trip: trip) }
                }
            }
        }
    }
}

struct TripRow: View {
    let trip: Trip

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text("\(trip.departure?.dateTime?.label ?? "–") → \(trip.arrival?.dateTime?.label ?? "–")")
                    .font(.system(size: 26, weight: .bold)).monospacedDigit()
                if let d = trip.departure?.dateTime, d.delayMinutes > 0 {
                    Text("+\(d.delayMinutes)").font(.caption.bold()).foregroundStyle(.red)
                }
                Spacer()
                if trip.hasDisruptions {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                        .accessibilityLabel(Text("Störungsmeldung"))
                }
            }
            HStack(spacing: 6) {
                ForEach(Array(trip.legs.enumerated()), id: \.offset) { _, leg in
                    if leg.isWalk {
                        Image(systemName: "figure.walk").foregroundStyle(.secondary)
                            .accessibilityLabel(Text("Fussweg"))
                    } else {
                        LineBadge(line: leg.line.isEmpty ? leg.modeLabel : leg.line, style: leg.style, minWidth: 36)
                    }
                }
            }
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            Text(summary).font(.caption).foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }

    private var summary: String {
        let changes = trip.changes
        let ch = changes == 0 ? String(localized: "Direkt") : String(localized: "\(changes) Umstieg(e)")
        return [trip.durationLabel, ch].compactMap { $0 }.joined(separator: " · ")
    }
}

#Preview {
    PlannerView()
        .environment(SettingsStore(persistence: .init(suiteName: "preview-planner")))
        .environment(LocationService())
}
