import Foundation

/// Gespeicherte/gefundene Haltestelle (Suchtreffer, Nearby, Stationsverlauf).
public struct StopResult: Codable, Hashable, Sendable, Identifiable {
    public var id: String
    public var name: String
    public var place: String
    public var lat: Double?
    public var lon: Double?

    public init(id: String, name: String, place: String = "", lat: Double? = nil, lon: Double? = nil) {
        self.id = id; self.name = name; self.place = place; self.lat = lat; self.lon = lon
    }
}

/// Schweiz-Bounding-Box wie in `searchStops()` der PWA.
public enum SwissBounds {
    public static func contains(lat: Double, lon: Double) -> Bool {
        lat >= 45.8 && lat <= 47.85 && lon >= 5.95 && lon <= 10.5
    }
}

public enum EFA {
    public static let baseURL = "https://www.efa-bw.de/bvb3"
    /// EFA-Zeiten sind Ortszeit (Europe/Zurich), unabhängig vom Gerät.
    public static let timeZone = TimeZone(identifier: "Europe/Zurich") ?? .current
}

public struct EFADateTime: Decodable, Hashable, Sendable {
    public var year: Int, month: Int, day: Int, hour: Int, minute: Int

    enum CodingKeys: String, CodingKey { case year, month, day, hour, minute }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        guard let y = c.lenientInt(.year), let mo = c.lenientInt(.month), let d = c.lenientInt(.day),
              let h = c.lenientInt(.hour), let mi = c.lenientInt(.minute) else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "dateTime"))
        }
        year = y; month = mo; day = d; hour = h; minute = mi
    }

    public init(year: Int, month: Int, day: Int, hour: Int, minute: Int) {
        self.year = year; self.month = month; self.day = day; self.hour = hour; self.minute = minute
    }

    public var date: Date? {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = EFA.timeZone
        return cal.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))
    }
}

public struct ServingLine: Decodable, Hashable, Sendable {
    public var number: String
    public var symbol: String
    public var motType: Int
    public var direction: String
    public var name: String
    public var delay: Int?
    public var realtime: Bool

    enum CodingKeys: String, CodingKey { case number, symbol, motType, direction, name, delay, realtime }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        number = c.lenientString(.number) ?? ""
        symbol = c.lenientString(.symbol) ?? ""
        motType = c.lenientInt(.motType) ?? 5   // PWA: `?? '5'`
        direction = c.lenientString(.direction) ?? ""
        name = c.lenientString(.name) ?? ""
        delay = c.lenientInt(.delay)
        realtime = c.lenientString(.realtime) == "1"
    }

    public init(number: String, symbol: String = "", motType: Int = 5, direction: String = "",
                name: String = "", delay: Int? = nil, realtime: Bool = false) {
        self.number = number; self.symbol = symbol; self.motType = motType
        self.direction = direction; self.name = name; self.delay = delay; self.realtime = realtime
    }

    /// PWA: `number || symbol || ''`
    public var displayNumber: String { firstNonEmpty(number, symbol) }
}

public struct Departure: Decodable, Hashable, Sendable, Identifiable {
    public var stopID: String
    public var platformName: String
    public var countdown: Int?
    public var dateTime: EFADateTime?
    public var realDateTime: EFADateTime?
    public var servingLine: ServingLine?
    /// EFA `realtimeTripStatus` enthält `TRIP_CANCELLED`.
    public var cancelled: Bool

    enum CodingKeys: String, CodingKey { case stopID, platformName, platform, countdown, dateTime, realDateTime, servingLine, realtimeTripStatus }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        stopID = c.lenientString(.stopID) ?? ""
        platformName = firstNonEmpty(c.lenientString(.platformName), c.lenientString(.platform))
        countdown = c.lenientInt(.countdown)
        dateTime = try? c.decodeIfPresent(EFADateTime.self, forKey: .dateTime)
        realDateTime = try? c.decodeIfPresent(EFADateTime.self, forKey: .realDateTime)
        servingLine = try? c.decodeIfPresent(ServingLine.self, forKey: .servingLine)
        cancelled = (c.lenientString(.realtimeTripStatus) ?? "").contains("CANCELLED")
    }

    public init(stopID: String = "", platformName: String = "", countdown: Int? = nil,
                dateTime: EFADateTime? = nil, realDateTime: EFADateTime? = nil, servingLine: ServingLine? = nil,
                cancelled: Bool = false) {
        self.cancelled = cancelled
        self.stopID = stopID; self.platformName = platformName; self.countdown = countdown
        self.dateTime = dateTime; self.realDateTime = realDateTime; self.servingLine = servingLine
    }

    public var id: String {
        let t = dateTime.map { "\($0.day)-\($0.hour):\($0.minute)" } ?? "?"
        return "\(stopID)|\(servingLine?.displayNumber ?? "")|\(servingLine?.direction ?? "")|\(t)"
    }

    /// Echtzeit-Abfahrt (PWA: `realDateTime || dateTime`).
    public var departureDate: Date? { (realDateTime ?? dateTime)?.date }
}

public struct LineDirection: Hashable, Sendable, Identifiable {
    public var line: String
    public var direction: String
    public var motType: Int
    public var id: String { "\(line)||\(direction)" }
    public init(line: String, direction: String, motType: Int) {
        self.line = line; self.direction = direction; self.motType = motType
    }
}

// MARK: - Antwort-Hüllen (intern)

struct DepartureEnvelope: Decodable {
    var departures: [Departure]
    /// `dm.points.point.ref.coords` (für resolveStopCoords)
    var coords: String?

    enum CodingKeys: String, CodingKey { case departureList, dm }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        departures = c.lenientArray(Departure.self, .departureList)
        coords = (try? c.decodeIfPresent(DM.self, forKey: .dm))?.coords
    }

    struct DM: Decodable {
        var coords: String?
        enum CodingKeys: String, CodingKey { case points }
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            coords = (try? c.decodeIfPresent(Points.self, forKey: .points))?.coords
        }
        struct Points: Decodable {
            var coords: String?
            enum CodingKeys: String, CodingKey { case point }
            init(from decoder: Decoder) throws {
                let c = try decoder.container(keyedBy: CodingKeys.self)
                coords = c.lenientArray(Point.self, .point).first?.coords
            }
            struct Point: Decodable {
                var coords: String?
                enum CodingKeys: String, CodingKey { case ref }
                struct Ref: Decodable { var coords: String? }
                init(from decoder: Decoder) throws {
                    let c = try decoder.container(keyedBy: CodingKeys.self)
                    coords = (try? c.decodeIfPresent(Ref.self, forKey: .ref))?.coords
                }
            }
        }
    }
}

struct StopFinderEnvelope: Decodable {
    var points: [StopFinderPoint]
    enum CodingKeys: String, CodingKey { case stopFinder }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        points = (try? c.decodeIfPresent(Inner.self, forKey: .stopFinder))?.points ?? []
    }

    struct Inner: Decodable {
        var points: [StopFinderPoint]
        enum CodingKeys: String, CodingKey { case points }
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            // points: [..] | { point: {..} | [..] } | null  (normalizePoints der PWA)
            if let arr = try? c.decodeIfPresent([StopFinderPoint].self, forKey: .points) { points = arr; return }
            if let wrap = try? c.decodeIfPresent(Wrapper.self, forKey: .points) { points = wrap.point; return }
            points = []
        }
        struct Wrapper: Decodable {
            var point: [StopFinderPoint]
            enum CodingKeys: String, CodingKey { case point }
            init(from decoder: Decoder) throws {
                let c = try decoder.container(keyedBy: CodingKeys.self)
                point = c.lenientArray(StopFinderPoint.self, .point)
            }
        }
    }
}

struct StopFinderPoint: Decodable {
    var anyType: String
    var name: String
    var stateless: String
    var mainLoc: String
    var refID: String
    var refPlace: String
    var coords: String

    enum CodingKeys: String, CodingKey { case anyType, name, stateless, mainLoc, ref, coords }
    struct Ref: Decodable {
        var id: String, place: String, coords: String
        enum CodingKeys: String, CodingKey { case id, place, coords }
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            id = c.lenientString(.id) ?? ""; place = c.lenientString(.place) ?? ""; coords = c.lenientString(.coords) ?? ""
        }
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        anyType = c.lenientString(.anyType) ?? ""
        name = c.lenientString(.name) ?? ""
        stateless = c.lenientString(.stateless) ?? ""
        mainLoc = c.lenientString(.mainLoc) ?? ""
        let ref = try? c.decodeIfPresent(Ref.self, forKey: .ref)
        refID = ref?.id ?? ""; refPlace = ref?.place ?? ""
        // PWA: `p.ref?.coords || p.coords`
        coords = firstNonEmpty(ref?.coords, c.lenientString(.coords))
    }

    /// Port von `.map` + `.filter` aus `searchStops()`.
    var result: StopResult? {
        guard anyType == "stop",
              let ll = parseLonLat(coords),
              SwissBounds.contains(lat: ll.lat, lon: ll.lon) else { return nil }
        return StopResult(id: firstNonEmpty(refID, stateless), name: name,
                          place: firstNonEmpty(mainLoc, refPlace), lat: ll.lat, lon: ll.lon)
    }
}

struct CoordEnvelope: Decodable {
    var pins: [Pin]
    enum CodingKeys: String, CodingKey { case pins }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        pins = c.lenientArray(Pin.self, .pins)
    }

    struct Pin: Decodable {
        var type: String, desc: String, id: String, stateless: String, locality: String, coords: String
        var attrs: [String: String]
        enum CodingKeys: String, CodingKey { case type, desc, id, stateless, locality, coords, attrs }
        struct Attr: Decodable {
            var name: String, value: String
            enum CodingKeys: String, CodingKey { case name, value }
            init(from decoder: Decoder) throws {
                let c = try decoder.container(keyedBy: CodingKeys.self)
                name = c.lenientString(.name) ?? ""; value = c.lenientString(.value) ?? ""
            }
        }
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            type = c.lenientString(.type) ?? ""; desc = c.lenientString(.desc) ?? ""
            id = c.lenientString(.id) ?? ""; stateless = c.lenientString(.stateless) ?? ""
            locality = c.lenientString(.locality) ?? ""; coords = c.lenientString(.coords) ?? ""
            attrs = Dictionary(c.lenientArray(Attr.self, .attrs).map { ($0.name, $0.value) },
                               uniquingKeysWith: { a, _ in a })
        }
    }
}
