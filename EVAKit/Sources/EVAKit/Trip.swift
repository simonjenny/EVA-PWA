import Foundation

/// Zeitpunkt in der Trip-API: `{ date: "29.04.2026", time: "11:32", rtDate?, rtTime? }`.
public struct TripTime: Decodable, Hashable, Sendable {
    public var date: String      // DD.MM.YYYY
    public var time: String      // HH:MM
    public var rtDate: String?
    public var rtTime: String?

    enum CodingKeys: String, CodingKey { case date, time, rtDate, rtTime }

    public init(date: String, time: String, rtDate: String? = nil, rtTime: String? = nil) {
        self.date = date; self.time = time; self.rtDate = rtDate; self.rtTime = rtTime
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        date = c.lenientString(.date) ?? ""
        time = String((c.lenientString(.time) ?? "").prefix(5))
        rtDate = c.lenientString(.rtDate)
        rtTime = c.lenientString(.rtTime).map { String($0.prefix(5)) }
    }

    static func parse(_ d: String, _ t: String) -> Date? {
        let dp = d.split(separator: "."), tp = t.split(separator: ":")
        guard dp.count == 3, tp.count >= 2, let day = Int(dp[0]), let mo = Int(dp[1]), let y = Int(dp[2]),
              let h = Int(tp[0]), let mi = Int(tp[1]) else { return nil }
        return EFADateTime(year: y, month: mo, day: day, hour: h, minute: mi).date
    }

    public var planned: Date? { Self.parse(date, time) }
    /// Echtzeit, falls abweichend vorhanden.
    public var actual: Date? { Self.parse(rtDate ?? date, rtTime ?? time) ?? planned }
    public var delayMinutes: Int {
        guard let p = planned, let a = actual else { return 0 }
        return Int((a.timeIntervalSince(p) / 60).rounded())
    }
    /// Angezeigte Zeit "HH:MM" (wie die PWA: geplante Zeit; Verspätung separat).
    public var label: String { time.isEmpty ? "–" : time }
}

public struct TripPoint: Decodable, Hashable, Sendable {
    public var name: String
    public var usage: String
    public var platform: String
    public var dateTime: TripTime?
    public var stopId: String?

    enum CodingKeys: String, CodingKey { case name, nameWithPlace, usage, platformName, platform, dateTime, ref }
    struct Ref: Decodable { var id: String?
        enum K: String, CodingKey { case id }
        init(from d: Decoder) throws { id = try d.container(keyedBy: K.self).lenientString(.id) } }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        name = firstNonEmpty(c.lenientString(.name), c.lenientString(.nameWithPlace))
        usage = c.lenientString(.usage) ?? ""
        platform = firstNonEmpty(c.lenientString(.platformName), c.lenientString(.platform))
        dateTime = try? c.decodeIfPresent(TripTime.self, forKey: .dateTime)
        stopId = (try? c.decodeIfPresent(Ref.self, forKey: .ref))?.id
    }

    public init(name: String, usage: String = "", platform: String = "", dateTime: TripTime? = nil, stopId: String? = nil) {
        self.name = name; self.usage = usage; self.platform = platform; self.dateTime = dateTime; self.stopId = stopId
    }
}

public struct TripDisruption: Hashable, Sendable {
    public var title: String
    public var text: String
}

public struct TripCoord: Hashable, Sendable { public var lat: Double; public var lon: Double }

public struct TripLeg: Decodable, Hashable, Sendable {
    public enum Kind: Sendable { case walk, train, suburban, bus, tram, transit }

    public var typeCode: Int?
    public var number: String
    public var name: String
    public var destination: String
    public var trainType: String
    public var timeMinute: Int?
    public var points: [TripPoint]
    public var intermediateStops: [TripPoint]
    public var disruptions: [TripDisruption]
    /// Tatsächlicher Streckenverlauf (leer, wenn die API keinen liefert).
    public var path: [TripCoord] = []

    enum CodingKeys: String, CodingKey { case mode, points, timeMinute, stopSeq, infos, hints, path }
    struct Mode: Decodable {
        var type: Int?, number: String?, name: String?, destination: String?, trainType: String?
        enum K: String, CodingKey { case type, number, name, destination, trainType }
        init(from d: Decoder) throws {
            let c = try d.container(keyedBy: K.self)
            type = c.lenientInt(.type); number = c.lenientString(.number); name = c.lenientString(.name)
            destination = c.lenientString(.destination); trainType = c.lenientString(.trainType)
        }
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let m = try? c.decodeIfPresent(Mode.self, forKey: .mode)
        typeCode = m?.type
        number = m?.number ?? ""; name = m?.name ?? ""; destination = m?.destination ?? ""; trainType = m?.trainType ?? ""
        timeMinute = c.lenientInt(.timeMinute)
        // "lon,lat lon,lat …" (coordListOutputFormat=STRING)
        path = (c.lenientString(.path) ?? "").split(separator: " ").compactMap { pair in
            let p = pair.split(separator: ",")
            guard p.count == 2, let lo = Double(p[0]), let la = Double(p[1]) else { return nil }
            return TripCoord(lat: la, lon: lo)
        }
        points = c.lenientArray(TripPoint.self, .points)
        let seq = c.lenientArray(TripPoint.self, .stopSeq)
        intermediateStops = seq.count > 2 ? Array(seq.dropFirst().dropLast()) : []
        var list: [TripDisruption] = []
        // `infos`: Array ODER { info: [...] } (PWA getLegDisruptions)
        let infoItems: [Info] = {
            if let arr = try? c.decodeIfPresent([Info].self, forKey: .infos) { return arr }
            if let w = try? c.decodeIfPresent(InfoWrapper.self, forKey: .infos) { return w.info }
            return []
        }()
        for i in infoItems {
            list.append(.init(title: firstNonEmpty(i.infoText?.subtitle, i.infoText?.subject, i.infoLinkText, i.subtitle, i.subject, String(localized: "Störung")),
                              text: Self.stripHtml(firstNonEmpty(i.infoText?.content, i.infoText?.additionalText, i.content, i.additionalText))))
        }
        // `hints`: Array ODER { hint: [...] }; type != Timetable = Störung
        let hintItems: [Hint] = {
            if let arr = try? c.decodeIfPresent([Hint].self, forKey: .hints) { return arr }
            if let w = try? c.decodeIfPresent(HintWrapper.self, forKey: .hints) { return w.hint }
            return []
        }()
        for h in hintItems where !(h.type ?? "").isEmpty && h.type != "Timetable" && !(h.infoText ?? "").isEmpty {
            list.append(.init(title: h.infoText ?? "", text: ""))
        }
        var seen = Set<String>()
        disruptions = list.filter { seen.insert($0.title + "|" + $0.text).inserted }
    }

    // Hilfstypen für tolerante `infos`/`hints`
    struct InfoText: Decodable { var subtitle, subject, content, additionalText: String?
        enum K: String, CodingKey { case subtitle, subject, content, additionalText }
        init(from d: Decoder) throws { let c = try d.container(keyedBy: K.self)
            subtitle = c.lenientString(.subtitle); subject = c.lenientString(.subject)
            content = c.lenientString(.content); additionalText = c.lenientString(.additionalText) } }
    struct Info: Decodable { var infoText: InfoText?; var infoLinkText, subtitle, subject, content, additionalText: String?
        enum K: String, CodingKey { case infoText, infoLinkText, subtitle, subject, content, additionalText }
        init(from d: Decoder) throws { let c = try d.container(keyedBy: K.self)
            infoText = try? c.decodeIfPresent(InfoText.self, forKey: .infoText)
            infoLinkText = c.lenientString(.infoLinkText); subtitle = c.lenientString(.subtitle)
            subject = c.lenientString(.subject); content = c.lenientString(.content)
            additionalText = c.lenientString(.additionalText) } }
    struct InfoWrapper: Decodable { var info: [Info]
        enum K: String, CodingKey { case info }
        init(from d: Decoder) throws { info = try d.container(keyedBy: K.self).lenientArray(Info.self, .info) } }
    struct Hint: Decodable { var type, infoText: String?
        enum K: String, CodingKey { case type, infoText }
        init(from d: Decoder) throws { let c = try d.container(keyedBy: K.self)
            type = c.lenientString(.type); infoText = c.lenientString(.infoText) } }
    struct HintWrapper: Decodable { var hint: [Hint]
        enum K: String, CodingKey { case hint }
        init(from d: Decoder) throws { hint = try d.container(keyedBy: K.self).lenientArray(Hint.self, .hint) } }

    static func stripHtml(_ s: String) -> String {
        var t = s.replacingOccurrences(of: "<[^>]*>", with: " ", options: .regularExpression)
        for (k, v) in ["&auml;": "ä", "&ouml;": "ö", "&uuml;": "ü", "&Auml;": "Ä", "&Ouml;": "Ö", "&Uuml;": "Ü",
                       "&szlig;": "ß", "&nbsp;": " "] { t = t.replacingOccurrences(of: k, with: v) }
        return t.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces)
    }

    // MARK: Anzeige (PWA getLegMode / getLegModeLabel / getLegStyle)

    public var kind: Kind {
        switch typeCode {
        case nil, 99, 100: .walk
        case 1, 6: .train
        case 2: .suburban
        case 3, 5, 7: .bus
        case 4: .tram
        default: .transit
        }
    }
    public var isWalk: Bool { kind == .walk }
    public var line: String { firstNonEmpty(number, name) }
    public var modeLabel: String {
        switch typeCode {
        case nil, 99, 100: String(localized: "Fussweg")
        case 1, 6: trainType.isEmpty ? String(localized: "Zug") : trainType
        case 2: String(localized: "S-Bahn")
        case 3, 5, 7: String(localized: "Bus")
        case 4: String(localized: "Tram")
        default: String(localized: "Linie")
        }
    }
    public var departure: TripPoint? { points.first }
    public var arrival: TripPoint? { points.last }

    public var style: LineStyle {
        if isWalk { return LineStyle(background: "#8E8E93", text: "#FFFFFF") }
        let map = [1: 13, 2: 0, 3: 5, 4: 4, 5: 5, 6: 2, 7: 6]
        return LineStyle.style(number: line, motType: map[typeCode ?? 5] ?? 5)
    }
}

public struct Trip: Decodable, Hashable, Sendable, Identifiable {
    public var duration: String
    public var legs: [TripLeg]

    enum CodingKeys: String, CodingKey { case legs, duration }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        duration = c.lenientString(.duration) ?? ""
        // `legs`: Array ODER { leg: [...] }
        if let arr = try? c.decodeIfPresent([TripLeg].self, forKey: .legs) { legs = arr }
        else if let w = try? c.decodeIfPresent(LegWrapper.self, forKey: .legs) { legs = w.leg }
        else { legs = [] }
    }
    struct LegWrapper: Decodable { var leg: [TripLeg]
        enum K: String, CodingKey { case leg }
        init(from d: Decoder) throws { leg = try d.container(keyedBy: K.self).lenientArray(TripLeg.self, .leg) } }

    public var departure: TripPoint? { legs.first?.departure }
    public var arrival: TripPoint? { legs.last?.arrival }
    public var id: String { "\(departure?.dateTime?.date ?? "")|\(departure?.dateTime?.time ?? "")|\(arrival?.dateTime?.time ?? "")|\(legs.map(\.line).joined(separator: ","))" }
    public var transitLegs: [TripLeg] { legs.filter { !$0.isWalk } }
    public var changes: Int { max(0, transitLegs.count - 1) }
    public var hasDisruptions: Bool { legs.contains { !$0.disruptions.isEmpty } }

    /// "HH:MM" → "55 Min." / "1 Std. 5 Min." (PWA formatDuration)
    public var durationLabel: String? {
        let p = duration.split(separator: ":").compactMap { Int($0) }
        guard p.count >= 2 else { return nil }
        let total = p[0] * 60 + p[1]
        if total < 60 { return String(localized: "\(total) Min.") }
        return p[1] > 0 ? String(localized: "\(p[0]) Std. \(p[1]) Min.") : String(localized: "\(p[0]) Std.")
    }

    /// PWA `propagateInfos`: Legs ohne Meldungen erben die der gleichen Linie aus anderen Verbindungen.
    public static func propagateInfos(_ trips: [Trip]) -> [Trip] {
        var byLine: [String: [TripDisruption]] = [:]
        for t in trips { for l in t.legs where !l.disruptions.isEmpty && !l.line.isEmpty && byLine[l.line] == nil { byLine[l.line] = l.disruptions } }
        return trips.map { t in
            var t = t
            for i in t.legs.indices where t.legs[i].disruptions.isEmpty {
                if let d = byLine[t.legs[i].line] { t.legs[i].disruptions = d }
            }
            return t
        }
    }

    /// Teilen-Text wie `buildShareText` der PWA.
    public func shareText(shareURL: URL? = nil) -> String {
        let from = departure?.name ?? "?", to = arrival?.name ?? "?"
        let dd = departure?.dateTime?.date.isEmpty == false ? " (\(departure!.dateTime!.date))" : ""
        let lines = transitLegs.map(\.line).filter { !$0.isEmpty }.joined(separator: " → ")
        var s = "🚌 \(from) → \(to)\(dd)\n🕐 \(departure?.dateTime?.label ?? "–") – \(arrival?.dateTime?.label ?? "–") (\(durationLabel ?? "–"))"
        if !lines.isEmpty { s += "\n🔁 \(lines)" }
        if let u = shareURL { s += "\n\(u.absoluteString)" }
        return s
    }
}

struct TripEnvelope: Decodable {
    var trips: [Trip]
    enum CodingKeys: String, CodingKey { case trips }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        trips = c.lenientArray(Trip.self, .trips)
    }
}

extension EFAClient {
    /// XSLT_TRIP_REQUEST2. `arrival == true` → itdTripDateTimeDepArr=arr.
    func tripURL(originId: String, destinationId: String, at date: Date, arrival: Bool,
                 maxChanges: Int? = nil, changeSpeed: String? = nil) -> URL {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = EFA.timeZone
        let c = cal.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        let d = String(format: "%04d%02d%02d", c.year!, c.month!, c.day!)
        let t = String(format: "%02d%02d", c.hour!, c.minute!)
        var params: [(String, String)] = [
            ("outputFormat", "JSON"), ("language", "de"), ("sessionID", "0"),
            ("type_origin", "stop"), ("name_origin", originId),
            ("type_destination", "stop"), ("name_destination", destinationId),
            ("itdDate", d), ("itdTime", t), ("itdTripDateTimeDepArr", arrival ? "arr" : "dep"),
            ("coordOutputFormat", "WGS84[DD.DDDDD]"), ("coordListOutputFormat", "STRING"),
        ]
        if let maxChanges { params.append(("maxChanges", String(maxChanges))) }
        if let changeSpeed { params.append(("changeSpeed", changeSpeed)) }
        return Self.url("XSLT_TRIP_REQUEST2", params)
    }

    /// `maxChanges`: höchstens so viele Umstiege; `changeSpeed`: "slow" | "normal" | "fast" (Umsteigetempo).
    public func planTrip(originId: String, destinationId: String, at date: Date, arrival: Bool = false,
                         maxChanges: Int? = nil, changeSpeed: String? = nil) async throws -> [Trip] {
        let url = tripURL(originId: originId, destinationId: destinationId, at: date, arrival: arrival,
                          maxChanges: maxChanges, changeSpeed: changeSpeed)
        return Trip.propagateInfos(try await fetch(TripEnvelope.self, url).trips)
    }

    /// Wie `planTrip`, liefert zusätzlich das rohe Trip-JSON (für den Assistenten-Chatverlauf).
    public func planTripRaw(originId: String, destinationId: String, at date: Date, arrival: Bool = false) async throws -> [(trip: Trip, raw: Data)] {
        let data = try await fetchData(tripURL(originId: originId, destinationId: destinationId, at: date, arrival: arrival))
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw EFAError.decoding }
        let items: [Any] = (obj["trips"] as? [Any]) ?? (obj["trips"].map { [$0] } ?? [])
        return items.compactMap { item in
            guard let raw = try? JSONSerialization.data(withJSONObject: item),
                  let trip = try? JSONDecoder().decode(Trip.self, from: raw) else { return nil }
            return (trip, raw)
        }
    }
}
