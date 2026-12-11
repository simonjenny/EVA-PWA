import EVAKit
import SwiftUI
import WidgetKit

@main
struct OVWatchApp: App {
    @State private var settings: SettingsStore
    @State private var location = LocationService()
    private let sync: WatchSync

    init() {
        let store = SettingsStore()
        _settings = State(initialValue: store)
        let sync = WatchSync(store: store)
        sync.onReceive = { WidgetCenter.shared.reloadAllTimelines() }
        self.sync = sync
    }

    var body: some Scene {
        WindowGroup {
            WatchHomeView()
                .environment(settings)
                .environment(location)
        }
    }
}
