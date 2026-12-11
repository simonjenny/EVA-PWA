import Foundation

/// Abfahrt in Kurzform für Widgets, Complications und Watch (ohne Abhängigkeit von EFA-Rohmodellen).
public struct NextDeparture: Sendable, Hashable, Identifiable {
    public var line: String
    public var direction: String
    public var date: Date
    public var motType: Int
    public var platform: String
    public var realtime: Bool

    public init(line: String, direction: String, date: Date, motType: Int = 5, platform: String = "", realtime: Bool = false) {
        self.line = line; self.direction = direction; self.date = date
        self.motType = motType; self.platform = platform; self.realtime = realtime
    }

    public var id: String { "\(line)|\(direction)|\(date.timeIntervalSince1970)" }
    public var style: LineStyle { LineStyle.style(number: line, motType: motType) }

    /// Volle Minuten bis zur Abfahrt (wie `Countdown.minutes`: abgerundet).
    public func minutes(at now: Date) -> Int { Int((date.timeIntervalSince(now) / 60).rounded(.down)) }
}

/// Ein Timeline-Eintrag: ab `date` gelten `departures` (alle noch nicht abgefahren).
public struct DepartureSlot: Sendable, Hashable {
    public var date: Date
    public var departures: [NextDeparture]
    public init(date: Date, departures: [NextDeparture]) { self.date = date; self.departures = departures }
}

public enum NextDepartures {
    /// Gefiltert, noch nicht abgefahren, aufsteigend nach (Echtzeit-)Abfahrt.
    public static func make(from deps: [Departure], filters: [StopFilter], now: Date = Date()) -> [NextDeparture] {
        Countdown.filter(deps, with: filters)
            .compactMap { d -> NextDeparture? in
                guard let sl = d.servingLine, let date = d.departureDate, date >= now.addingTimeInterval(-30) else { return nil }
                return NextDeparture(line: sl.displayNumber, direction: sl.direction, date: date,
                                     motType: sl.motType, platform: d.platformName, realtime: sl.realtime)
            }
            .sorted { $0.date < $1.date }
    }

    /// Mehrere Einträge, damit das Widget ohne Neuladen weiterläuft: einer jetzt, dann je einer pro Abfahrt.
    public static func slots(_ list: [NextDeparture], now: Date = Date(), maxEntries: Int = 6, perEntry: Int = 4) -> [DepartureSlot] {
        var slots: [DepartureSlot] = []
        var times = [now] + list.prefix(maxEntries - 1).map(\.date).filter { $0 > now }
        times = Array(times.prefix(maxEntries))
        for t in times {
            let rest = list.filter { $0.date >= t }.prefix(perEntry)
            slots.append(DepartureSlot(date: t, departures: Array(rest)))
        }
        return slots
    }

    /// Budget-schonend: frühestens in 5, spätestens in 20 Minuten (≈ 72 Reloads/Tag), sonst wenn die Slots ausgehen.
    public static func reloadDate(slots: [DepartureSlot], now: Date = Date()) -> Date {
        let last = slots.last?.date ?? now
        return max(now.addingTimeInterval(5 * 60), min(last, now.addingTimeInterval(20 * 60)))
    }

    /// Lädt Abfahrten; `line`/`direction` (Widget-Konfiguration) ersetzen die Filter der Haltestelle.
    public static func fetch(stop: Stop, line: String? = nil, direction: String? = nil,
                             client: EFAClient = .live, now: Date = Date()) async throws -> [NextDeparture] {
        let l = (line ?? "").trimmingCharacters(in: .whitespaces)
        let d = (direction ?? "").trimmingCharacters(in: .whitespaces)
        let filters = (l.isEmpty && d.isEmpty) ? stop.filters : [StopFilter(line: l, direction: d)]
        return make(from: try await client.getDepartures(stopId: stop.stopId), filters: filters, now: now)
    }
}
