import EVAKit
import EVAUI
import SwiftUI

/// Abfahrtstafel (Port von HomeView.vue). Auto-Refresh im gewählten Intervall, pausiert im Hintergrund.
struct HomeView: View {
    let openSettings: () -> Void

    @Environment(SettingsStore.self) private var settings
    @Environment(NetworkMonitor.self) private var network
    @Environment(\.scenePhase) private var scenePhase
    @State private var board = DepartureBoard()
    @State private var expanded: Set<String> = []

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

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    statusLines
                    if settings.stops.isEmpty {
                        emptyState
                    } else {
                        ForEach(settings.stops) { stop in
                            StopCardView(
                                stop: stop, state: board.state(for: stop), distanceKm: nil,
                                expanded: expanded.contains(stop.id),
                                onToggle: { toggle(stop) })
                        }
                    }
                }
                .padding(.horizontal, 16).padding(.bottom, 24)
            }
            .refreshable { await refresh() }
            .navigationTitle("Abfahrten")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button { Task { await refresh() } } label: { Label("Aktualisieren", systemImage: "arrow.clockwise") }
                        .frame(minWidth: 44, minHeight: 44)
                }
            }
            .task(id: key) { await loop() }
        }
    }

    @ViewBuilder private var statusLines: some View {
        VStack(alignment: .leading, spacing: 4) {
            if !network.isOnline {
                Text("Offline – Abfahrten können veraltet sein").foregroundStyle(.orange).fontWeight(.medium)
            }
            if let t = board.lastUpdated { UpdatedLabel(t).foregroundStyle(.secondary) }
        }
        .font(.caption)
        .accessibilityElement(children: .combine)
    }

    private var emptyState: some View {
        ContentUnavailableView {
            Label("Noch keine Haltestellen konfiguriert", systemImage: "tram")
        } actions: {
            Button("Zu den Einstellungen", action: openSettings).frame(minHeight: 44)
        }
        .padding(.top, 40)
    }

    private func toggle(_ stop: Stop) {
        if expanded.remove(stop.id) == nil {
            expanded.insert(stop.id)
            Task { await board.fetchAll(stop, maxDepartures: settings.maxDepartures) }
        }
    }

    private func refresh() async {
        await board.refresh(stops: settings.stops, maxDepartures: settings.maxDepartures, expanded: expanded)
    }

    private func loop() async {
        guard scenePhase == .active else { return }
        await board.resolveMissingCoords(in: settings)
        while !Task.isCancelled {
            await refresh()
            try? await Task.sleep(for: .seconds(settings.refreshInterval))
        }
    }
}

#Preview("Mit Haltestellen") {
    HomeView(openSettings: {})
        .environment(SettingsStore(persistence: .init(suiteName: "preview-home")))
        .environment(NetworkMonitor())
}
