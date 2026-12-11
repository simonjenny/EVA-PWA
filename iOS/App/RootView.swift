import EVAKit
import EVAUI
import SwiftUI

enum AppTab: Hashable { case home, assistant, planner, settings }

struct RootView: View {
    @Environment(SettingsStore.self) private var settings
    // Launch-Argument `-tab planner|assistant|settings` (für Screenshots/UI-Tests).
    @State private var tab: AppTab = {
        switch UserDefaults.standard.string(forKey: "tab") {
        case "planner": .planner
        case "assistant": .assistant
        case "settings": .settings
        default: .home
        }
    }()
    @State private var pendingImport: [Stop]?
    @State private var importFailed = false

    var body: some View {
        TabView(selection: $tab) {
            HomeView(openSettings: { tab = .settings })
                .tabItem { Label("Abfahrten", systemImage: "tram.fill") }
                .tag(AppTab.home)
            AssistantView(openSettings: { tab = .settings })
                .tabItem { Label("ÖV-Assistent", systemImage: "bubble.left.fill") }
                .tag(AppTab.assistant)
            PlannerView()
                .tabItem { Label("Reiseplaner", systemImage: "arrow.triangle.turn.up.right.diamond.fill") }
                .tag(AppTab.planner)
            SettingsView()
                .tabItem { Label("Einstellungen", systemImage: "gearshape.fill") }
                .tag(AppTab.settings)
        }
        .tint(PWA.blue)
        .toolbarBackground(PWA.card, for: .tabBar)
        .toolbarBackground(.visible, for: .tabBar)
        // Web-Link (https://ov.b65.ch/?import=…) oder ch.b65.ov://?import=…
        .onOpenURL { url in
            if let stops = try? ConfigCode.decode(url.absoluteString) { pendingImport = stops } else { importFailed = true }
        }
        .alert("Haltestellen importieren?", isPresented: Binding(get: { pendingImport != nil }, set: { if !$0 { pendingImport = nil } })) {
            Button("Ersetzen", role: .destructive) {
                if let s = pendingImport { settings.replaceStops(s) }
                pendingImport = nil
            }
            Button("Abbrechen", role: .cancel) { pendingImport = nil }
        } message: {
            Text("\(pendingImport?.count ?? 0) Haltestellen. Deine bisherigen Haltestellen werden ersetzt.")
        }
        .alert("Ungültiger Code oder Link", isPresented: $importFailed) { Button("OK", role: .cancel) {} }
    }
}

#Preview {
    RootView()
        .environment(SettingsStore(persistence: .init(suiteName: "preview-root")))
        .environment(NetworkMonitor())
        .environment(LocationService())
        .environment(AssistantStore(defaults: UserDefaults(suiteName: "preview-root")!))
}
