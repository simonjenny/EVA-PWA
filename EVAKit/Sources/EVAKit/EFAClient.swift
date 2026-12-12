import Foundation

public enum EFAError: Error, Equatable, LocalizedError, Sendable {
    case offline
    case timeout
    case http(Int)
    case decoding
    case network

    public var errorDescription: String? {
        switch self {
        case .offline: String(localized: "Keine Internetverbindung")
        case .timeout: String(localized: "Zeitüberschreitung – EFA antwortet nicht")
        case .http(let code): String(localized: "Serverfehler (HTTP \(code))")
        case .decoding: String(localized: "Unerwartete Antwort vom Server")
        case .network: String(localized: "Verbindungsfehler – bitte prüfe deine Verbindung")
        }
    }
}

/// Port von `src/services/efa.js`. Zustandslos; alle Requests sind GET mit outputFormat=JSON.
public struct EFAClient: Sendable {
    public typealias Transport = @Sendable (URL) async throws -> Data

    let transport: Transport

    public init(transport: @escaping Transport) { self.transport = transport }

    public init(session: URLSession = .shared, timeout: TimeInterval = 15) {
        self.transport = { url in
            let (data, response) = try await session.data(for: URLRequest(url: url, timeoutInterval: timeout))
            if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
                throw EFAError.http(http.statusCode)
            }
            return data
        }
    }

    public static let live = EFAClient()

    // MARK: URL-Bau

    /// Kodiert wie `URLSearchParams` (nur Unreserved bleibt unmaskiert).
    static func url(_ endpoint: String, _ params: [(String, String)]) -> URL {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        let query = params.map { k, v in
            "\(k)=\(v.addingPercentEncoding(withAllowedCharacters: allowed) ?? v)"
        }.joined(separator: "&")
        return URL(string: "\(EFA.baseURL)/\(endpoint)?\(query)")!
    }

    private static let coordFormat = ("coordOutputFormat", "WGS84[DD.DDDDD]")

    func fetchData(_ url: URL) async throws -> Data {
        do {
            return try await transport(url)
        } catch let e as EFAError {
            throw e
        } catch let e as URLError {
            switch e.code {
            case .notConnectedToInternet, .networkConnectionLost, .dataNotAllowed, .internationalRoamingOff:
                throw EFAError.offline
            case .timedOut: throw EFAError.timeout
            default: throw EFAError.network
            }
        } catch {
            throw EFAError.network
        }
    }

    func fetch<T: Decodable>(_ type: T.Type, _ url: URL) async throws -> T {
        let data = try await fetchData(url)
        do { return try JSONDecoder().decode(T.self, from: data) } catch { throw EFAError.decoding }
    }

    // MARK: Endpunkte

    /// XSLT_STOPFINDER_REQUEST – mind. 2 Zeichen, nur Schweiz.
    public func searchStops(_ query: String) async throws -> [StopResult] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard q.count >= 2 else { return [] }
        let url = Self.url("XSLT_STOPFINDER_REQUEST", [
            ("outputFormat", "JSON"), ("type_sf", "any"), ("name_sf", q), Self.coordFormat,
            ("anyObjFilter_sf", "2"), ("locationServerActive", "1"),
        ])
        return try await fetch(StopFinderEnvelope.self, url).points.compactMap(\.result)
    }

    /// XML_DM_REQUEST, Echtzeit, 40 Einträge.
    public func getDepartures(stopId: String) async throws -> [Departure] {
        let url = Self.url("XML_DM_REQUEST", [
            ("outputFormat", "JSON"), ("type_dm", "stop"), ("name_dm", stopId), ("mode", "direct"),
            ("useRealtime", "1"), ("lsShowTrainsExplicit", "1"), ("useAllStops", "0"), ("limit", "40"),
            Self.coordFormat,
        ])
        return try await fetch(DepartureEnvelope.self, url).departures
    }

    /// Alle Linien/Richtungen einer Haltestelle (sortiert, dedupliziert).
    public func getAvailableLines(stopId: String) async throws -> [LineDirection] {
        let url = Self.url("XML_DM_REQUEST", [
            ("outputFormat", "JSON"), ("type_dm", "stop"), ("name_dm", stopId), ("mode", "direct"),
            ("useRealtime", "0"), ("lsShowTrainsExplicit", "1"), ("useAllStops", "0"), ("limit", "80"),
            Self.coordFormat,
        ])
        let deps = try await fetch(DepartureEnvelope.self, url).departures
        return Self.availableLines(from: deps)
    }

    static func availableLines(from deps: [Departure]) -> [LineDirection] {
        var seen = Set<String>()
        var lines: [LineDirection] = []
        for dep in deps {
            guard let sl = dep.servingLine else { continue }
            let item = LineDirection(line: sl.displayNumber, direction: sl.direction, motType: sl.motType)
            if seen.insert(item.id).inserted { lines.append(item) }
        }
        let de = Locale(identifier: "de")
        return lines.sorted {
            if $0.line.lowercased() != $1.line.lowercased() {
                return $0.line.compare($1.line, options: [.numeric, .caseInsensitive], locale: de) == .orderedAscending
            }
            return $0.direction.compare($1.direction, locale: de) == .orderedAscending
        }
    }

    /// Koordinaten einer bekannten stopId (nil bei Fehler, wie in der PWA).
    public func resolveStopCoords(stopId: String) async -> (lat: Double, lon: Double)? {
        let url = Self.url("XML_DM_REQUEST", [
            ("outputFormat", "JSON"), ("type_dm", "stop"), ("name_dm", stopId), ("mode", "direct"),
            ("limit", "1"), Self.coordFormat,
        ])
        guard let env = try? await fetch(DepartureEnvelope.self, url), let ll = parseLonLat(env.coords) else { return nil }
        return (ll.lat, ll.lon)
    }

    /// XML_COORD_REQUEST – nächste Haltestelle im Umkreis von 1 km.
    public func findNearestStop(lat: Double, lon: Double) async throws -> StopResult? {
        try await findNearestStops(lat: lat, lon: lon).first
    }

    /// Bis zu 5 Haltestellen im Umkreis von 1 km, nächste zuerst.
    public func findNearestStops(lat: Double, lon: Double) async throws -> [StopResult] {
        try await findStops(lat: lat, lon: lon, radius: 1000, max: 5)
    }

    /// Haltestellen im Umkreis (Meter), nächste zuerst – für die Karte mit grösserem Ausschnitt.
    public func findStops(lat: Double, lon: Double, radius: Int, max: Int) async throws -> [StopResult] {
        let url = Self.url("XML_COORD_REQUEST", [
            ("outputFormat", "JSON"),
            ("coord", String(format: "%.6f:%.6f:WGS84", locale: Locale(identifier: "en_US_POSIX"), lon, lat)),
            Self.coordFormat, ("type_1", "STOP"), ("radius_1", String(radius)), ("max_1", String(max)), ("inclFilter", "1"),
        ])
        return try await fetch(CoordEnvelope.self, url).pins.filter { $0.type == "STOP" }.map { pin in
            let fullName = firstNonEmpty(pin.attrs["STOP_NAME_WITH_PLACE"],
                                         (pin.locality.isEmpty ? "" : pin.locality + ", ") + pin.desc)
            let ll = parseLonLat(pin.coords)
            return StopResult(id: firstNonEmpty(pin.stateless, pin.id), name: fullName,
                              place: pin.locality, lat: ll?.lat, lon: ll?.lon)
        }
    }
}
