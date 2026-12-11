import CoreLocation
import EVAKit
import WidgetKit

struct DepartureEntry: TimelineEntry {
    enum Status: Equatable { case ok, noStop, failed }
    var date: Date
    var stopName: String
    var departures: [NextDeparture]
    var status: Status = .ok
    var configuration = DepartureIntent()
}

struct DepartureProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> DepartureEntry { .sample }

    #if os(watchOS)
    // watchOS verlangt Empfehlungen für den Smart Stack; eine Standardkonfiguration genügt.
    func recommendations() -> [AppIntentRecommendation<DepartureIntent>] {
        [AppIntentRecommendation(intent: DepartureIntent(), description: "Abfahrten")]
    }

    /// Smart Stack: Widget rückt nach oben, sobald man sich einer gespeicherten Haltestelle nähert (150 m).
    @available(watchOS 11.0, *)
    func relevance() async -> WidgetRelevance<DepartureIntent> {
        let attrs = SettingsPersistence().load().stops.compactMap { s -> WidgetRelevanceAttribute<DepartureIntent>? in
            guard let lat = s.lat, let lon = s.lon else { return nil }
            let intent = DepartureIntent(); intent.stop = StopEntity(s)
            let region = CLCircularRegion(center: .init(latitude: lat, longitude: lon), radius: 150, identifier: s.id)
            return WidgetRelevanceAttribute(configuration: intent, context: .location(region))
        }
        return WidgetRelevance(attrs)
    }
    #endif

    func snapshot(for configuration: DepartureIntent, in context: Context) async -> DepartureEntry {
        if context.isPreview { return .sample }
        return await load(configuration, now: Date()).first ?? .sample
    }

    func timeline(for configuration: DepartureIntent, in context: Context) async -> Timeline<DepartureEntry> {
        let now = Date()
        let entries = await load(configuration, now: now)
        // Reload-Policy: 5–20 min (Budget), früher nur wenn die Slots ausgehen.
        let slots = entries.map { DepartureSlot(date: $0.date, departures: $0.departures) }
        return Timeline(entries: entries, policy: .after(NextDepartures.reloadDate(slots: slots, now: now)))
    }

    private func resolveStop(_ c: DepartureIntent) async -> Stop? {
        let data = SettingsPersistence().load()
        let all = data.stops + [data.homeStop].compactMap { $0 }
        if let id = c.stop?.id, let s = all.first(where: { $0.id == id }) { return s }
        // Nichts gewählt: nächste Haltestelle (wie in der App zuoberst), sonst die erste der Liste.
        // ponytail: letzte bekannte Position des Systems; ohne Berechtigung/Fix gilt die Listenreihenfolge.
        let loc = CLLocationManager().location?.coordinate
        if let s = Geo.sorted(data.stops, lat: loc?.latitude, lon: loc?.longitude).first ?? data.homeStop { return s }
        // Noch nichts synchronisiert: nächste Haltestelle per GPS (wie die „In der Nähe“-Karte).
        guard let loc, let n = try? await EFAClient.live.findNearestStops(lat: loc.latitude, lon: loc.longitude).first else { return nil }
        return Stop(stopId: n.id, stopName: n.name, lat: n.lat, lon: n.lon)
    }

    private func load(_ c: DepartureIntent, now: Date) async -> [DepartureEntry] {
        guard let stop = await resolveStop(c) else {
            return [DepartureEntry(date: now, stopName: "", departures: [], status: .noStop, configuration: c)]
        }
        do {
            let list = try await NextDepartures.fetch(stop: stop, line: c.line, direction: c.direction, now: now)
            // Ein Eintrag pro Minute (30 Min.), damit die angezeigten Minuten ohne Neuladen stimmen.
            return (0..<30).map { k in
                let t = now.addingTimeInterval(Double(k) * 60)
                return DepartureEntry(date: t, stopName: stop.stopName,
                                      departures: Array(list.filter { $0.date >= t }.prefix(4)), configuration: c)
            }
        } catch {
            return [DepartureEntry(date: now, stopName: stop.stopName, departures: [], status: .failed, configuration: c)]
        }
    }
}

extension DepartureEntry {
    static var sample: DepartureEntry {
        let now = Date()
        return DepartureEntry(date: now, stopName: "Aeschenplatz", departures: [
            NextDeparture(line: "10", direction: "Dornach, Bahnhof", date: now.addingTimeInterval(180), motType: 4),
            NextDeparture(line: "8", direction: "Neuweilerstrasse", date: now.addingTimeInterval(420), motType: 4),
            NextDeparture(line: "11", direction: "Aesch BL", date: now.addingTimeInterval(660), motType: 4),
            NextDeparture(line: "3", direction: "Birsfelden", date: now.addingTimeInterval(900), motType: 4),
        ])
    }
}
