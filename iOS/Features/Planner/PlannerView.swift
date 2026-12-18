import EVAKit
import EVAUI
import SwiftUI

/// Reiseplaner (Port von TripPlannerView.vue): Kopfkarte mit Von/Nach, Zeit, Suchen; darunter Ergebniskarten.
struct PlannerView: View {
    @Environment(SettingsStore.self) private var settings
    @Environment(LocationService.self) private var location
    @State private var model = PlannerModel()
    /// Vom Widget gesetzt: sofort „Nach Hause" suchen.
    @Binding var goHome: Bool
    @State private var selected: Trip?      // geöffnete Verbindung (Route auf der Karte)
    @State private var board = DepartureBoard()
    @State private var wide = false
    /// Karte der gewählten Verbindung auf die ganze rechte Spalte vergrössert (Details ausgeblendet).
    @State private var mapExpanded = false
    /// Lage des Formulars in der Spalte: die Karte rechts übernimmt Höhe und Oberkante.
    @State private var formFrame = CGRect(x: 0, y: 56, width: 0, height: 280)   // iPad: Verbindungen links, Route und Details rechts

    var body: some View {
        GeometryReader { geo in
            let isWide = UIDevice.current.userInterfaceIdiom == .pad && geo.size.width > 700
            Group {
                if isWide {
                    let left = geo.size.width > geo.size.height ? 380 : min(480, geo.size.width * 0.5)
                    HStack(spacing: 0) {
                        singleColumn(wide: true).frame(width: left)
                        mapPane(landscape: geo.size.width > geo.size.height)
                    }
                } else { singleColumn(wide: false) }
            }
            .onChange(of: isWide, initial: true) { _, w in wide = w }
            .pwaPage()
        }
        .onChange(of: model.loading) { selected = nil }
        .onChange(of: selected?.id) { mapExpanded = false }
        .onAppear { location.start() }
        .task(id: goHome) {
            guard goHome else { return }
            defer { goHome = false }
            guard let home = settings.homeStop else { return }
            // Beim Kaltstart kommt der Standort verzögert: bis ca. 6 s warten.
            for _ in 0..<12 where location.coordinate == nil && location.status != .denied {
                try? await Task.sleep(for: .milliseconds(500))
            }
            await model.takeMeHome(home: home, coordinate: location.coordinate, denied: location.status == .denied)
        }
    }

    private var title: some View {
        Text("Reiseplaner").scaledFont(30, weight: .bold).tracking(-0.4)
            .foregroundStyle(PWA.label).accessibilityAddTraits(.isHeader)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 12)
    }

    private func dismissKeyboard() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }

    private func tripDetail(_ trip: Trip) -> some View {
        TripDetailView(trip: trip, origin: model.origin, destination: model.destination, date: model.date, embedded: wide)
    }

    /// Rechts: Umgebung bzw. Start→Ziel-Vorschau; bei gewählter Verbindung schrumpft die Karte zum Quadrat
    /// (Breite wie das Formular), darunter die Details.
    private func mapPane(landscape: Bool) -> some View {
        Group {
            if let trip = selected {
                VStack(spacing: 0) {
                    TripRouteMap(trip: trip)
                        .frame(width: landscape || mapExpanded ? nil : max(formFrame.width - 40, 0),
                               height: mapExpanded ? nil : formFrame.height)
                        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                        .pwaCard(radius: 24) // gleiche Karte (Glas, Schatten) wie das Formular
                        .overlay(alignment: .topTrailing) { expandButton }
                        .padding(.horizontal, 20)
                    if !mapExpanded { tripDetail(trip) }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .padding(.top, formFrame.minY)
                .overlay(alignment: .topTrailing) {
                    // Aktionen in der Titelzeile, auf Höhe von «Reiseplaner»
                    TripActions(trip: trip, origin: model.origin, destination: model.destination, date: model.date)
                        .labelStyle(.iconOnly).scaledFont(18, weight: .semibold)
                        .frame(height: formFrame.minY - 12, alignment: .center)
                        .padding(.trailing, 20).padding(.top, 8)
                }
                .padding(.bottom, mapExpanded ? 16 : 0)
                .ignoresSafeArea(edges: mapExpanded ? .bottom : [])
            } else {
                mapCard(Group {
                    if let o = model.origin, let d = model.destination { RoutePreviewMap(origin: o, destination: d) }
                    else {
                        StopsMapView(board: board, embedded: true) { stop, asOrigin in
                            if asOrigin { model.origin = stop } else { model.destination = stop }
                        }
                    }
                })
                .padding(.trailing, 16).padding(.top, 8).padding(.bottom, 16)
                .ignoresSafeArea(edges: .bottom)
            }
        }
    }

    private var expandButton: some View {
        Button { withMotion { mapExpanded.toggle() } } label: {
            Image(systemName: mapExpanded ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right")
                .scaledFont(15, weight: .semibold).foregroundStyle(PWA.blue)
                .frame(width: 44, height: 44).background(.regularMaterial, in: Circle())
        }
        .buttonStyle(.plain).padding(10)
        .accessibilityLabel(Text(mapExpanded ? "Karte verkleinern" : "Karte vergrössern"))
    }

    private func mapCard<M: View>(_ map: M) -> some View {
        map
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).stroke(.primary.opacity(0.08), lineWidth: 0.5))
    }

    private func singleColumn(wide: Bool) -> some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 0) {
                    title
                    header.zIndex(1)
                        .background(GeometryReader { g in
                            Color.clear.onChange(of: g.frame(in: .named("col")), initial: true) { _, f in formFrame = f }
                        })
                    results.padding(.horizontal, 20).padding(.top, 16).padding(.bottom, 110)
                }
                .readableColumn(wide ? 10_000 : 640)
                .coordinateSpace(name: "col")
            }
            .scrollDismissesKeyboard(.immediately)
            // Tipp irgendwo ausserhalb eines Felds schliesst die Tastatur
            .simultaneousGesture(TapGesture().onEnded { dismissKeyboard() })
            .toolbar(.hidden, for: .navigationBar)
            .pwaPage()
            .navigationDestination(for: Trip.self) { trip in tripDetail(trip) }
        }
    }

    private let rowHeight: CGFloat = 60

    private var header: some View {
        VStack(alignment: .leading, spacing: 16) {
            routeFields.zIndex(1)
            optionsBlock
            routesRow

            HStack(spacing: 8) {
            Button { Task { await model.search() } } label: {
                Group {
                    if model.loading {
                        HStack(spacing: 8) { ProgressView().tint(.white); Text("Suche läuft…") }
                    } else if model.canSearch || model.searched { Text("Verbindungen suchen") }
                    else if model.origin == nil && model.destination == nil { Text("Start und Ziel wählen") }
                    else if model.origin == nil { Text("Starthaltestelle wählen") }
                    else { Text("Zielhaltestelle wählen") }
                }
                .scaledFont(17, weight: .semibold)
                .foregroundStyle(model.canSearch ? .white : PWA.secondary)
                .frame(maxWidth: .infinity, minHeight: 52)
                .background(model.canSearch ? PWA.blue : Color(.tertiarySystemFill),
                            in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .disabled(!model.canSearch)
                if let home = settings.homeStop { homeButton(home) }
                optionsMenu
            }

            if let e = model.homeError {
                Text(e).scaledFont(12).foregroundStyle(.red).frame(maxWidth: .infinity)
            }
        }
        .padding(16)
        .pwaCard(radius: 24)
        .padding(.horizontal, 20)
    }

    /// Von/Nach als ein Eingabeblock mit Füllung (erkennbar als Eingabe), Aktionen rechts bündig zu den Zeilen.
    @State private var fromActive = false
    @State private var toActive = false

    private var routeFields: some View {
        VStack(spacing: 0) {
            StationField(label: "Von", placeholder: "Starthaltestelle", stop: $model.origin, active: $fromActive, quick: [
                QuickAction(title: "Mein Standort", symbol: "location.fill", busy: model.locationLoading) {
                    await model.useLocationAsOrigin(coordinate: location.coordinate, denied: location.status == .denied)
                }]).zIndex(2)
            Divider().overlay(PWA.separator.opacity(0.5)).padding(.leading, 16).padding(.trailing, 52)
            StationField(label: "Nach", placeholder: "Zielhaltestelle", stop: $model.destination, active: $toActive, ).zIndex(1)
        }
        .background(Color(.quaternarySystemFill), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(alignment: .trailing) {
            if !(fromActive || toActive) { swapButton }
        }
    }

    private var swapButton: some View {
        Button { model.swap() } label: {
            Image(systemName: "arrow.up.arrow.down").scaledFont(17, weight: .semibold).foregroundStyle(PWA.blue)
                .frame(width: 52, height: rowHeight * 2).contentShape(Rectangle())
        }
        .sensoryFeedback(.selection, trigger: model.origin?.id)
        .accessibilityLabel(Text("Start und Ziel tauschen"))
    }

    /// Zeit und Optionen als eine gruppierte Liste (wie iOS-Einstellungen): links Titel, rechts Wert.
    private var optionsBlock: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Menu {
                    Picker("Zeitbezug", selection: $model.arrival) {
                        Text("Abfahrt").tag(false)
                        Text("Ankunft").tag(true)
                    }
                    Button("Jetzt") { model.date = Date() }
                } label: { valueLabel(model.arrival ? "Ankunft" : "Abfahrt", tint: PWA.blue) }
                Spacer(minLength: 0)
                DatePicker("Datum", selection: $model.date, displayedComponents: .date).labelsHidden()
                DatePicker("Uhrzeit", selection: $model.date, displayedComponents: .hourAndMinute).labelsHidden()
            }
            .environment(\.timeZone, EFA.timeZone)
            .frame(minHeight: 52).padding(.horizontal, 16)
        }
        .background(Color(.quaternarySystemFill), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }


    /// Zweitrangige Optionen (Umstiege, Tempo, Route speichern) neben dem Suchen-Button.
    private func homeButton(_ home: Stop) -> some View {
        Button { Task { await model.takeMeHome(home: home, coordinate: location.coordinate, denied: location.status == .denied) } } label: {
            Group {
                if model.homeLoading { ProgressView() } else { Image(systemName: "house.fill").scaledFont(18, weight: .semibold) }
            }
            .foregroundStyle(PWA.blue)
            .frame(width: 52, height: 52)
            .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .disabled(model.loading || model.homeLoading)
        .accessibilityLabel("Nach Hause")
    }

    private var optionsMenu: some View {
        let active = model.maxChanges != nil || model.changeSpeed != nil
        return Menu {
            Picker("Umstiege", selection: $model.maxChanges) {
                Text("Beliebig viele Umstiege").tag(Int?.none)
                Text("Direkt").tag(Int?.some(0))
                Text("Höchstens 1 Umstieg").tag(Int?.some(1))
                Text("Höchstens 2 Umstiege").tag(Int?.some(2))
            }
            Picker("Umsteigetempo", selection: $model.changeSpeed) {
                Text("Normales Tempo").tag(String?.none)
                Text("Gemütlich umsteigen").tag(String?.some("slow"))
                Text("Zügig umsteigen").tag(String?.some("fast"))
            }
            if let o = model.origin, let d = model.destination,
               !settings.savedRoutes.contains(where: { $0.from.id == o.id && $0.to.id == d.id }) {
                Button { settings.saveRoute(from: o, to: d) } label: { Label("Route speichern", systemImage: "star") }
            }
        } label: {
            Image(systemName: "slider.horizontal.3").scaledFont(18, weight: .semibold)
                .foregroundStyle(active ? .white : PWA.blue)
                .frame(width: 52, height: 52)
                .background(active ? PWA.blue : Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .accessibilityLabel(Text("Optionen"))
    }

    private var rowDivider: some View { Divider().overlay(PWA.separator.opacity(0.5)).padding(.leading, 16) }

    private func settingRow<T: View>(_ title: LocalizedStringKey, @ViewBuilder trailing: () -> T) -> some View {
        HStack {
            Text(title).scaledFont(17).foregroundStyle(PWA.label)
            Spacer(minLength: 8)
            trailing()
        }
        .frame(minHeight: 52).padding(.horizontal, 16)
    }

    private func valueLabel(_ text: String, tint: Color = PWA.secondary) -> some View {
        HStack(spacing: 4) {
            Text(text).scaledFont(17)
            Image(systemName: "chevron.up.chevron.down").scaledFont(12, weight: .semibold)
        }
        .foregroundStyle(tint).frame(minHeight: 44).contentShape(Rectangle())
    }

    private func chip(_ symbol: String, _ title: String, on: Bool) -> some View {
        HStack(spacing: 4) {
            Image(systemName: symbol).scaledFont(12)
            Text(title).scaledFont(13, weight: .medium).lineLimit(1)
        }
        .foregroundStyle(on ? PWA.blue : PWA.label)
        .padding(.horizontal, 14).frame(height: 34)
        .background(Color(.tertiarySystemFill), in: Capsule())
        .frame(minHeight: 44)
    }

    /// Gespeicherte Routen als Ein-Tipp-Chips; Lange drücken zum Löschen.
    @ViewBuilder private var routesRow: some View {
        if let o = model.origin, let d = model.destination,
           !settings.savedRoutes.contains(where: { $0.from.id == o.id && $0.to.id == d.id }) {
            Button { settings.saveRoute(from: o, to: d) } label: { chip("star", String(localized: "Route speichern"), on: false) }
        }
        if !settings.savedRoutes.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(settings.savedRoutes) { r in
                        Button { Task { await model.use(r) } } label: { chip("star.fill", r.title, on: true) }
                            .contextMenu { Button("Route löschen", role: .destructive) { settings.removeRoute(id: r.id) } }
                            .accessibilityAction(named: Text("Route löschen")) { settings.removeRoute(id: r.id) }
                    }
                }
            }
            Text("Zum Löschen einer Route gedrückt halten").scaledFont(11).foregroundStyle(PWA.secondary)
        }
    }

    @ViewBuilder private var results: some View {
        if let error = model.error {
            ErrorBox(error) { Task { await model.search() } }
        } else if model.searched && !model.loading && model.trips.isEmpty {
            VStack(spacing: 12) {
                Image(systemName: "plus.circle").scaledFont(44, weight: .light).opacity(0.4)
                Text("Keine Verbindungen gefunden.").scaledFont(15)
            }
            .foregroundStyle(PWA.secondary).frame(maxWidth: .infinity).padding(.vertical, 48)
        } else if !model.trips.isEmpty {
            VStack(spacing: 12) {
                ForEach(model.trips) { trip in
                    if wide {
                        // iPad: Auswahl statt Push, Route und Details erscheinen rechts.
                        Button { withMotion { selected = selected?.id == trip.id ? nil : trip } } label: {
                            TripRow(trip: trip)
                                .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous)
                                    .stroke(PWA.blue, lineWidth: selected?.id == trip.id ? 2 : 0))
                        }
                        .buttonStyle(PressableCardStyle())
                    } else {
                        NavigationLink(value: trip) { TripRow(trip: trip) }.buttonStyle(PressableCardStyle())
                    }
                }
                Button { Task { await model.loadLater() } } label: {
                    Text(model.loadingMore ? "Lädt…" : "Spätere Verbindungen")
                        .scaledFont(15, weight: .medium).foregroundStyle(PWA.blue)
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .disabled(model.loadingMore)
            }
        } else if !model.searched && !model.loading {
            VStack(spacing: 4) {
                Image(systemName: "point.topleft.down.to.point.bottomright.curvepath").scaledFont(64, weight: .ultraLight)
                    .opacity(0.4).padding(.bottom, 12)
                Text("Wohin möchtest du?").scaledFont(15, weight: .medium)
                Text("Gib Start und Ziel ein, um Verbindungen zu finden.").scaledFont(13)
            }
            .foregroundStyle(PWA.secondary).multilineTextAlignment(.center).frame(maxWidth: .infinity).padding(.vertical, 56)
        }
    }
}

/// Eingabefeld mit Autocomplete-Dropdown und „Zuletzt verwendet" (Von/Nach-Felder der PWA).
struct QuickAction: Identifiable {
    let title: LocalizedStringKey
    let symbol: String
    var busy = false
    let action: () async -> Void
    var id: String { symbol }
}

struct StationField: View {
    let label: LocalizedStringKey
    let placeholder: LocalizedStringKey
    @Binding var stop: StopResult?
    var client: EFAClient = .live

    @Environment(SettingsStore.self) private var settings
    @State private var text = ""
    @State private var results: [StopResult] = []
    @State private var searching = false
    /// Hinweis unter dem Feld: Suche fehlgeschlagen bzw. ohne Treffer (sonst nicht unterscheidbar).
    @State private var searchNote: LocalizedStringKey?
    @Binding var active: Bool
    var quick: [QuickAction] = []
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).scaledFont(11, weight: .semibold).tracking(0.5).textCase(.uppercase)
                .foregroundStyle(PWA.secondary)
            HStack {
                TextField(placeholder, text: $text)
                    .scaledFont(17, weight: .medium).foregroundStyle(PWA.label)
                    .focused($focused).autocorrectionDisabled().textInputAutocapitalization(.never)
                    .padding(.trailing, 44)
                if searching { ProgressView().controlSize(.small) }
                if focused && !text.isEmpty {
                    Button { text = "" } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(PWA.secondary).frame(width: 44, height: 44)
                    }
                    .padding(.vertical, -8).padding(.trailing, -8).padding(.leading, -44)
                    .accessibilityLabel(Text("Eingabe löschen"))
                }
            }
        }
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity, minHeight: 60, alignment: .leading)
        .overlay(alignment: .topLeading) { dropdown.offset(y: 60) }
        .onChange(of: focused) { _, f in active = f }
        .onChange(of: stop) { _, new in if let new, new.name != text { text = new.name } else if new == nil && !focused { } }
        .onChange(of: text) { _, new in if stop != nil && stop?.name != new { stop = nil } }
        .task(id: text) { await search() }
        .onAppear { if let stop { text = stop.name } }
    }

    @ViewBuilder private var dropdown: some View {
        if let searchNote, focused, results.isEmpty, !searching {
            list {
                Text(searchNote).scaledFont(14).foregroundStyle(PWA.secondary)
                    .padding(.horizontal, 16).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            }
        } else if !results.isEmpty {
            list {
                ForEach(results.prefix(5)) { s in row(s, history: false) }
            }
        } else if focused && !searching && stop == nil && (!quick.isEmpty || !settings.stationHistory.isEmpty) {
            list {
                ForEach(quick) { q in
                    Button { focused = false; Task { await q.action() } } label: {
                        HStack(spacing: 8) {
                            Image(systemName: q.symbol).scaledFont(14).foregroundStyle(PWA.blue)
                            Text(q.title).scaledFont(15, weight: .medium).foregroundStyle(PWA.blue)
                            Spacer(minLength: 0)
                        }
                        .padding(.horizontal, 16).frame(minHeight: 44).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    Divider()
                }
                if !settings.stationHistory.isEmpty {
                Text("Zuletzt verwendet").scaledFont(11, weight: .semibold).tracking(0.5).textCase(.uppercase)
                    .foregroundStyle(PWA.secondary).padding(.horizontal, 16).padding(.vertical, 8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                ForEach(settings.stationHistory.prefix(5)) { s in Divider(); row(s, history: true) }
                }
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
                if history { Image(systemName: "clock").scaledFont(14).foregroundStyle(PWA.secondary) }
                Text(s.name).scaledFont(15, weight: .medium).foregroundStyle(PWA.label)
                if !s.place.isEmpty { Text(s.place).scaledFont(13).foregroundStyle(PWA.secondary) }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 16).frame(minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func search() async {
        let q = text.trimmingCharacters(in: .whitespaces)
        results = []; searchNote = nil
        guard stop == nil, q.count >= 2 else { searching = false; return }
        searching = true
        try? await Task.sleep(for: .milliseconds(350))
        guard !Task.isCancelled else { return }
        do {
            results = try await client.searchStops(q)
            if results.isEmpty { searchNote = "Keine Haltestelle gefunden" }
        } catch is CancellationError {
            return
        } catch {
            if Task.isCancelled { return }
            searchNote = "Suche nicht möglich. Bitte Verbindung prüfen."
        }
        searching = false
    }
}

/// Antippbare Karte: dimmt und schrumpft leicht beim Drücken (Rückmeldung wie bei Apple-Listen).
struct PressableCardStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.7 : 1)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
    }
}

struct TripRow: View {
    let trip: Trip

    var body: some View {
        HStack(spacing: 12) {
            content
            Image(systemName: "chevron.right").scaledFont(14, weight: .semibold).foregroundStyle(PWA.secondary)
        }
        .padding(.horizontal, 20).padding(.vertical, 16)
        .pwaCard()
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityHint(Text("Zeigt die Reisedetails"))
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                time(trip.departure?.dateTime?.label, delay: trip.departure?.dateTime?.delayMinutes ?? 0)
                Image(systemName: "arrow.right").scaledFont(13, weight: .semibold).foregroundStyle(PWA.secondary)
                time(trip.arrival?.dateTime?.label, delay: trip.arrival?.dateTime?.delayMinutes ?? 0)
                Spacer(minLength: 8)
                Text(trip.durationLabel ?? "–").scaledFont(17, weight: .semibold).foregroundStyle(PWA.label)
            }
            HStack(spacing: 6) {
                ForEach(Array(trip.legs.enumerated()), id: \.offset) { i, leg in
                    if leg.isWalk {
                        Image(systemName: "figure.walk").scaledFont(15).foregroundStyle(PWA.secondary)
                    } else {
                        Text(leg.line.isEmpty ? "?" : leg.line).scaledFont(13, weight: .bold)
                            .foregroundStyle(leg.style.textColor)
                            .padding(.horizontal, 8).padding(.vertical, 2)
                            .background(leg.style.backgroundColor, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                    }
                    if i < trip.legs.count - 1 {
                        Image(systemName: "chevron.right").scaledFont(9, weight: .bold).foregroundStyle(PWA.secondary.opacity(0.7))
                    }
                }
                Spacer(minLength: 8)
                if trip.hasDisruptions {
                    Image(systemName: "exclamationmark.triangle.fill").scaledFont(13).foregroundStyle(.yellow)
                        .accessibilityLabel(Text("Störungsmeldung"))
                }
                Text(changesLabel).scaledFont(14).foregroundStyle(PWA.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func time(_ t: String?, delay: Int = 0) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 3) {
            Text(t ?? "–").scaledFont(24, weight: .semibold).monospacedDigit().foregroundStyle(PWA.label)
            if delay > 0 { Text("+\(delay)").scaledFont(12, weight: .semibold).foregroundStyle(.orange) }
        }
    }

    private var changesLabel: String {
        let c = trip.changes
        return c == 0 ? String(localized: "Direkt") : c == 1 ? String(localized: "1 Umstieg") : String(localized: "\(c) Umstiege")
    }
}

#Preview {
    PlannerView(goHome: .constant(false))
        .environment(SettingsStore(persistence: .init(suiteName: "preview-planner")))
        .environment(LocationService())
}
