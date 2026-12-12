import EVAKit
import EVAUI
import SwiftUI
import WidgetKit

@main
struct EVAApp: App {
    @State private var settings: SettingsStore
    private let sync: WatchSync
    @State private var network = NetworkMonitor()
    @State private var location = LocationService()
    @State private var assistant = AssistantStore()

    init() {
        let store = SettingsStore()
        // UI-Tests: `-seedStop <EFA-ID>` legt eine Haltestelle an (nur wenn noch keine existiert).
        if let id = UserDefaults.standard.string(forKey: "seedStop"), store.stops.isEmpty {
            store.addStop(stopId: id, stopName: "Basel SBB", lat: 47.5476, lon: 7.5896)
        }
        _settings = State(initialValue: store)
        let sync = WatchSync(store: store)
        store.onChange = { data in
            sync.push(data)
            WidgetCenter.shared.reloadAllTimelines()
            OVShortcuts.updateAppShortcutParameters()
        }
        self.sync = sync
        OVShortcuts.updateAppShortcutParameters()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(settings)
                .environment(network)
                .environment(location)
                .environment(assistant)
                .environment(\.showClock, settings.showClock)
                .preferredColorScheme(settings.appearance.colorScheme)
        }
    }
}

extension Appearance {
    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}
