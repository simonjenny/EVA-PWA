import Foundation
import Observation

/// Abfahrtsdaten pro Haltestelle (Port der `stopData`-Logik aus HomeView.vue).
/// Bei Fehlern bleibt der letzte bekannte Stand samt Zeitstempel erhalten.
@MainActor @Observable
public final class DepartureBoard {
    public struct State: Equatable, Sendable {
        public var departures: [Departure] = []
        public var fetchedAt: Date?
        public var loading = true
        public var error: String?
        public var allDepartures: [Departure] = []
        public var allLoading = false
        public var allFetchedAt: Date?
        public init(departures: [Departure] = [], fetchedAt: Date? = nil, loading: Bool = true, error: String? = nil,
                    allDepartures: [Departure] = [], allLoading: Bool = false, allFetchedAt: Date? = nil) {
            self.departures = departures; self.fetchedAt = fetchedAt; self.loading = loading; self.error = error
            self.allDepartures = allDepartures; self.allLoading = allLoading; self.allFetchedAt = allFetchedAt
        }
    }

    public private(set) var states: [String: State] = [:]
    @ObservationIgnored private let client: EFAClient

    public init(client: EFAClient = .live) { self.client = client }

    public func state(for stop: Stop) -> State { states[stop.id] ?? State() }

    /// Letzter erfolgreicher Abruf über alle Haltestellen.
    public var lastUpdated: Date? { states.values.compactMap(\.fetchedAt).max() }

    /// Alle Haltestellen parallel laden; unbekannte Einträge werden entfernt.
    public func refresh(stops: [Stop], maxDepartures: Int, expanded: Set<String> = []) async {
        states = states.filter { key, _ in stops.contains { $0.id == key } }
        await withTaskGroup(of: Void.self) { group in
            for stop in stops {
                group.addTask { await self.fetch(stop, maxDepartures: maxDepartures) }
                if expanded.contains(stop.id) {
                    group.addTask { await self.fetchAll(stop, maxDepartures: maxDepartures) }
                }
            }
        }
    }

    public func fetch(_ stop: Stop, maxDepartures: Int) async {
        states[stop.id, default: State()].loading = true
        do {
            let all = try await client.getDepartures(stopId: stop.stopId)
            let now = Date()
            let shown = Countdown.filter(all, with: stop.filters).prefix(maxDepartures)
            states[stop.id, default: State()].departures = Array(shown)
            states[stop.id, default: State()].fetchedAt = now
            states[stop.id, default: State()].error = nil
        } catch {
            // Abgebrochene Abfrage (View-Neuaufbau, Loop-Neustart) ist kein Verbindungsfehler.
            if !Task.isCancelled, (error as? URLError)?.code != .cancelled {
                states[stop.id, default: State()].error = error.localizedDescription
            }
        }
        states[stop.id, default: State()].loading = false
    }

    /// Alle Abfahrten ohne Filter (aufgeklappte Karte), nach Countdown sortiert.
    public func fetchAll(_ stop: Stop, maxDepartures: Int) async {
        states[stop.id, default: State()].allLoading = true
        if let all = try? await client.getDepartures(stopId: stop.stopId) {
            let now = Date()
            states[stop.id, default: State()].allDepartures =
                Array(Countdown.sorted(all, fetchedAt: now).prefix(maxDepartures))
            states[stop.id, default: State()].allFetchedAt = now
        }
        states[stop.id, default: State()].allLoading = false
    }

    /// Fehlende Koordinaten nachladen (PWA `ensureStopCoords`).
    public func resolveMissingCoords(in store: SettingsStore) async {
        for stop in store.stops where stop.lat == nil || stop.lon == nil {
            if let c = await client.resolveStopCoords(stopId: stop.stopId) {
                store.setStopCoords(stopId: stop.stopId, lat: c.lat, lon: c.lon)
            }
        }
    }
}
