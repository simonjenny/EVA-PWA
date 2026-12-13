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
            .font(.system(size: 14, weight: .bold))
            .foregroundStyle(style.textColor)
            .lineLimit(1)
            .padding(.horizontal, 12).padding(.vertical, 6)
            .frame(minWidth: minWidth)
            .background(style.backgroundColor, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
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

private struct ShowClockKey: EnvironmentKey { static let defaultValue = false }
public extension EnvironmentValues {
    /// true → Pillen zeigen die Abfahrtszeit (HH:mm) statt Minuten.
    var showClock: Bool {
        get { self[ShowClockKey.self] }
        set { self[ShowClockKey.self] = newValue }
    }
}

/// Countdown-Pille: "3 min", "Jetzt", "—". Farbe nach Dringlichkeit (≤1 rot, ≤4 orange).
public struct CountdownPill: View {
    let minutes: Int?
    var secondary: Bool
    var clock: Date?
    /// Abfahrt schaffst du zu Fuss nicht mehr: grau und durchgestrichen.
    var unreachable: Bool
    @Environment(\.showClock) private var showClock

    public init(minutes: Int?, secondary: Bool = false, clock: Date? = nil, unreachable: Bool = false) {
        self.minutes = minutes; self.secondary = secondary; self.clock = clock; self.unreachable = unreachable
    }

    public var body: some View {
        let u = Countdown.urgency(minutes)
        let muted = secondary || u == .unknown || unreachable
        // Farbe nur mit Bedeutung: normal = Standardtext, bald = orange, jetzt = rot, Folgezeit = grau.
        let tint: Color = muted ? PWA.secondary : (u == .imminent ? .red : u == .soon ? .orange : PWA.label)
        Text(showClock && (minutes ?? 0) > 0 && clock != nil ? clock!.formatted(date: .omitted, time: .shortened) : Countdown.label(minutes, departure: clock))
            .font(.system(size: secondary ? 13 : 16, weight: secondary ? .medium : .bold)).monospacedDigit()
            .foregroundStyle(tint)
            .strikethrough(unreachable)
            .frame(minWidth: 44, alignment: .trailing)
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
    /// Gleis nur zeigen, wenn es an der Haltestelle mehrere gibt (sonst Rauschen).
    let showPlatform: Bool
    /// Gehzeit zur Haltestelle in Minuten (nil = unbekannt, nichts wird ausgegraut).
    let walkMinutes: Int?

    public init(departure: Departure, times: [Departure]? = nil, fetchedAt: Date?, showPlatform: Bool = true, walkMinutes: Int? = nil) {
        self.departure = departure; self.times = times ?? [departure]
        self.fetchedAt = fetchedAt; self.showPlatform = showPlatform; self.walkMinutes = walkMinutes
    }

    public init(group: DepartureGroup, fetchedAt: Date?, showPlatform: Bool = true, walkMinutes: Int? = nil) {
        self.init(departure: group.departure, times: group.times, fetchedAt: fetchedAt, showPlatform: showPlatform, walkMinutes: walkMinutes)
    }

    /// true, wenn die Abfahrten auf mehr als ein Gleis/Steig verteilt sind.
    public static func hasMultiplePlatforms(_ deps: [Departure]) -> Bool {
        Set(deps.map(\.platformName).filter { !$0.isEmpty }).count > 1
    }

    public var body: some View {
        TimelineView(.periodic(from: .now, by: 15)) { ctx in
            let mins = times.prefix(2).map { Countdown.minutes($0, fetchedAt: fetchedAt, now: ctx.date) }
            let direction = departure.servingLine?.direction ?? ""
            HStack(spacing: 12) {
                LineBadge(departure.servingLine)
                VStack(alignment: .leading, spacing: 2) {
                    Text(direction).font(.system(size: 13)).foregroundStyle(PWA.secondary).lineLimit(1)
                    if showPlatform, !departure.platformName.isEmpty {
                        Text("Gleis/Steig \(departure.platformName)").font(.system(size: 11)).foregroundStyle(PWA.secondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if departure.cancelled {
                    Text("Fällt aus").font(.system(size: 13, weight: .bold)).foregroundStyle(.red)
                } else if let d = departure.servingLine?.delay, d > 0 {
                    Text("+\(d)").font(.system(size: 12, weight: .semibold)).monospacedDigit().foregroundStyle(.orange)
                }
                if !departure.cancelled {
                    ForEach(Array(mins.enumerated()), id: \.offset) { i, m in
                        CountdownPill(minutes: m, secondary: i > 0, clock: times.prefix(2).map(\.departureDate)[i],
                                      unreachable: Reachability.isUnreachable(minutes: m, walkMinutes: walkMinutes))
                    }
                }
            }
            .padding(.horizontal, 4).padding(.vertical, 10)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(spoken(direction: direction, mins: mins)))
        }
    }

    private func spoken(direction: String, mins: [Int?]) -> String {
        let line = departure.servingLine?.displayNumber ?? "?"
        var s = String(localized: "Linie \(line)")
        if !direction.isEmpty { s += String(localized: " Richtung \(direction)") }
        if departure.cancelled { return s + String(localized: ", fällt aus") }
        s += ", " + (mins.first.map(spokenCountdown) ?? "")
        if Reachability.isUnreachable(minutes: mins.first ?? nil, walkMinutes: walkMinutes) {
            s += String(localized: ", zu Fuss nicht mehr erreichbar")
        }
        if let d = departure.servingLine?.delay, d > 0 { s += String(localized: ", \(d) Minuten verspätet") }
        if !departure.platformName.isEmpty { s += String(localized: ", Gleis/Steig \(departure.platformName)") }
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
            Text(message).font(.system(size: 14)).foregroundStyle(.red).frame(maxWidth: .infinity, alignment: .leading)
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
            ForEach(0..<count, id: \.self) { i in
                HStack(spacing: 12) {
                    RoundedRectangle(cornerRadius: 12).fill(PWA.skeleton).frame(width: 48, height: 28)
                    RoundedRectangle(cornerRadius: 8).fill(PWA.skeleton).frame(height: 16)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.trailing, i % 2 == 0 ? 80 : 120)
                    Capsule().fill(PWA.skeleton).frame(width: 56, height: 28)
                }
                .padding(.horizontal, 4).padding(.vertical, 10)
            }
        }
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
