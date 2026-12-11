import Foundation

/// Share-Link einer Verbindung (`…/trip/detail?from&to&date&dep`, wie in der PWA).
public struct SharedTripQuery: Equatable, Sendable {
    public let from: String, to: String, date: String, dep: String

    public init?(url: URL) {
        guard let c = URLComponents(url: url, resolvingAgainstBaseURL: false), url.absoluteString.contains("trip/detail") else { return nil }
        func q(_ n: String) -> String? { c.queryItems?.first { $0.name == n }?.value }
        guard let f = q("from"), let t = q("to") else { return nil }
        from = f; to = t; date = q("date") ?? ""; dep = q("dep") ?? "00:00"
    }

    /// Plant die Verbindung neu und wählt die mit passender Abfahrtszeit (sonst die erste).
    public func load(client: EFAClient = .live) async -> Trip? {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = EFA.timeZone
        let hm = dep.split(separator: ":").compactMap { Int($0) }
        let d = date.count == 8 ? cal.date(from: DateComponents(
            year: Int(date.prefix(4)), month: Int(date.dropFirst(4).prefix(2)), day: Int(date.suffix(2)),
            hour: hm.first, minute: hm.dropFirst().first)) : nil
        guard let trips = try? await client.planTrip(originId: from, destinationId: to, at: d ?? Date(), arrival: false) else { return nil }
        let hit = trips.first { $0.departure?.dateTime?.time.hasPrefix(dep.prefix(5)) == true } ?? trips.first
        return hit
    }
}

