import EVAKit
import SwiftUI

/// Linien-Badge (PWA: farbige Pille mit Liniennummer).
public struct LineBadge: View {
    let line: String
    let style: LineStyle
    var minWidth: CGFloat

    public init(line: String, style: LineStyle, minWidth: CGFloat = 52) {
        self.line = line; self.style = style; self.minWidth = minWidth
    }

    public init(_ serving: ServingLine?, minWidth: CGFloat = 52) {
        self.init(line: serving?.displayNumber.nonEmptyOrNil ?? "?", style: LineStyle.style(for: serving), minWidth: minWidth)
    }

    public var body: some View {
        Text(line)
            .font(.subheadline.bold())
            .foregroundStyle(style.textColor)
            .lineLimit(1)
            .padding(.horizontal, 10).padding(.vertical, 6)
            .frame(minWidth: minWidth)
            .background(style.backgroundColor, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .accessibilityLabel(Text("Linie \(line)"))
    }
}

extension String { fileprivate var nonEmptyOrNil: String? { isEmpty ? nil : self } }

public extension Countdown.Urgency {
    var color: Color {
        switch self {
        case .unknown: .secondary
        case .imminent: .red
        case .soon: .orange
        case .normal: .blue
        }
    }
}

/// Countdown-Pille: "3 min", "Jetzt", "—". Farbe nach Dringlichkeit (≤1 rot, ≤4 orange).
public struct CountdownPill: View {
    let minutes: Int?
    var secondary: Bool

    public init(minutes: Int?, secondary: Bool = false) { self.minutes = minutes; self.secondary = secondary }

    public var body: some View {
        let tint = secondary ? Color.secondary : Countdown.urgency(minutes).color
        Text(Countdown.label(minutes))
            .font(.footnote.bold()).monospacedDigit()
            .foregroundStyle(tint)
            .padding(.horizontal, 10).padding(.vertical, 5)
            .background(tint.opacity(0.14), in: Capsule())
    }
}

/// Gesprochener Countdown für VoiceOver.
public func spokenCountdown(_ minutes: Int?) -> String {
    guard let m = minutes else { return String(localized: "Zeit unbekannt") }
    if m <= 0 { return String(localized: "jetzt") }
    return m == 1 ? String(localized: "in 1 Minute") : String(localized: "in \(m) Minuten")
}

/// Eine Abfahrtszeile; tickt alle 15 s (Port von DepartureRow.vue).
public struct DepartureRowView: View {
    let departure: Departure
    let times: [Departure]
    let fetchedAt: Date?
    var bordered: Bool

    public init(departure: Departure, times: [Departure]? = nil, fetchedAt: Date?, bordered: Bool = false) {
        self.departure = departure; self.times = times ?? [departure]
        self.fetchedAt = fetchedAt; self.bordered = bordered
    }

    public init(group: DepartureGroup, fetchedAt: Date?) {
        self.init(departure: group.departure, times: group.times, fetchedAt: fetchedAt)
    }

    public var body: some View {
        TimelineView(.periodic(from: .now, by: 15)) { ctx in
            let mins = times.prefix(2).map { Countdown.minutes($0, fetchedAt: fetchedAt, now: ctx.date) }
            let direction = departure.servingLine?.direction ?? ""
            HStack(spacing: 12) {
                LineBadge(departure.servingLine)
                Text(direction).font(.footnote).foregroundStyle(.secondary).lineLimit(2)
                Spacer(minLength: 4)
                ForEach(Array(mins.enumerated()), id: \.offset) { i, m in
                    CountdownPill(minutes: m, secondary: i > 0)
                }
            }
            .padding(.horizontal, 8).padding(.vertical, 10)
            .background(bordered ? AnyShapeStyle(.background) : AnyShapeStyle(.quaternary.opacity(0.5)),
                        in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay {
                if bordered { RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(.quaternary) }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(spoken(direction: direction, mins: mins)))
        }
    }

    private func spoken(direction: String, mins: [Int?]) -> String {
        let line = departure.servingLine?.displayNumber ?? "?"
        var s = String(localized: "Linie \(line)")
        if !direction.isEmpty { s += String(localized: " Richtung \(direction)") }
        s += ", " + (mins.first.map(spokenCountdown) ?? "")
        if mins.count > 1 { s += String(localized: ", danach \(spokenCountdown(mins[1]))") }
        return s
    }
}

/// Fehlerbox mit optionalem „Erneut versuchen“ (Port von ErrorBox.vue).
public struct ErrorBox: View {
    let message: String
    var retry: (() -> Void)?

    public init(_ message: String, retry: (() -> Void)? = nil) { self.message = message; self.retry = retry }

    public var body: some View {
        HStack(spacing: 12) {
            Text(message).font(.subheadline).foregroundStyle(.red).frame(maxWidth: .infinity, alignment: .leading)
            if let retry {
                Button("Erneut versuchen", action: retry).font(.subheadline.bold()).frame(minHeight: 44)
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
        .background(.red.opacity(0.1), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

/// Platzhalterzeilen beim ersten Laden (Port von SkeletonRows.vue).
public struct SkeletonRows: View {
    let count: Int
    public init(count: Int = 2) { self.count = count }

    public var body: some View {
        VStack(spacing: 6) {
            ForEach(0..<count, id: \.self) { _ in
                DepartureRowView(departure: Departure(countdown: 5, servingLine: ServingLine(number: "00", direction: "Haltestelle Richtung")),
                                 fetchedAt: nil)
            }
        }
        .redacted(reason: .placeholder)
        .accessibilityHidden(true)
    }
}

/// „Zuletzt aktualisiert: 14:32“ (PWA-Statuszeile).
public struct UpdatedLabel: View {
    let date: Date
    public init(_ date: Date) { self.date = date }
    public var body: some View {
        Text("Zuletzt aktualisiert: \(date.formatted(date: .omitted, time: .shortened))")
    }
}

/// Beispieldaten für Previews (iOS, Watch, Widgets).
public enum PreviewSamples {
    public static let stop = Stop(stopId: "51000001", stopName: "Aeschenplatz")

    public static func departures(now: Date = Date()) -> [Departure] {
        [("10", "Dornach, Bahnhof", 2, 4), ("8", "Neuweilerstrasse", 5, 4), ("37", "Bad. Bahnhof", 9, 3), ("S3", "Olten", 14, 2)]
            .map { line, dir, min, mot in
                Departure(stopID: "51000001", countdown: min,
                          servingLine: ServingLine(number: line, motType: mot, direction: dir))
            }
    }
}
