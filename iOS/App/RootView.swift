import SwiftUI

enum AppTab: Hashable { case home, planner, settings }

struct RootView: View {
    @State private var tab: AppTab = .home

    var body: some View {
        TabView(selection: $tab) {
            HomeView(openSettings: { tab = .settings })
                .tabItem { Label("Abfahrten", systemImage: "tram.fill") }
                .tag(AppTab.home)
            PlannerView()
                .tabItem { Label("Reiseplaner", systemImage: "arrow.triangle.turn.up.right.diamond.fill") }
                .tag(AppTab.planner)
            SettingsView()
                .tabItem { Label("Einstellungen", systemImage: "gearshape.fill") }
                .tag(AppTab.settings)
        }
    }
}
