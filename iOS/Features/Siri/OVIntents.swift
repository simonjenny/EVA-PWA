import AppIntents
import CoreLocation
import EVAKit
import EVAUI
import SwiftUI

// Siri / Kurzbefehle: ersetzt den früheren ÖV-Assistenten. Alle Intents laufen ohne App-Start.

/// Haltestelle für Siri: Vorschläge aus den eigenen Haltestellen, sonst freie Suche über EFA.
struct StopOption: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Haltestelle"
    static let defaultQuery = StopOptionQuery()

    var id: String   // EFA-stopId
    var name: String
    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(name)") }
}

struct StopOptionQuery: EntityStringQuery {
    private func own() -> [StopOption] {
        let d = SettingsPersistence().load()
        return (d.stops + (d.homeStop.map { [$0] } ?? [])).map { StopOption(id: $0.stopId, name: $0.stopName) }
    }
    func entities(for identifiers: [String]) async throws -> [StopOption] {
        let known = own()
        var out = known.filter { identifiers.contains($0.id) }
        for id in identifiers where !out.contains(where: { $0.id == id }) { out.append(StopOption(id: id, name: id)) }
        return out
    }
    func entities(matching string: String) async throws -> [StopOption] {
        try await EFAClient.live.searchStops(string).prefix(8).map { StopOption(id: $0.id, name: $0.name) }
    }
    func suggestedEntities() async throws -> [StopOption] { own() }
}

enum SiriError: Error, CustomLocalizedStringResourceConvertible {
    case noLocation, nothingFound
    var localizedStringResource: LocalizedStringResource {
        switch self {
        case .noLocation: "Dein Standort ist nicht verfügbar. Erlaube Eki den Standortzugriff."
        case .nothingFound: "Dazu habe ich nichts gefunden."
        }
    }
}

private func currentLocation() async throws -> CLLocation {
    for try await u in CLLocationUpdate.liveUpdates() { if let l = u.location { return l } }
    throw SiriError.noLocation
}

private func nearestStop() async throws -> StopOption {
    let l = try await currentLocation()
    guard let n = try await EFAClient.live.findNearestStops(lat: l.coordinate.latitude, lon: l.coordinate.longitude).first
    else { throw SiriError.nothingFound }
    return StopOption(id: n.id, name: n.name)
}

private func lookup(_ stop: StopOption) -> Stop {
    let d = SettingsPersistence().load()
    return d.stops.first { $0.stopId == stop.id } ?? Stop(stopId: stop.id, stopName: stop.name)
}

private struct DeparturesSnippet: View {
    let name: String
    let deps: [NextDeparture]
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(name).font(.headline)
            ForEach(deps) { d in
                let m = d.minutes(at: Date())
                HStack(spacing: 10) {
                    LineBadge(line: d.line, style: d.style, minWidth: 44)
                    Text(d.direction).lineLimit(1)
                    Spacer()
                    Text(Countdown.label(m, departure: d.date)).bold().foregroundStyle(Countdown.urgency(m).color)
                }
            }
        }.padding()
    }
}

private func departuresResult(_ stop: Stop) async throws -> some IntentResult & ProvidesDialog & ShowsSnippetView {
    let deps = Array(try await NextDepartures.fetch(stop: stop).prefix(3))
    guard !deps.isEmpty else { throw SiriError.nothingFound }
    let now = Date()
    let spoken = deps.map { "Linie \($0.line) nach \($0.direction), \(spokenCountdown($0.minutes(at: now)))" }.joined(separator: ". ")
    return .result(dialog: "\(stop.stopName): \(spoken).", view: DeparturesSnippet(name: stop.stopName, deps: deps))
}

struct NextDeparturesIntent: AppIntent {
    static let title: LocalizedStringResource = "Nächste Abfahrten"
    static let description = IntentDescription("Die nächsten Abfahrten an einer Haltestelle.")
    @Parameter(title: "Haltestelle", requestValueDialog: "Welche Haltestelle?") var stop: StopOption

    static var parameterSummary: some ParameterSummary { Summary("Abfahrten an \(\.$stop)") }

    func perform() async throws -> some IntentResult & ProvidesDialog & ShowsSnippetView {
        try await departuresResult(lookup(stop))
    }
}

struct NearbyDeparturesIntent: AppIntent {
    static let title: LocalizedStringResource = "Abfahrten in meiner Nähe"
    static let description = IntentDescription("Die nächsten Abfahrten an der nächstgelegenen Haltestelle.")

    func perform() async throws -> some IntentResult & ProvidesDialog & ShowsSnippetView {
        let own = SettingsPersistence().load().stops
        if let l = try? await currentLocation(), let s = Geo.sorted(own, lat: l.coordinate.latitude, lon: l.coordinate.longitude).first {
            return try await departuresResult(s)
        }
        return try await departuresResult(lookup(try await nearestStop()))
    }
}

private func tripResult(from: StopOption, to destination: StopOption) async throws -> some IntentResult & ProvidesDialog {
        guard let trip = try await EFAClient.live.planTrip(originId: from.id, destinationId: destination.id, at: Date()).first,
              let dep = trip.departure?.dateTime?.actual, let arr = trip.arrival?.dateTime?.actual else { throw SiriError.nothingFound }
        let t = { (d: Date) in d.formatted(date: .omitted, time: .shortened) }
        let changes = trip.changes == 0 ? "direkt" : "mit \(trip.changes) Umstieg\(trip.changes == 1 ? "" : "en")"
        return .result(dialog: "Von \(from.name) nach \(destination.name): ab \(t(dep)), an \(t(arr)), \(changes).")
}

struct TripIntent: AppIntent {
    static let title: LocalizedStringResource = "Verbindung suchen"
    static let description = IntentDescription("Die nächste Verbindung von A nach B. Ohne Start: Heimhaltestelle oder aktueller Standort.")
    @Parameter(title: "Nach", requestValueDialog: "Zu welcher Haltestelle?") var destination: StopOption
    @Parameter(title: "Von", requestValueDialog: "Von welcher Haltestelle?") var origin: StopOption?

    static var parameterSummary: some ParameterSummary { Summary("Verbindung nach \(\.$destination) von \(\.$origin)") }

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let from: StopOption
        if let origin { from = origin }
        else if let h = SettingsPersistence().load().homeStop { from = StopOption(id: h.stopId, name: h.stopName) }
        else { from = try await nearestStop() }
        return try await tripResult(from: from, to: destination)
    }
}

/// Siri fragt Start und Ziel nacheinander ab (freie Suche, auch für nicht gespeicherte Haltestellen).
struct RouteIntent: AppIntent {
    static let title: LocalizedStringResource = "Verbindung planen"
    static let description = IntentDescription("Verbindung von A nach B; Start und Ziel werden nacheinander abgefragt.")
    @Parameter(title: "Von", requestValueDialog: "Von welcher Haltestelle?") var origin: StopOption
    @Parameter(title: "Nach", requestValueDialog: "Zu welcher Haltestelle?") var destination: StopOption

    func perform() async throws -> some IntentResult & ProvidesDialog {
        try await tripResult(from: origin, to: destination)
    }
}

struct DisruptionsIntent: AppIntent {
    static let title: LocalizedStringResource = "Störungen"
    static let description = IntentDescription("Aktuelle Störungen im BVB-Netz, optional nur für eine Linie.")
    @Parameter(title: "Linie (optional)") var line: String?

    func perform() async throws -> some IntentResult & ProvidesDialog {
        var items = try await EFAClient.live.getDisruptions()
        let l = (line ?? "").trimmingCharacters(in: .whitespaces)
        if !l.isEmpty { items = items.filter { $0.affectedLines.contains { $0.caseInsensitiveCompare(l) == .orderedSame } } }
        guard !items.isEmpty else { return .result(dialog: l.isEmpty ? "Aktuell keine Störungen." : "Keine Störungen auf Linie \(l).") }
        let top = items.prefix(3).map(\.title).joined(separator: ". ")
        return .result(dialog: "\(items.count) Störung\(items.count == 1 ? "" : "en"). \(top).")
    }
}

struct OVShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: NearbyDeparturesIntent(),
                    phrases: ["\(.applicationName) Abfahrten in meiner Nähe", "\(.applicationName) nächste Abfahrt", "Nächste Abfahrt in \(.applicationName)", "Abfahrten in meiner Nähe mit \(.applicationName)"],
                    shortTitle: "In meiner Nähe", systemImageName: "location.fill")
        AppShortcut(intent: NextDeparturesIntent(),
                    phrases: ["\(.applicationName) Abfahrten", "\(.applicationName) Abfahrten ab \(\.$stop)", "\(.applicationName) Abfahrten an \(\.$stop)", "\(.applicationName) Abfahrten von \(\.$stop)", "\(.applicationName) Abfahrten bei \(\.$stop)", "\(.applicationName) \(\.$stop) Abfahrten", "Abfahrten ab \(\.$stop) in \(.applicationName)", "Abfahrten an \(\.$stop) in \(.applicationName)"],
                    shortTitle: "Abfahrten", systemImageName: "tram.fill")
        AppShortcut(intent: TripIntent(),
                    phrases: ["\(.applicationName) Verbindung nach \(\.$destination)", "\(.applicationName) Fahrt nach \(\.$destination)", "\(.applicationName) nach \(\.$destination)", "Verbindung nach \(\.$destination) in \(.applicationName)"],
                    shortTitle: "Verbindung", systemImageName: "arrow.triangle.turn.up.right.diamond.fill")
        AppShortcut(intent: RouteIntent(),
                    phrases: ["\(.applicationName) Verbindung", "\(.applicationName) Verbindung suchen"],
                    shortTitle: "Verbindung planen", systemImageName: "point.topleft.down.to.point.bottomright.curvepath.fill")
        AppShortcut(intent: DisruptionsIntent(),
                    phrases: ["\(.applicationName) Störungen", "Störungen in \(.applicationName)", "Störungen mit \(.applicationName)"],
                    shortTitle: "Störungen", systemImageName: "exclamationmark.triangle.fill")
    }
}
