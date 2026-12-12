import Foundation

/// Port von `haversineKm` (HomeView) und `formatDistance` (useCountdown).
public enum Geo {
    public static func haversineKm(_ lat1: Double, _ lon1: Double, _ lat2: Double, _ lon2: Double) -> Double {
        let r = 6371.0
        let dLat = (lat2 - lat1) * .pi / 180
        let dLon = (lon2 - lon1) * .pi / 180
        let a = pow(sin(dLat / 2), 2) + cos(lat1 * .pi / 180) * cos(lat2 * .pi / 180) * pow(sin(dLon / 2), 2)
        return r * 2 * atan2(a.squareRoot(), (1 - a).squareRoot())
    }

    /// "350 m" / "1.2 km"; nil ohne Entfernung. (Punkt als Dezimaltrenner wie in der PWA.)
    public static func formatDistance(km: Double?) -> String? {
        guard let km else { return nil }
        if km < 1 { return "\(Int((km * 1000).rounded())) m" }
        return String(format: "%.1f km", locale: Locale(identifier: "en_US_POSIX"), km)
    }

    /// Angepinnte zuerst, dann nach Entfernung; ohne Koordinaten ans Ende (stabil). Ohne Standort: Reihenfolge der Liste.
    public static func sorted(_ stops: [Stop], lat: Double?, lon: Double?) -> [Stop] {
        let byDistance = sortedByDistance(stops, lat: lat, lon: lon)
        return byDistance.filter(\.pinned) + byDistance.filter { !$0.pinned }
    }

    private static func sortedByDistance(_ stops: [Stop], lat: Double?, lon: Double?) -> [Stop] {
        guard let lat, let lon else { return stops }
        func d(_ s: Stop) -> Double? {
            guard let a = s.lat, let b = s.lon else { return nil }
            return haversineKm(lat, lon, a, b)
        }
        return stops.enumerated().sorted { x, y in
            switch (d(x.element), d(y.element)) {
            case let (a?, b?): return a != b ? a < b : x.offset < y.offset
            case (nil, nil): return x.offset < y.offset
            case (nil, _): return false
            case (_, nil): return true
            }
        }.map(\.element)
    }

    public static func distanceKm(from lat: Double?, _ lon: Double?, to stop: Stop) -> Double? {
        guard let lat, let lon, let a = stop.lat, let b = stop.lon else { return nil }
        return haversineKm(lat, lon, a, b)
    }
}

/// „Erreichst du die noch?“: Gehzeit zur Haltestelle und welche Abfahrten sie nicht mehr schaffen.
public enum Reachability {
    /// Weiter weg als das gehst du nicht zu Fuss – dann keine Gehzeit (und kein Ausgrauen).
    static let maxWalkKm = 2.0

    /// Luftlinie × 1.3 (Umweg) bei 5 km/h, aufgerundet, mindestens 1 Minute. nil ohne Entfernung oder zu weit.
    public static func walkMinutes(km: Double?) -> Int? {
        guard let km, km <= maxWalkKm else { return nil }
        return max(1, Int((km * 1.3 / 5 * 60).rounded(.up)))
    }

    public static func isUnreachable(minutes: Int?, walkMinutes: Int?) -> Bool {
        guard let m = minutes, let w = walkMinutes else { return false }
        return m < w
    }

    /// Erreichbare Abfahrten plus pro Linie die letzte nicht mehr erreichbare (wird durchgestrichen gezeigt),
    /// damit nach dem Gruppieren (max. 2 Zeiten je Linie) immer eine erreichbare Zeit sichtbar bleibt.
    public static func arrange(_ deps: [Departure], walkMinutes: Int?, fetchedAt: Date?, now: Date = Date()) -> [Departure] {
        guard let walkMinutes else { return deps }
        var lastMissed: [String: Int] = [:]
        var keep = Set<Int>()
        for (i, d) in deps.enumerated() {
            if isUnreachable(minutes: Countdown.minutes(d, fetchedAt: fetchedAt, now: now), walkMinutes: walkMinutes) {
                lastMissed[d.servingLine?.displayNumber ?? "?"] = i
            } else { keep.insert(i) }
        }
        keep.formUnion(lastMissed.values)
        return deps.enumerated().filter { keep.contains($0.offset) }.map(\.element)
    }
}
