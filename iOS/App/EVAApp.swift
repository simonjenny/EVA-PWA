import EVAKit
import SwiftUI

@main
struct EVAApp: App {
    @State private var settings = SettingsStore()
    @State private var network = NetworkMonitor()
    @State private var location = LocationService()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(settings)
                .environment(network)
                .environment(location)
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
