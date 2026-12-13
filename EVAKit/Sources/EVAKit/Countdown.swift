import Foundation

/// Countdown- und Filterlogik (Port von `getCountdownMinutes`, `filterDepartures`, `useCountdown`).
public enum Countdown {
    public enum Urgency: Sendable, Equatable {
        case unknown   // grau
        case imminent  // ≤ 1 min, rot
        case soon      // ≤ 4 min, orange
        case normal    // blau
    }

    /// Minuten bis zur Abfahrt (negativ = bereits abgefahren).
    /// EFA-`countdown` minus seit dem Abruf vergangene volle Minuten; Fallback: aus Abfahrtszeit.
    public static func minutes(_ dep: Departure, fetchedAt: Date?, now: Date = Date()) -> Int? {
        if let raw = dep.countdown {
            guard let fetchedAt else { return raw }
            return raw - Int((now.timeIntervalSince(fetchedAt) / 60).rounded(.down))
        }
        guard let date = dep.departureDate else { return nil }
        return Int((date.timeIntervalSince(now) / 60).rounded(.down))
    }

    public static func urgency(_ minutes: Int?) -> Urgency {
        guard let m = minutes else { return .unknown }
        if m <= 1 { return .imminent }
        if m <= 4 { return .soon }
        return .normal
    }

    /// "—", "Jetzt", "1 min", "N min"; ab > 60 min die Uhrzeit ("14:32").
    /// `departure`: echte Abfahrtszeit; ohne sie wird sie aus `now + minutes` abgeleitet (±1 min genau).
    public static func label(_ minutes: Int?, departure: Date? = nil, now: Date = Date()) -> String {
        guard let m = minutes else { return "—" }
        if m <= 0 { return String(localized: "Jetzt") }
        if m > 60 {
            let t = departure ?? now.addingTimeInterval(TimeInterval(m * 60))
            return t.formatted(date: .omitted, time: .shortened)
        }
        return String(localized: "\(m) min")
    }

    /// Nach Countdown aufsteigend, unbekannte zuletzt (stabil).
    public static func sorted(_ deps: [Departure], fetchedAt: Date?, now: Date = Date()) -> [Departure] {
        deps.enumerated().sorted { a, b in
            let am = minutes(a.element, fetchedAt: fetchedAt, now: now)
            let bm = minutes(b.element, fetchedAt: fetchedAt, now: now)
            switch (am, bm) {
            case let (x?, y?): return x != y ? x < y : a.offset < b.offset
            case (nil, nil): return a.offset < b.offset
            case (nil, _): return false
            case (_, nil): return true
            }
        }.map(\.element)
    }

    /// Leere Filterliste = keine Filterung. Teilstring-Match, case-insensitive (wie PWA).
    public static func filter(_ deps: [Departure], with filters: [StopFilter]) -> [Departure] {
        guard !filters.isEmpty else { return deps }
        return deps.filter { dep in
            let line = (dep.servingLine?.displayNumber ?? "").lowercased()
            let dir = (dep.servingLine?.direction ?? "").lowercased()
            return filters.contains { f in
                let fl = f.line.lowercased().trimmingCharacters(in: .whitespaces)
                let fd = f.direction.lowercased().trimmingCharacters(in: .whitespaces)
                return (f.line.isEmpty || line.contains(fl)) && (f.direction.isEmpty || dir.contains(fd))
            }
        }
    }
}
