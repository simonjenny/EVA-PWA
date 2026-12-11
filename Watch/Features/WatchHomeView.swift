import EVAKit
import SwiftUI

/// Favoriten + Heimat-Haltestelle + „In der Nähe" (eigene Standortabfrage der Watch).
struct WatchHomeView: View {
    @Environment(SettingsStore.self) private var settings
    @Environment(LocationService.self) private var location
    @Environment(\.scenePhase) private var scenePhase
    @State private var nearby = NearbyBoard()

    private var stops: [Stop] {
        var list = Geo.sorted(settings.stops, lat: location.latitude, lon: location.longitude)
        if let home = settings.homeStop, !list.contains(where: { $0.stopId == home.stopId }) { list.insert(home, at: 0) }
        return list
    }

    var body: some View {
        NavigationStack {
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
                        Text("Öffne ÖV auf dem iPhone, um Haltestellen zu synchronisieren.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                }
                if location.status == .denied {
                    Text("Standort verweigert – Suche in der Nähe nicht verfügbar.").font(.footnote).foregroundStyle(.secondary)
                }
            }
            .navigationTitle("ÖV")
            .navigationDestination(for: Stop.self) { WatchStopView(stop: $0) }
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
