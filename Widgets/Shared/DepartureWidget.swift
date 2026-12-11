import SwiftUI
import WidgetKit

struct DepartureWidget: Widget {
    let kind = "ch.b65.ov.departures"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: kind, intent: DepartureIntent.self, provider: DepartureProvider()) {
            DepartureWidgetView(entry: $0)
        }
        .configurationDisplayName("Abfahrten")
        .description("Nächste Abfahrten deiner Haltestelle.")
        #if os(iOS)
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular, .accessoryInline, .accessoryCircular])
        #else
        .supportedFamilies([.accessoryRectangular, .accessoryInline, .accessoryCircular, .accessoryCorner])
        #endif
    }
}
