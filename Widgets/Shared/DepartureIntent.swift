import AppIntents
import EVAKit
import WidgetKit

/// Haltestellen-Auswahl für die Widget-Konfiguration (liest die App-Group-Einstellungen).
struct StopEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Haltestelle"
    static let defaultQuery = StopEntityQuery()

    var id: String          // interne Stop.id
    var name: String

    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(name)") }

    init(_ stop: Stop) { id = stop.id; name = stop.stopName }
}

struct StopEntityQuery: EntityQuery {
    private func stops() -> [Stop] {
        let data = SettingsPersistence().load()
        return data.stops + (data.homeStop.map { h in data.stops.contains { $0.stopId == h.stopId } ? [] : [h] } ?? [])
    }
    func entities(for identifiers: [String]) async throws -> [StopEntity] {
        stops().filter { identifiers.contains($0.id) }.map(StopEntity.init)
    }
    func suggestedEntities() async throws -> [StopEntity] { stops().map(StopEntity.init) }
    func defaultResult() async -> StopEntity? { stops().first.map(StopEntity.init) }
}

struct DepartureIntent: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Abfahrten"
    static let description = IntentDescription("Nächste Abfahrten einer Haltestelle, optional nur für eine Linie und Richtung.")

    @Parameter(title: "Haltestelle") var stop: StopEntity?
    @Parameter(title: "Linie (optional)") var line: String?
    @Parameter(title: "Richtung (optional)") var direction: String?
}
