import AppIntents
import EVAKit
import SwiftUI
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
}

/// Farbwahl für Hintergrund und Schrift im Widget («Standard» = System/Linienfarbe).
enum WidgetColor: String, AppEnum {
    case standard, white, black, blue, green, red, orange, purple, gray

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Farbe"
    static let caseDisplayRepresentations: [WidgetColor: DisplayRepresentation] = [
        .standard: "Standard", .white: "Weiss", .black: "Schwarz", .blue: "Blau", .green: "Grün",
        .red: "Rot", .orange: "Orange", .purple: "Violett", .gray: "Grau",
    ]

    /// `nil` = Standard.
    var color: Color? {
        switch self {
        case .standard: nil
        case .white: .white
        case .black: .black
        case .blue: Color(red: 0.04, green: 0.52, blue: 1)
        case .green: Color(red: 0.19, green: 0.62, blue: 0.3)
        case .red: Color(red: 0.85, green: 0.2, blue: 0.2)
        case .orange: Color(red: 0.95, green: 0.55, blue: 0.1)
        case .purple: Color(red: 0.55, green: 0.35, blue: 0.85)
        case .gray: Color(white: 0.45)
        }
    }
}

struct DepartureIntent: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Abfahrten"
    static let description = IntentDescription("Nächste Abfahrten einer Haltestelle (ohne Auswahl: der nächstgelegenen), optional nur für eine Linie und Richtung.")

    @Parameter(title: "Haltestelle") var stop: StopEntity?
    @Parameter(title: "Linie (optional)") var line: String?
    @Parameter(title: "Richtung (optional)") var direction: String?
    @Parameter(title: "Hintergrundfarbe", default: .standard) var backgroundColor: WidgetColor
    @Parameter(title: "Schriftfarbe", default: .standard) var textColor: WidgetColor
}
