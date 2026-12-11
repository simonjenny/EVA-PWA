import EVAKit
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
        _settings = State(initialValue: store)
        let sync = WatchSync(store: store)
        store.onChange = { data in
            sync.push(data)
            WidgetCenter.shared.reloadAllTimelines()
        }
        self.sync = sync
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(settings)
                .environment(network)
                .environment(location)
                .environment(assistant)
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
