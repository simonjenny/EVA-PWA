import EVAKit
import EVAUI
import SwiftUI

/// Abfahrtstafel (Port von HomeView.vue). Auto-Refresh im gewählten Intervall, pausiert im Hintergrund.
struct HomeView: View {
    let openSettings: () -> Void

    @Environment(SettingsStore.self) private var settings
    @Environment(NetworkMonitor.self) private var network
    @Environment(LocationService.self) private var location
    @Environment(\.scenePhase) private var scenePhase
    @State private var board = DepartureBoard()
    @State private var nearby = NearbyBoard()
    @State private var expanded: Set<String> = []
    @State private var disruptions: [Disruption] = []
    // Launch-Argument `-map YES` öffnet die Karte (für Screenshots).
    @State private var showMap = UserDefaults.standard.bool(forKey: "map")
    @State private var shownDisruption: Disruption?
    /// Karte dauerhaft neben der Liste (iPad); dann entfällt der Karten-Button.
    @State private var split = false
    /// Zuletzt angetippte Haltestelle: die Karte zoomt darauf.
    @State private var focus: Stop?

    /// Ändert sich eines davon, startet der Refresh-Loop neu (sofortiger Abruf).
    private struct RefreshKey: Hashable {
        var stops: [Stop]
        var interval: Int
        var maxDepartures: Int
        var active: Bool
    }

    private var key: RefreshKey {
        RefreshKey(stops: settings.stops, interval: settings.refreshInterval,
                   maxDepartures: settings.maxDepartures, active: scenePhase == .active)
    }

    /// Standortänderung oder andere Haltestellen ⇒ nächste Haltestelle neu bestimmen.
    private struct NearbyKey: Hashable {
        var lat: Double?
        var lon: Double?
        var stopIDs: [String]
        var maxDepartures: Int
    }

    private var nearbyKey: NearbyKey {
        NearbyKey(lat: location.latitude, lon: location.longitude,
                  stopIDs: settings.stops.map(\.stopId), maxDepartures: settings.maxDepartures)
    }

    var body: some View {
        NavigationStack {
            paned {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    PageHeader("Abfahrten") {
                        // Pull-to-refresh genügt; Stand der Daten klein neben der Karte.
                        if let t = board.lastUpdated {
                            Text(t.formatted(date: .omitted, time: .shortened))
                                .scaledFont(13).monospacedDigit().foregroundStyle(.secondary)
                                .accessibilityLabel(Text("Zuletzt aktualisiert: \(t.formatted(date: .omitted, time: .shortened))"))
                        }
                        if !split {
                            Button { showMap = true } label: {
                                Image(systemName: "map").scaledFont(20).foregroundStyle(PWA.blue).frame(width: 44, height: 44)
                            }
                            .accessibilityLabel(Text("Karte"))
                        }
                    }
                    statusLines
                    if nearby.stop == nil, !nearby.resolved, location.status == .ok {
                        SkeletonRows(count: 2).padding(12).pwaCard()
                    }
                    LazyVStack(alignment: .leading, spacing: 16) {
                        if let near = nearby.stop {
                            NearbyCardView(
                                board: nearby, stop: near,
                                distanceKm: location.coordinate.flatMap { c in
                                    near.lat.flatMap { la in near.lon.map { Geo.haversineKm(c.lat, c.lon, la, $0) } }
                                },
                                onToggle: { Task { await nearby.toggle(maxDepartures: settings.maxDepartures) } })
                        }
                        let sortedStops = Geo.sorted(settings.stops, lat: location.latitude, lon: location.longitude)
                        ForEach(sortedStops) { stop in
                            let disruption = alert(for: stop)
                            StopCardView(
                                stop: stop, state: board.state(for: stop),
                                distanceKm: Geo.distanceKm(from: location.latitude, location.longitude, to: stop),
                                // Die Nähe-Karte (falls sichtbar) ist effektiv die nächste, sonst die erste der sortierten Liste.
                                isNearest: nearby.stop == nil && stop.id == sortedStops.first?.id,
                                expanded: expanded.contains(stop.id),
                                alert: disruption,
                                onAlert: { shownDisruption = disruption },
                                onToggle: { toggle(stop) })
                        }
                    }
                    if settings.stops.isEmpty { emptyState }
                }
                // Platz für die schwebende Tab-Bar; auf dem iPad eine mittige Spalte.
                .padding(.horizontal, 16).padding(.bottom, 110)
                .readableColumn(640)
            }
            // Eigene Task: SwiftUI bricht .refreshable bei Neuaufbau der View ab, das ergäbe einen falschen Verbindungsfehler.
            .refreshable { await Task { await refresh() }.value }
            }
            .sheet(isPresented: $showMap) { StopsMapView(board: board) }
            .sheet(item: $shownDisruption) { DisruptionSheet(disruption: $0) }
            .toolbar(.hidden, for: .navigationBar)
            .pwaPage()
            .task(id: key) { await loop() }
            .task(id: scenePhase == .active) { await loadDisruptions() }
            .task(id: nearbyKey) {
                await nearby.update(lat: location.latitude, lon: location.longitude,
                                    configured: settings.stops, maxDepartures: settings.maxDepartures)
            }
            .onChange(of: scenePhase, initial: true) { _, phase in
                if phase == .active { location.start() } else { location.stop() }
            }
        }
    }

    /// iPad quer: links die Haltestellen, rechts die Karte dauerhaft (zwei verschiedene Inhalte, kein doppeltes Raster).
    private func paned<C: View>(@ViewBuilder _ list: () -> C) -> some View {
        let content = list()
        return GeometryReader { geo in
            let wide = UIDevice.current.userInterfaceIdiom == .pad && geo.size.width > 700
            Group {
                if wide {
                    HStack(spacing: 0) {
                        content.frame(width: geo.size.width > geo.size.height ? 380 : min(480, geo.size.width * 0.5))
                        StopsMapView(board: board, embedded: true, focus: focus)
                            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).stroke(.primary.opacity(0.08), lineWidth: 0.5))
                            .padding(.trailing, 16).padding(.top, 8).padding(.bottom, 16)
                            .ignoresSafeArea(edges: .bottom)
                    }
                } else {
                    content
                }
            }
            .onChange(of: wide, initial: true) { _, w in split = w }
        }
    }

    @ViewBuilder private var statusLines: some View {
        VStack(alignment: .leading, spacing: 4) {
            if !network.isOnline {
                Text("Offline – Abfahrten können veraltet sein").foregroundStyle(.orange).fontWeight(.medium)
            }
            if location.status == .denied {
                Text("Standort nicht verfügbar – keine Sortierung nach Entfernung").foregroundStyle(.secondary)
            }
        }
        .scaledFont(13.6)
        .accessibilityElement(children: .combine)
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Image("OnboardingIcon").resizable().frame(width: 72, height: 72)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous)).accessibilityHidden(true)
            Text("Noch keine Haltestellen konfiguriert").scaledFont(16).foregroundStyle(PWA.secondary)
            Button(action: openSettings) {
                Text("Zu den Einstellungen →").scaledFont(16).foregroundStyle(PWA.blue).frame(minHeight: 44)
            }
        }
        .frame(maxWidth: .infinity).padding(.top, 64)
    }

    /// Erste Störung, die diese Haltestelle oder eine ihrer gezeigten Linien betrifft.
    private func alert(for stop: Stop) -> Disruption? {
        let lines = Set(board.state(for: stop).departures.compactMap { $0.servingLine?.displayNumber })
        return disruptions.first { $0.affects(stopName: stop.stopName, lines: lines) }
    }

    private func loadDisruptions() async {
        while !Task.isCancelled, scenePhase == .active {
            // ponytail: Störungen sind Zusatzinfo; bei Fehler bleibt die letzte Liste stehen, kein Banner.
            if let d = try? await EFAClient.live.getDisruptions() { disruptions = d }
            try? await Task.sleep(for: .seconds(300))
        }
    }

    private func toggle(_ stop: Stop) {
        focus = stop
        if expanded.remove(stop.id) == nil {
            expanded.insert(stop.id)
            Task { await board.fetchAll(stop, maxDepartures: settings.maxDepartures) }
        }
    }

    private func refresh() async {
        await board.refresh(stops: settings.stops, maxDepartures: settings.maxDepartures, expanded: expanded)
        if nearby.expanded { await nearby.fetchDepartures(maxDepartures: settings.maxDepartures) }
    }

    private func loop() async {
        guard scenePhase == .active else { return }
        // Koordinaten parallel nachladen, Abfahrten nicht dahinter warten lassen.
        Task { await board.resolveMissingCoords(in: settings) }
        while !Task.isCancelled {
            await refresh()
            try? await Task.sleep(for: .seconds(settings.refreshInterval))
        }
    }
}

/// Volltext einer Störung: Kopf mit Warn-Icon, betroffene Linien, Gültigkeit, lesbarer Text.
struct DisruptionSheet: View {
    let title: String
    let text: String
    var lines: [String] = []
    var stops: [String] = []
    var validity: String?
    init(title: String, text: String, lines: [String] = [], stops: [String] = [], validity: String? = nil) {
        self.title = title; self.text = text; self.lines = lines; self.stops = stops; self.validity = validity
    }
    init(disruption: Disruption) {
        self.init(title: disruption.title, text: disruption.description, lines: disruption.affectedLines,
                  stops: disruption.affectedStops, validity: disruption.validityText)
    }
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    HStack(alignment: .top, spacing: 12) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.title2).foregroundStyle(.orange)
                        VStack(alignment: .leading, spacing: 4) {
                            if !title.isEmpty { Text(title).font(.title3.weight(.semibold)).fixedSize(horizontal: false, vertical: true) }
                            if let validity { Text(validity).font(.subheadline).foregroundStyle(.secondary) }
                        }
                    }
                    if !lines.isEmpty {
                        FlowLayout(spacing: 6) {
                            ForEach(lines, id: \.self) { LineBadge(line: $0, style: LineStyle.style(for: ServingLine(number: $0, motType: 4)), minWidth: 44) }
                        }
                    }
                    if !text.isEmpty {
                        VStack(alignment: .leading, spacing: 12) {
                            ForEach(Array(DisruptionText.blocks(text).enumerated()), id: \.offset) { _, para in
                                Text(para).font(.body).lineSpacing(4).fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                    if !stops.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Betroffene Haltestellen").font(.footnote.weight(.semibold)).foregroundStyle(.secondary)
                            Text(stops.joined(separator: " · ")).font(.subheadline).foregroundStyle(.secondary)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading).padding(20)
            }
            .navigationTitle("Störung").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fertig") { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
    }
}

#Preview("Mit Haltestellen") {
    HomeView(openSettings: {})
        .environment(SettingsStore(persistence: .init(suiteName: "preview-home")))
        .environment(NetworkMonitor())
        .environment(LocationService())
}
