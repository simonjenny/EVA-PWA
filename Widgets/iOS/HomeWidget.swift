import EVAKit
import SwiftUI
import WidgetKit

/// Kleinstes Widget: nur ein Haus. Tipp öffnet die App und sucht die nächste Verbindung nach Hause.
struct HomeWidget: Widget {
    let kind = "ch.b65.ov.home"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: HomeProvider()) { HomeWidgetView(entry: $0) }
            .configurationDisplayName("Nach Hause")
            .description("Ein Tipp zeigt die nächste Verbindung nach Hause.")
            .supportedFamilies([.systemSmall, .accessoryCircular])
    }
}

struct HomeEntry: TimelineEntry {
    let date: Date
    let hasHome: Bool
}

struct HomeProvider: TimelineProvider {
    private func entry() -> HomeEntry {
        HomeEntry(date: .now, hasHome: SettingsPersistence().load().homeStop != nil)
    }
    func placeholder(in context: Context) -> HomeEntry { HomeEntry(date: .now, hasHome: true) }
    func getSnapshot(in context: Context, completion: @escaping (HomeEntry) -> Void) { completion(entry()) }
    func getTimeline(in context: Context, completion: @escaping (Timeline<HomeEntry>) -> Void) {
        // Neu laden, falls Zuhause später gesetzt wird (zusätzlich lädt die App beim Speichern neu).
        completion(Timeline(entries: [entry()], policy: .after(.now.addingTimeInterval(3600))))
    }
}

struct HomeWidgetView: View {
    let entry: HomeEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        content
            .widgetURL(URL(string: entry.hasHome ? "ch.b65.ov://home" : "ch.b65.ov://settings"))
            .containerBackground(for: .widget) { family == .accessoryCircular ? AnyView(Color.clear) : AnyView(Color(.systemBackground)) }
    }

    @ViewBuilder private var content: some View {
        if entry.hasHome {
            Image(systemName: "house.fill")
                .font(.system(size: family == .accessoryCircular ? 30 : 92, weight: .semibold))
                .foregroundStyle(Color.primary)
                .accessibilityLabel("Nach Hause")
        } else if family == .accessoryCircular {
            Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 24))
                .accessibilityLabel("Zuhause nicht festgelegt")
        } else {
            VStack(spacing: 6) {
                Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 28)).foregroundStyle(.orange)
                Text("Zuhause fehlt").font(.system(size: 14, weight: .semibold))
                Text("Haltestelle in den Einstellungen eingeben").font(.system(size: 11)).foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
    }
}
