import Foundation
import Observation
#if canImport(WidgetKit)
import WidgetKit
#endif

public struct StopFilter: Codable, Hashable, Sendable, Identifiable {
    public var id: String
    /// "" = alle Linien
    public var line: String
    /// "" = alle Richtungen
    public var direction: String

    public init(id: String = UUID().uuidString, line: String, direction: String) {
        self.id = id; self.line = line; self.direction = direction
    }
}

/// Konfigurierte Haltestelle. `id` = interne UUID, `stopId` = EFA-ID (Gotcha 3 der PWA).
public struct Stop: Codable, Hashable, Sendable, Identifiable {
    public var id: String
    public var stopId: String
    public var stopName: String
    public var lat: Double?
    public var lon: Double?
    public var filters: [StopFilter]
    /// Angepinnt: steht auf der Abfahrtstafel immer zuoberst.
    public var pinned: Bool

    public init(id: String = UUID().uuidString, stopId: String, stopName: String,
                lat: Double? = nil, lon: Double? = nil, filters: [StopFilter] = [], pinned: Bool = false) {
        self.id = id; self.stopId = stopId; self.stopName = stopName
        self.lat = lat; self.lon = lon; self.filters = filters; self.pinned = pinned
    }

    enum CodingKeys: String, CodingKey { case id, stopId, stopName, lat, lon, filters, pinned }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(String.self, forKey: .id) ?? UUID().uuidString
        stopId = try c.decode(String.self, forKey: .stopId)
        stopName = try c.decode(String.self, forKey: .stopName)
        lat = try c.decodeIfPresent(Double.self, forKey: .lat)
        lon = try c.decodeIfPresent(Double.self, forKey: .lon)
        filters = try c.decodeIfPresent([StopFilter].self, forKey: .filters) ?? []
        pinned = try c.decodeIfPresent(Bool.self, forKey: .pinned) ?? false
    }
}

/// Gespeicherte Pendel-Route für den Reiseplaner (Ein-Tipp-Suche).
public struct SavedRoute: Codable, Hashable, Sendable, Identifiable {
    public var id: String
    public var from: StopResult
    public var to: StopResult

    public init(id: String = UUID().uuidString, from: StopResult, to: StopResult) {
        self.id = id; self.from = from; self.to = to
    }

    public var title: String { "\(from.name) → \(to.name)" }
}

/// Fahrgast-Profil für die Preisschätzung (TNW).
public struct FareProfile: Codable, Equatable, Sendable {
    public enum Age: String, Codable, CaseIterable, Sendable { case adult, youth, child }
    public var age: Age = .adult
    public var hasGA = false
    public var hasUAbo = false
    public var hasHalbtax = false
    /// Junior-/Kinder-Mitfahrkarte: Kinder 6–16 fahren gratis mit.
    public var hasJuniorCard = false
    /// Reist mit Kind (6–16) bzw. Hund; nur für Hinweise.
    public var withChild = false
    public var withDog = false
    /// Preisangabe und Billett-Button anzeigen.
    public var showPricing = true
    public init() {}

    // Tolerant: neue Felder dürfen in älteren Speicherständen fehlen, sonst ginge ganz SettingsData verloren.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        age = (try? c.decodeIfPresent(Age.self, forKey: .age)) ?? .adult
        hasGA = (try? c.decodeIfPresent(Bool.self, forKey: .hasGA)) ?? false
        hasUAbo = (try? c.decodeIfPresent(Bool.self, forKey: .hasUAbo)) ?? false
        hasHalbtax = (try? c.decodeIfPresent(Bool.self, forKey: .hasHalbtax)) ?? false
        hasJuniorCard = (try? c.decodeIfPresent(Bool.self, forKey: .hasJuniorCard)) ?? false
        withChild = (try? c.decodeIfPresent(Bool.self, forKey: .withChild)) ?? false
        withDog = (try? c.decodeIfPresent(Bool.self, forKey: .withDog)) ?? false
        showPricing = (try? c.decodeIfPresent(Bool.self, forKey: .showPricing)) ?? true
    }
}

public enum Appearance: String, Codable, CaseIterable, Sendable {
    case system, light, dark
}

/// Alles, was zwischen iPhone, Widgets und Watch geteilt wird.
public struct SettingsData: Codable, Equatable, Sendable {
    public static let refreshChoices = [15, 30, 60, 120]
    public static let maxDeparturesRange = 1...10
    /// Auswahl wie in der PWA (Chips).
    public static let maxDepartureChoices = [1, 3, 5, 7, 9]

    public var stops: [Stop] = []
    public var homeStop: Stop?
    public var stationHistory: [StopResult] = []
    public var savedRoutes: [SavedRoute] = []
    public var refreshInterval: Int = 30
    public var maxDepartures: Int = 5
    public var appearance: Appearance = .system
    /// Abfahrten als Uhrzeit statt «in N min».
    public var showClock: Bool = false
    /// Vollbild-Abfahrtsmonitor im Querformat.
    public var monitorEnabled: Bool = true
    /// Frei gewählte Haltestelle des Monitors; `nil` = effektiv nächstgelegene Haltestelle.
    public var monitorStop: Stop?
    /// Farben des Monitors als Hex (RGB).
    public var monitorBackground: String = "000000"
    public var monitorText: String = "FFFFFF"
    public var fareProfile = FareProfile()

    public init() {}

    enum CodingKeys: String, CodingKey { case stops, homeStop, stationHistory, savedRoutes, refreshInterval, maxDepartures, appearance, showClock, monitorEnabled, monitorStop, monitorBackground, monitorText, fareProfile }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        stops = try c.decodeIfPresent([Stop].self, forKey: .stops) ?? []
        homeStop = try c.decodeIfPresent(Stop.self, forKey: .homeStop)
        stationHistory = try c.decodeIfPresent([StopResult].self, forKey: .stationHistory) ?? []
        savedRoutes = try c.decodeIfPresent([SavedRoute].self, forKey: .savedRoutes) ?? []
        refreshInterval = try c.decodeIfPresent(Int.self, forKey: .refreshInterval) ?? 30
        let m = try c.decodeIfPresent(Int.self, forKey: .maxDepartures) ?? 5
        maxDepartures = Self.maxDeparturesRange.contains(m) ? m : 5
        appearance = try c.decodeIfPresent(Appearance.self, forKey: .appearance) ?? .system
        showClock = try c.decodeIfPresent(Bool.self, forKey: .showClock) ?? false
        monitorEnabled = try c.decodeIfPresent(Bool.self, forKey: .monitorEnabled) ?? true
        monitorStop = try c.decodeIfPresent(Stop.self, forKey: .monitorStop)
        monitorBackground = try c.decodeIfPresent(String.self, forKey: .monitorBackground) ?? "000000"
        monitorText = try c.decodeIfPresent(String.self, forKey: .monitorText) ?? "FFFFFF"
        fareProfile = (try? c.decodeIfPresent(FareProfile.self, forKey: .fareProfile)) ?? FareProfile()
    }
}

/// Lesen/Schreiben in der App-Group-Suite. `Sendable`, damit Widget-Provider es ohne MainActor nutzen können.
public struct SettingsPersistence: Sendable {
    public static let appGroup = "group.ch.b65.ov"
    static let key = "settings-v1"

    private let suiteName: String?

    /// `suiteName == nil` → `UserDefaults.standard`.
    public init(suiteName: String? = SettingsPersistence.appGroup) { self.suiteName = suiteName }

    private var defaults: UserDefaults {
        suiteName.flatMap { UserDefaults(suiteName: $0) } ?? .standard
    }

    public func load() -> SettingsData {
        guard let raw = defaults.data(forKey: Self.key),
              let data = try? JSONDecoder().decode(SettingsData.self, from: raw) else { return SettingsData() }
        return data
    }

    public func save(_ data: SettingsData) {
        if let raw = try? JSONEncoder().encode(data) { defaults.set(raw, forKey: Self.key) }
    }
}

/// Port von `stores/settings.js` (Pinia).
@MainActor @Observable
public final class SettingsStore {
    public private(set) var data: SettingsData {
        didSet {
            guard data != oldValue else { return }
            persistence.save(data)
            onChange?(data)
        }
    }

    @ObservationIgnored private let persistence: SettingsPersistence
    /// Hook z. B. für WatchConnectivity / Widget-Reload.
    @ObservationIgnored public var onChange: (@MainActor (SettingsData) -> Void)?

    public init(persistence: SettingsPersistence = SettingsPersistence()) {
        self.persistence = persistence
        self.data = persistence.load()
    }

    public var stops: [Stop] { data.stops }
    public var homeStop: Stop? { data.homeStop }
    public var stationHistory: [StopResult] { data.stationHistory }
    public var savedRoutes: [SavedRoute] { data.savedRoutes }
    public var refreshInterval: Int {
        get { data.refreshInterval }
        set { data.refreshInterval = newValue }
    }
    public var maxDepartures: Int {
        get { data.maxDepartures }
        set { data.maxDepartures = min(max(newValue, SettingsData.maxDeparturesRange.lowerBound), SettingsData.maxDeparturesRange.upperBound) }
    }
    public var showClock: Bool {
        get { data.showClock }
        set { data.showClock = newValue }
    }
    public var fareProfile: FareProfile {
        get { data.fareProfile }
        set { data.fareProfile = newValue }
    }
    public var monitorEnabled: Bool {
        get { data.monitorEnabled }
        set { data.monitorEnabled = newValue }
    }
    public var monitorStop: Stop? {
        get { data.monitorStop }
        set { data.monitorStop = newValue }
    }
    public var monitorBackground: String {
        get { data.monitorBackground }
        set { data.monitorBackground = newValue }
    }
    public var monitorText: String {
        get { data.monitorText }
        set { data.monitorText = newValue }
    }
    public var appearance: Appearance {
        get { data.appearance }
        set { data.appearance = newValue }
    }

    /// Übernimmt einen kompletten Stand (z. B. von der Watch-Verbindung), ohne `onChange` zu feuern.
    public func apply(_ new: SettingsData) {
        let hook = onChange
        onChange = nil
        data = new
        onChange = hook
    }

    public func addStop(stopId: String, stopName: String, lat: Double? = nil, lon: Double? = nil) {
        guard !data.stops.contains(where: { $0.stopId == stopId }) else { return }
        data.stops.append(Stop(stopId: stopId, stopName: stopName, lat: lat, lon: lon))
    }

    public func removeStop(id: String) { data.stops.removeAll { $0.id == id } }

    public func addFilter(stopID id: String, line: String, direction: String) {
        guard let i = data.stops.firstIndex(where: { $0.id == id }) else { return }
        data.stops[i].filters.append(StopFilter(line: line.trimmingCharacters(in: .whitespaces),
                                                direction: direction.trimmingCharacters(in: .whitespaces)))
    }

    public func removeFilter(stopID id: String, filterID: String) {
        guard let i = data.stops.firstIndex(where: { $0.id == id }) else { return }
        data.stops[i].filters.removeAll { $0.id == filterID }
    }

    /// Filter an-/abwählen (SettingsView `toggleLine`).
    public func toggleFilter(stopID id: String, line: String, direction: String) {
        guard let stop = data.stops.first(where: { $0.id == id }) else { return }
        if let f = stop.filters.first(where: { $0.line == line && $0.direction == direction }) {
            removeFilter(stopID: id, filterID: f.id)
        } else {
            addFilter(stopID: id, line: line, direction: direction)
        }
    }

    public func setHomeStop(_ stop: Stop?) {
        data.homeStop = stop
        #if canImport(WidgetKit)
        WidgetCenter.shared.reloadAllTimelines()
        #endif
    }

    /// Neu vorne, Duplikate (nach id) entfernt, max. 3.
    public func addToStationHistory(_ stop: StopResult) {
        data.stationHistory = Array(([stop] + data.stationHistory.filter { $0.id != stop.id }).prefix(3))
    }

    /// Route speichern (Duplikate nach Start/Ziel entfallen), max. 8.
    public func saveRoute(from: StopResult, to: StopResult) {
        guard !data.savedRoutes.contains(where: { $0.from.id == from.id && $0.to.id == to.id }) else { return }
        data.savedRoutes = Array((data.savedRoutes + [SavedRoute(from: from, to: to)]).suffix(8))
    }

    public func removeRoute(id: String) { data.savedRoutes.removeAll { $0.id == id } }

    public func togglePinned(id: String) {
        guard let i = data.stops.firstIndex(where: { $0.id == id }) else { return }
        data.stops[i].pinned.toggle()
    }

    public func setStopCoords(stopId: String, lat: Double, lon: Double) {
        guard let i = data.stops.firstIndex(where: { $0.stopId == stopId }) else { return }
        data.stops[i].lat = lat; data.stops[i].lon = lon
    }

    public func clearAll() { data.stops = [] }

    /// PWA-Import: bestehende Haltestellen ersetzen (Duplikate nach `stopId` entfallen, wie `addStop`).
    public func replaceStops(_ stops: [Stop]) {
        var seen = Set<String>()
        data.stops = stops.filter { seen.insert($0.stopId).inserted }
    }
}
