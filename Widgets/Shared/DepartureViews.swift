import EVAKit
import EVAUI
import SwiftUI
import WidgetKit

/// Eine Zeile: Badge, Richtung, Abfahrtszeit (fest, immer korrekt) und – im grossen Widget – live tickende Restzeit.
private struct Row: View {
    let dep: NextDeparture
    let now: Date
    var compact = false

    var body: some View {
        let tint = Countdown.urgency(dep.minutes(at: now)).color
        HStack(spacing: 8) {
            LineBadge(line: dep.line, style: dep.style, minWidth: compact ? 32 : 42)
                .font(.caption)
            Text(dep.direction).font(compact ? .caption2 : .footnote).lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
            if !compact, dep.date > now {
                Text(timerInterval: now...dep.date, pauseTime: nil, countsDown: true, showsHours: false)
                    .font(.caption2).monospacedDigit().foregroundStyle(.secondary)
                    .multilineTextAlignment(.trailing).frame(width: 42, alignment: .trailing)
            }
            Text(dep.date, format: .dateTime.hour().minute())
                .font(compact ? .caption.bold() : .subheadline.bold()).monospacedDigit().foregroundStyle(tint)
                .fixedSize()
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Linie \(dep.line) nach \(dep.direction), \(spokenCountdown(dep.minutes(at: now)))"))
    }
}

private struct Message: View {
    let entry: DepartureEntry
    var body: some View {
        switch entry.status {
        case .noStop: Text("Keine Haltestelle. Öffne ÖV und füge eine hinzu.")
        case .failed: Text("Abfahrten nicht verfügbar")
        case .ok: Text("Keine Abfahrten")
        }
    }
}

struct DepartureWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: DepartureEntry

    var body: some View {
        Group {
            switch family {
            #if os(iOS)
            case .systemSmall: list(limit: 2, compact: true)
            case .systemMedium: list(limit: 4, compact: false)
            #endif
            case .accessoryRectangular: list(limit: 2, compact: false, title: false)
            case .accessoryInline: inline
            case .accessoryCircular: circular
            #if os(watchOS)
            case .accessoryCorner: corner
            #endif
            default: list(limit: 3, compact: false)
            }
        }
        #if os(iOS)
        .containerBackground(PWA.card, for: .widget)
        #else
        .containerBackground(.fill.tertiary, for: .widget)
        #endif
    }

    private func list(limit: Int, compact: Bool, title: Bool = true) -> some View {
        VStack(alignment: .leading, spacing: title ? 6 : 4) {
            if title {
                Label(entry.stopName, systemImage: "mappin.and.ellipse")
                    .font(.caption.bold()).foregroundStyle(.secondary).lineLimit(1)
                    .padding(.bottom, 2)
            }
            if entry.departures.isEmpty {
                Message(entry: entry).font(.caption).foregroundStyle(.secondary)
            } else {
                ForEach(entry.departures.prefix(limit)) { Row(dep: $0, now: entry.date, compact: compact) }
            }
            if title { Spacer(minLength: 0) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private var inline: some View {
        if let d = entry.departures.first {
            Text("\(d.line) → \(d.direction) \(Text(d.date, style: .relative))")
        } else {
            Message(entry: entry)
        }
    }

    @ViewBuilder private var circular: some View {
        if let d = entry.departures.first {
            VStack(spacing: 0) {
                Text(d.line).font(.caption.bold()).minimumScaleFactor(0.6).lineLimit(1)
                Text(d.date, style: .relative).font(.caption2).monospacedDigit()
                    .multilineTextAlignment(.center).minimumScaleFactor(0.5)
            }
        } else {
            Image(systemName: "tram.fill")
        }
    }

    #if os(watchOS)
    @ViewBuilder private var corner: some View {
        if let d = entry.departures.first {
            Text(d.date, style: .timer).monospacedDigit()
                .widgetCurvesContent()
                .widgetLabel { Text("\(d.line) → \(d.direction)") }
        } else {
            Image(systemName: "tram.fill").widgetLabel { Message(entry: entry) }
        }
    }
    #endif
}

#if os(iOS)
#Preview("Medium", as: .systemMedium) {
    DepartureWidget()
} timeline: {
    DepartureEntry.sample
}
#endif
