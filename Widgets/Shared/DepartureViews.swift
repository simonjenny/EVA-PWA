import EVAKit
import EVAUI
import SwiftUI
import WidgetKit

/// Widget-Farbe der Restzeit: Rot/Orange wie in der App, normal = Weiss (Blau war auf dunklem Grund schlecht lesbar).
private func widgetTint(_ m: Int?, _ text: Color?) -> Color {
    let u = Countdown.urgency(m)
    return u == .normal ? (text ?? .primary) : u.color
}

/// Bei 0 Minuten zeigen die Widgets «🚌💨» statt «Jetzt».
private func busLabel(_ m: Int?, _ dep: NextDeparture, _ now: Date) -> String {
    if let m, m <= 0 { return "🚌💨" }
    return Countdown.label(m, departure: dep.date, now: now)
}

/// Eine Zeile (mittleres Widget): Badge, Richtung, grosse Restzeit; Zeilenhintergrund in der Linienfarbe.
private struct Row: View {
    let dep: NextDeparture
    let now: Date
    var text: Color?
    var compact = false
    var fill = false

    var body: some View {
        let m = dep.minutes(at: now)
        HStack(spacing: 12) {
            LineBadge(line: dep.line, style: dep.style, minWidth: 52)
            Text(dep.direction).font(.system(size: 16, weight: .semibold)).lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(busLabel(m, dep, now)).font(.system(size: 22, weight: .heavy, design: .rounded)).monospacedDigit()
                .foregroundStyle(widgetTint(m, text)).fixedSize()
        }
        .padding(.horizontal, 10).padding(.vertical, 8)
        .frame(maxHeight: fill ? .infinity : nil)
        .background(dep.style.backgroundColor.opacity(0.16), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Linie \(dep.line) nach \(dep.direction), \(spokenCountdown(m))"))
    }
}

/// Kleines Widget: genau eine Abfahrt, gross.
private struct Hero: View {
    let dep: NextDeparture
    let next: NextDeparture?
    let now: Date
    var text: Color?

    var body: some View {
        let m = dep.minutes(at: now)
        let tint = widgetTint(m, text)
        VStack(alignment: .leading, spacing: 5) {
            Text(dep.line).font(.system(size: 28, weight: .heavy, design: .rounded))
                .foregroundStyle(dep.style.textColor).lineLimit(1).minimumScaleFactor(0.6)
                .padding(.horizontal, 12).padding(.vertical, 2)
                .background(dep.style.backgroundColor, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            Text(dep.direction).font(.system(size: 16, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.8)
            Spacer(minLength: 0)
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(m <= 0 ? "🚌💨" : m > 60 ? Countdown.label(m, departure: dep.date, now: now) : "\(m)")
                    .font(.system(size: 48, weight: .heavy, design: .rounded)).foregroundStyle(tint)
                    .minimumScaleFactor(0.6).lineLimit(1)
                if m > 0 && m <= 60 { Text("Min.").font(.system(size: 20, weight: .bold, design: .rounded)).foregroundStyle(tint) }
            }
            if let next {
                Text("danach \(busLabel(next.minutes(at: now), next, now))").font(.system(size: 15, weight: .semibold)).foregroundStyle((text ?? .primary).opacity(0.75))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Linie \(dep.line) nach \(dep.direction), \(spokenCountdown(m))"))
    }
}

private struct Message: View {
    let entry: DepartureEntry
    var body: some View {
        switch entry.status {
        case .noStop: Text("Keine Haltestelle. Öffne Eki, füge eine hinzu oder erlaube den Standortzugriff.")
        case .failed: Text("Abfahrten nicht verfügbar")
        case .ok: Text("Keine Abfahrten")
        }
    }
}

struct DepartureWidgetView: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.colorScheme) private var scheme
    let entry: DepartureEntry

    private var textColor: Color? { entry.configuration.textColor.color }

    var body: some View {
        Group {
            switch family {
            #if os(iOS)
            case .systemSmall: small
            case .systemMedium: list(limit: 2, compact: false)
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
        .foregroundStyle(textColor ?? .primary)
        .containerBackground(for: .widget) {
            if let custom = entry.configuration.backgroundColor.color {
                custom
            } else {
                ZStack {
                    PWA.card
                    (entry.departures.first?.style.backgroundColor ?? PWA.blue).opacity(scheme == .dark ? 0.05 : 0.18)
                }
            }
        }
        #else
        .containerBackground(.fill.tertiary, for: .widget)
        #endif
    }

    @ViewBuilder private var small: some View {
        VStack(alignment: .leading, spacing: 6) {
            stopLabel(size: 15, lines: 1)
            if let d = entry.departures.first {
                Hero(dep: d, next: entry.departures.dropFirst().first, now: entry.date, text: textColor)
            } else {
                Message(entry: entry).font(.caption).foregroundStyle(.secondary)
                Spacer(minLength: 0)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Haltestellenname in Primärfarbe (Blau auf dunklem Grund war zu schwach), nur das Symbol bleibt blau.
    private func stopLabel(size: CGFloat, lines: Int) -> some View {
        Label {
            Text(entry.stopName).foregroundStyle(textColor ?? .primary)
        } icon: {
            Image(systemName: "mappin.circle.fill").foregroundStyle(textColor ?? .primary)
        }
        .font(.system(size: size, weight: .bold)).lineLimit(lines).minimumScaleFactor(0.8)
    }

    private func list(limit: Int, compact: Bool, title: Bool = true) -> some View {
        VStack(alignment: .leading, spacing: title ? 6 : 4) {
            if title {
                stopLabel(size: 19, lines: 1)
            }
            if entry.departures.isEmpty {
                Message(entry: entry).font(.caption).foregroundStyle(.secondary)
            } else {
                ForEach(entry.departures.prefix(limit)) {
                    Row(dep: $0, now: entry.date, text: textColor, compact: compact, fill: title)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private var inline: some View {
        if let d = entry.departures.first {
            Text("\(d.line) → \(d.direction) \(Countdown.label(d.minutes(at: entry.date), departure: d.date, now: entry.date))")
        } else {
            Message(entry: entry)
        }
    }

    @ViewBuilder private var circular: some View {
        if let d = entry.departures.first {
            VStack(spacing: 0) {
                Text(d.line).font(.caption.bold()).minimumScaleFactor(0.6).lineLimit(1)
                Text(Countdown.label(d.minutes(at: entry.date), departure: d.date, now: entry.date)).font(.caption2).monospacedDigit()
                    .multilineTextAlignment(.center).minimumScaleFactor(0.5)
            }
        } else {
            Image(systemName: "tram.fill")
        }
    }

    #if os(watchOS)
    @ViewBuilder private var corner: some View {
        if let d = entry.departures.first {
            Text(Countdown.label(d.minutes(at: entry.date), departure: d.date, now: entry.date)).monospacedDigit()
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
