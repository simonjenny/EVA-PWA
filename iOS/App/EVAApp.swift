import EVAKit
import SwiftUI

@main
struct EVAApp: App {
    @State private var settings = SettingsStore()

    var body: some Scene {
        WindowGroup {
            Text("ÖV").environment(settings)
        }
    }
}
