import EVAKit
import SwiftUI

/// Favoriten + Heimat-Haltestelle + „In der Nähe" (eigene Standortabfrage der Watch).
struct WatchHomeView: View {
    @Environment(SettingsStore.self) private var settings
    @Environment(LocationService.self) private var location
    @Environment(\.scenePhase) private var scenePhase
    @State private var nearby = NearbyBoard()
    @State private var path: [Stop] = []
    @State private var autoOpened: Stop?
    @AppStorage(WatchSync.lastSyncKey) private var lastSync = 0.0

    /// Wie beim Widget ohne Auswahl: nächstgelegene Haltestelle der Liste, sonst Heimhaltestelle, sonst die per GPS gefundene.
    private var target: Stop? {
        Geo.sorted(settings.stops, lat: location.latitude, lon: location.longitude).first ?? settings.homeStop
            ?? nearby.stop.map { Stop(stopId: $0.id, stopName: $0.name, lat: $0.lat, lon: $0.lon) }
    }

    private var stops: [Stop] {
        var list = Geo.sorted(settings.stops, lat: location.latitude, lon: location.longitude)
        if let home = settings.homeStop, !list.contains(where: { $0.stopId == home.stopId }) { list.insert(home, at: 0) }
        return list
    }

    var body: some View {
        NavigationStack(path: $path) {
            List {
                if let n = nearby.stop {
                    Section("In der Nähe") {
                        NavigationLink(value: Stop(stopId: n.id, stopName: n.name, lat: n.lat, lon: n.lon)) {
                            Label(n.name, systemImage: "location.fill")
                        }
                    }
                }
                Section(stops.isEmpty ? "" : "Haltestellen") {
                    ForEach(stops) { stop in
                        NavigationLink(value: stop) {
                            Label(stop.stopName, systemImage: stop.stopId == settings.homeStop?.stopId ? "house.fill" : "tram.fill")
                                .lineLimit(2)
                        }
                    }
                    if stops.isEmpty {
                        Text("Öffne Eki auf dem iPhone, um Haltestellen zu synchronisieren.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                }
                Text(lastSync > 0
                     ? "Zuletzt synchronisiert: \(Date(timeIntervalSince1970: lastSync).formatted(.relative(presentation: .named)))"
                     : "Noch keine Daten vom iPhone")
                    .font(.caption2).foregroundStyle(.secondary)
                if location.status == .denied {
                    Text("Standort verweigert – Suche in der Nähe nicht verfügbar.").font(.footnote).foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Eki")
            .navigationDestination(for: Stop.self) { WatchStopView(stop: $0) }
        }
        // Öffnet die Abfahrten automatisch; folgt dem Standort, solange nichts anderes gewählt wurde.
        .onChange(of: target, initial: true) { _, t in
            guard let t, path.isEmpty || path == autoOpened.map({ [$0] }) else { return }
            path = [t]; autoOpened = t
        }
        .onChange(of: scenePhase, initial: true) { _, phase in
            if phase == .active { location.start() } else { location.stop() }
        }
        .task(id: "\(location.latitude ?? 0),\(location.longitude ?? 0)") {
            await nearby.update(lat: location.latitude, lon: location.longitude,
                                configured: settings.stops, maxDepartures: settings.maxDepartures)
        }
    }
}

#Preview {
    WatchHomeView()
        .environment(SettingsStore(persistence: .init(suiteName: "preview-watch")))
        .environment(LocationService())
}
