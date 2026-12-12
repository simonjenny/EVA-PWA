import Foundation
import Observation

/// „In deiner Nähe“ (Port der nearbyStop-Logik aus HomeView.vue): nächste Haltestelle zum Standort,
/// nur wenn sie nicht schon konfiguriert ist. Abfahrten werden erst geladen, wenn sie aufgeklappt ist.
@MainActor @Observable
public final class NearbyBoard {
    public private(set) var stop: StopResult?
    public private(set) var departures: [Departure] = []
    public private(set) var loading = false
    public private(set) var error: String?
    public private(set) var fetchedAt: Date?
    public var expanded = false
    /// Erst nach dem ersten Suchversuch mit Standort `true` (steuert den Start-Skeleton).
    public private(set) var resolved = false

    @ObservationIgnored private let client: EFAClient
    public init(client: EFAClient = .live) { self.client = client }

    public func update(lat: Double?, lon: Double?, configured: [Stop], maxDepartures: Int) async {
        guard let lat, let lon else { stop = nil; return }
        defer { resolved = true }
        do {
            // Nächste Haltestelle, die noch nicht konfiguriert ist (die PWA zeigt sonst nichts an).
            guard let nearest = try await client.findNearestStops(lat: lat, lon: lon)
                .first(where: { p in !configured.contains { $0.stopId == p.id } }) else { stop = nil; return }
            stop = nearest
            if expanded { await fetchDepartures(maxDepartures: maxDepartures) }
        } catch {
            stop = nil
        }
    }

    public func fetchDepartures(maxDepartures: Int) async {
        guard let stop else { return }
        loading = true; error = nil
        do {
            let all = try await client.getDepartures(stopId: stop.id)
            let now = Date()
            departures = Array(Countdown.sorted(all, fetchedAt: now).prefix(maxDepartures))
            fetchedAt = now
        } catch {
            self.error = error.localizedDescription
        }
        loading = false
    }

    public func toggle(maxDepartures: Int) async {
        expanded.toggle()
        if expanded { await fetchDepartures(maxDepartures: maxDepartures) }
    }
}
