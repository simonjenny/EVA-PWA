import EVAKit
import EVAUI
import SwiftUI
import WidgetKit

@main
struct EVAApp: App {
    @State private var settings: SettingsStore
    private let sync: WatchSync
    private let cloud: CloudSync
    @Environment(\.scenePhase) private var scenePhase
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
        let cloud = CloudSync(store: store)
        store.onChange = { data in
            sync.push(data)
            cloud.push(data)
            WidgetCenter.shared.reloadAllTimelines()
            OVShortcuts.updateAppShortcutParameters()
        }
        // `apply` feuert onChange nicht → iCloud-Stand selbst an Watch und Widgets weiterreichen.
        cloud.onRemote = {
            sync.push(store.data)
            WidgetCenter.shared.reloadAllTimelines()
            OVShortcuts.updateAppShortcutParameters()
        }
        self.sync = sync
        self.cloud = cloud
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
                // Bei jedem Öffnen erneut an die Watch senden (identischer Stand wird von WCSession ignoriert).
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active { sync.push(settings.data) }
                }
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
