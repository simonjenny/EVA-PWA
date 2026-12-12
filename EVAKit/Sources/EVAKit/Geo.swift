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
