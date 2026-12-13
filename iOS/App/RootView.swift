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
    @State private var goHome = false
    @State private var pendingImport: [Stop]?
    @State private var importFailed = false
    @State private var sharedTrip: SharedTrip?
    @AppStorage("onboarded-v1") private var onboarded = false
    @State private var showOnboarding = false
    @Environment(\.verticalSizeClass) private var verticalSize

    private var showMonitor: Bool {
        settings.monitorEnabled && verticalSize == .compact && UIDevice.current.userInterfaceIdiom == .phone
    }

    var body: some View {
        TabView(selection: $tab) {
            HomeView(openSettings: { tab = .settings })
                .tabItem { Label("Abfahrten", image: "TabDepartures") }
                .tag(AppTab.home)
            AssistantView(openSettings: { tab = .settings })
                .tabItem { Label("ÖV-Assistent", image: "TabAssistant") }
                .tag(AppTab.assistant)
            PlannerView(goHome: $goHome)
                .tabItem { Label("Reiseplaner", image: "TabPlanner") }
                .tag(AppTab.planner)
            SettingsView()
                .tabItem { Label("Einstellungen", image: "TabSettings") }
                .tag(AppTab.settings)
        }
        .tint(PWA.blue)
        .frame(maxWidth: showMonitor ? .infinity : 700) // iPad: lesbare Breite, Monitor: volle Breite
        // iPhone im Querformat (vertikal compact): Vollbild-Monitor über allem.
        // ponytail: gilt für alle Tabs; Planer/Assistent im Querformat sind damit verdeckt.
        .overlay {
            if showMonitor { MonitorView().transition(.opacity) }
        }
        .animation(.easeInOut(duration: 0.2), value: verticalSize)
        .task {
            // Nicht bei UI-Tests (-seedStop) und nicht, wenn schon Haltestellen existieren.
            if !onboarded { if settings.stops.isEmpty { showOnboarding = true } else { onboarded = true } }
        }
        .sheet(isPresented: $showOnboarding, onDismiss: { onboarded = true }) { OnboardingView() }
        // Web-Link (https://ov.b65.ch/?import=…) oder ch.b65.ov://?import=…
        .onOpenURL { url in
            if url.host == "home" { tab = .planner; goHome = true }
            else if url.host == "settings" { tab = .settings }
            else if let q = SharedTripQuery(url: url) {
                Task { sharedTrip = await q.load().map(SharedTrip.init) }
            } else if let stops = try? ConfigCode.decode(url.absoluteString) { pendingImport = stops } else { importFailed = true }
        }
        .sheet(item: $sharedTrip) { t in
            NavigationStack { TripDetailView(trip: t.trip) }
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

struct SharedTrip: Identifiable {
    let trip: Trip
    var id: Trip { trip }
}
