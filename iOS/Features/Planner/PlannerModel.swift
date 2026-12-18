import EVAKit
import Foundation
import Observation

/// Zustand des Reiseplaners (Port der Refs in TripPlannerView.vue). Bleibt beim Tab-Wechsel erhalten.
@MainActor @Observable
final class PlannerModel {
    var origin: StopResult?
    var destination: StopResult?
    var date = Date()
    var arrival = false          // itdTripDateTimeDepArr = arr
    var trips: [Trip] = []
    var loading = false
    var homeLoading = false
    var error: String?
    var homeError: String?
    var searched = false
    var loadingMore = false
    /// Planer-Optionen: nil = egal.
    var maxChanges: Int?
    var changeSpeed: String?           // "slow" | "fast" | nil (normal)
    var locationLoading = false

    var client: EFAClient = .live

    var canSearch: Bool { origin != nil && destination != nil && !loading }

    func swap() { (origin, destination) = (destination, origin) }

    func search() async {
        guard let origin, let destination else { return }
        loading = true; error = nil; trips = []; searched = true
        defer { loading = false }
        do {
            let result = try await client.planTrip(originId: origin.id, destinationId: destination.id,
                                                   at: date, arrival: arrival,
                                                   maxChanges: maxChanges, changeSpeed: changeSpeed)
            // PWA filtert bereits abgefahrene Verbindungen (nur bei Abfahrtssuche relevant).
            let now = Date().addingTimeInterval(-60)
            trips = result.filter { ($0.departure?.dateTime?.planned ?? .distantFuture) >= now || arrival }
        } catch let e as EFAError {
            error = e.errorDescription
        } catch {
            self.error = String(localized: "Verbindung konnte nicht geladen werden. Bitte prüfe deine Internetverbindung.")
        }
    }

    /// «Mein Standort» als Start: nächste Haltestelle.
    func useLocationAsOrigin(coordinate: (lat: Double, lon: Double)?, denied: Bool) async {
        homeError = nil
        guard let coordinate else {
            homeError = denied ? String(localized: "Standortzugriff verweigert.")
                           : String(localized: "Standort noch nicht verfügbar. Bitte kurz warten und erneut versuchen.")
            return
        }
        locationLoading = true
        defer { locationLoading = false }
        if let nearby = try? await client.findNearestStop(lat: coordinate.lat, lon: coordinate.lon) { origin = nearby }
        else { homeError = String(localized: "Keine Haltestelle in der Nähe gefunden.") }
    }

    /// Gespeicherte Route übernehmen und sofort suchen (jetzt, Abfahrt).
    func use(_ route: SavedRoute) async {
        origin = route.from; destination = route.to; date = Date(); arrival = false
        await search()
    }

    /// Hängt spätere Verbindungen an: neue Suche ab einer Minute nach der letzten Abfahrt.
    func loadLater() async {
        guard let origin, let destination, let last = trips.last?.departure?.dateTime?.planned else { return }
        loadingMore = true
        defer { loadingMore = false }
        guard let more = try? await client.planTrip(originId: origin.id, destinationId: destination.id,
                                                    at: last.addingTimeInterval(60), arrival: false,
                                                    maxChanges: maxChanges, changeSpeed: changeSpeed) else { return }
        let known = Set(trips.map(\.id))
        trips += more.filter { !known.contains($0.id) }
    }

    /// „Nach Hause": Ziel = Home-Stop; Start = aktuell nächste Haltestelle (ohne Standort: bisheriger Start). Danach sofort suchen.
    func takeMeHome(home: Stop, coordinate: (lat: Double, lon: Double)?, denied: Bool) async {
        homeError = nil
        let homeStop = StopResult(id: home.stopId, name: home.stopName, lat: home.lat, lon: home.lon)
        date = Date(); arrival = false
        guard let coordinate else {
            if origin != nil { destination = homeStop; await search(); return }
            homeError = denied ? String(localized: "Standortzugriff verweigert.")
                           : String(localized: "Standort noch nicht verfügbar. Bitte kurz warten und erneut versuchen.")
            return
        }
        homeLoading = true
        defer { homeLoading = false }
        do {
            guard let nearby = try await client.findNearestStop(lat: coordinate.lat, lon: coordinate.lon) else {
                homeError = String(localized: "Keine Haltestelle in der Nähe gefunden."); return
            }
            origin = nearby
            destination = homeStop
            await search()
        } catch let e as EFAError { homeError = e.errorDescription }
        catch { self.homeError = String(localized: "Unbekannter Fehler.") }
    }
}
