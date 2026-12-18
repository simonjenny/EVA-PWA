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
    @Environment(\.horizontalSizeClass) private var horizontalSize

    /// iPhone: Querformat = vertikal compact. iPad: Querformat = breiter als hoch (Size Class bleibt regular).
    private func showMonitor(_ size: CGSize) -> Bool {
        // Nur auf dem Abfahrten-Tab: Planer und Assistent bleiben im Querformat bedienbar.
        guard settings.monitorEnabled, tab == .home else { return false }
        if UIDevice.current.userInterfaceIdiom == .pad { return useSidebar && size.width > size.height }
        return verticalSize == .compact
    }

    /// iPad in voller oder grosser Breite. Split View 1/3 und Slide Over bleiben compact (Tab-Bar).
    /// iPhone Max im Querformat ist ebenfalls `.regular`, darum zusätzlich das Gerät prüfen.
    private var useSidebar: Bool {
        horizontalSize == .regular && UIDevice.current.userInterfaceIdiom == .pad
    }

    var body: some View {
        Group {
            tabLayout
        }
        // Grosse Schrift ja, aber begrenzt: Karten und Chips mit fester Höhe brechen sonst das Layout.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .tint(PWA.blue)
        .environment(\.sidebarLayout, useSidebar)
        // iPhone im Querformat (vertikal compact): Vollbild-Monitor über allem.
        .overlay {
            GeometryReader { geo in
                if showMonitor(geo.size) { MonitorView().transition(.opacity) }
            }
            // Tastatur darf die Grösse nicht ändern: sonst kippt width > height (iPad Hochformat) und der
            // Monitor springt auf und zu (Flackern, CPU-Last, Tastatur nutzlos).
            .ignoresSafeArea(.keyboard)
        }
        .animation(.easeInOut(duration: 0.2), value: verticalSize)
        .animation(.easeInOut(duration: 0.2), value: horizontalSize)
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
            Text("\(pendingImport?.count ?? 0) Haltestellen. Deine bisherigen Haltestellen werden ersetzt, auch auf deinen anderen Geräten (iCloud).")
        }
        .alert("Ungültiger Code oder Link", isPresented: $importFailed) { Button("OK", role: .cancel) {} }
    }
}

extension RootView {
    private var tabLayout: some View {
        TabView(selection: $tab) {
            HomeView(openSettings: { tab = .settings })
                .environment(\.horizontalSizeClass, horizontalSize)
                .tabItem { Label("Abfahrten", image: "TabDepartures") }
                .tag(AppTab.home)
            AssistantView(openSettings: { tab = .settings })
                .environment(\.horizontalSizeClass, horizontalSize)
                .tabItem { Label("ÖV-Assistent", image: "TabAssistant") }
                .tag(AppTab.assistant)
            PlannerView(goHome: $goHome)
                .environment(\.horizontalSizeClass, horizontalSize)
                .tabItem { Label("Reiseplaner", image: "TabPlanner") }
                .tag(AppTab.planner)
            SettingsView()
                .environment(\.horizontalSizeClass, horizontalSize)
                .tabItem { Label("Einstellungen", image: "TabSettings") }
                .tag(AppTab.settings)
        }
        .modifier(IPadTabBar())
        // iPadOS 18+ setzt die Tab-Leiste bei regular-Breite nach oben. compact erzwingt unten wie am iPhone.
        .environment(\.horizontalSizeClass, useSidebar ? .compact : horizontalSize)
        .background {
            Group {
                Button("Abfahrten") { tab = .home }.keyboardShortcut("1")
                Button("ÖV-Assistent") { tab = .assistant }.keyboardShortcut("2")
                Button("Reiseplaner") { tab = .planner }.keyboardShortcut("3")
                Button("Einstellungen") { tab = .settings }.keyboardShortcut("4")
            }
            .opacity(0).accessibilityHidden(true)
        }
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

/// iPad: Tab-Leiste ohne Sidebar-Knopf (iOS 18+).
private struct IPadTabBar: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 18.0, *) { content.tabViewStyle(.tabBarOnly) } else { content }
    }
}
