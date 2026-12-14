import Foundation

/// Skills: feste Abläufe für häufige Anfragen. Sie laufen ohne Sprachmodell – schnell, offline-robust und
/// unabhängig davon, wie gut das gewählte Modell Absichten erkennt. Alles andere geht ans Modell.
extension AssistantAgent {
    enum Skill: Equatable {
        case disruptions
        case departures(Stop?)           // nil = nächste Haltestelle
        case tripHome
        case trip(from: String?, to: String)   // from nil = Standort
    }

    /// Erkennt die Absicht. Anfragen mit Zeitangabe oder unbekannten Orten bleiben beim Modell.
    static func detect(_ raw: String, _ c: AssistantContext) -> Skill? {
        let t = raw.lowercased()
        let has = { (words: [String]) in words.contains { t.contains($0) } }
        // Zeitangaben und Ziele mit «nach X» kann das Modell besser auflösen.
        let timed = t.contains(where: \.isNumber) || has(["morgen", "abend", "früh", "später", "gestern", "ankommen", "spätestens"])

        if has(["störung", "baustelle", "ausfall", "ausfäll", "umleitung"]) { return .disruptions }

        let asksDepartures = has(["abfahrt", "fährt", "nächste bus", "nächste tram", "nächster bus", "nächster zug", "nächstes tram", "nächster tram"])
        if asksDepartures && !timed {
            if let home = c.home, has(["zuhause", "zu hause", "daheim", "heimhaltestelle", "bei mir zu"]) { return .departures(home) }
            if let m = c.monitor, has(["monitor"]) { return .departures(m) }
            if let fav = c.favorites.filter({ t.contains($0.stopName.lowercased()) }).max(by: { $0.stopName.count < $1.stopName.count }) {
                return .departures(fav)
            }
            if has(["hier", "standort", "nähe", "bei mir", "von mir"]) { return .departures(nil) }
        }

        if !timed, !asksDepartures, c.home != nil,
           has(["nach hause", "nachhause", "heimweg", "heimwärts", "nach haus", "heim "]) || t.hasSuffix(" heim") {
            return .tripHome
        }

        // «von A nach/zu/zur/zum B» bzw. «wie komme ich nach B» (ohne Zeitangabe)
        if !timed, !asksDepartures {
            if let m = raw.firstMatch(of: /(?:von|vom|ab)\s+(.+?)\s+(?:zur|zum|zu|nach|bis)\s+(.+?)[\s?!.]*$/.ignoresCase()) {
                let from = String(m.1), here = ["hier", "mir", "meinem standort", "meinem aktuellen standort"]
                return .trip(from: here.contains(from.lowercased()) ? nil : from, to: String(m.2))
            }
            if has(["komme", "fahre", "verbindung", "route", "weg"]),
               let m = raw.firstMatch(of: /(?:nach|zur|zum)\s+(.+?)[\s?!.]*$/.ignoresCase()) {
                return .trip(from: nil, to: String(m.1))
            }
        }
        return nil
    }

    static let basel = (lat: 47.5476, lon: 7.5896)

    /// Mehrdeutige Namen («Messe», «Bahnhof») löst die Nähe auf: Standort, sonst Basel.
    /// Nur unter den ersten Treffern wählen, damit die Relevanz der Suche erhalten bleibt.
    static func closest(_ results: [StopResult], to ref: (lat: Double, lon: Double)?) -> StopResult? {
        let r = ref ?? basel
        func d(_ s: StopResult) -> Double {
            guard let la = s.lat, let lo = s.lon else { return .infinity }
            let dx = (lo - r.lon) * cos(r.lat * .pi / 180), dy = la - r.lat
            return dx * dx + dy * dy
        }
        return results.prefix(8).min { d($0) < d($1) } ?? results.first
    }

    /// Mehrere gleich plausible Haltestellen in verschiedenen Orten (z. B. Messe Basel / Messe Lörrach) → Rückfrage.
    /// Kein Rückfrage, wenn ein Treffer genau so heisst oder der nächste klar näher liegt.
    static func ambiguity(_ results: [StopResult], query: String, ref: (lat: Double, lon: Double)?) -> [StopResult]? {
        if results.contains(where: { $0.name.lowercased() == query.lowercased() }) { return nil }
        let r = ref ?? basel
        func km(_ s: StopResult) -> Double {
            guard let la = s.lat, let lo = s.lon else { return .infinity }
            return (pow((lo - r.lon) * cos(r.lat * .pi / 180), 2) + pow(la - r.lat, 2)).squareRoot() * 111
        }
        let ranked = results.prefix(8).filter { $0.lat != nil }.sorted { km($0) < km($1) }
        guard let first = ranked.first else { return nil }
        var picks = [first]
        for o in ranked.dropFirst() where !picks.contains(where: { $0.place == o.place }) && km(o) < 15 && km(o) < 4 * km(first) + 1 {
            picks.append(o)
        }
        return picks.count > 1 ? Array(picks.prefix(3)) : nil
    }

    static func isoNow(_ d: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = EFA.timeZone; f.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"
        return f.string(from: d)
    }

    /// Führt einen passenden Skill aus. `nil` = kein Skill / fehlgeschlagen → Sprachmodell übernimmt.
    public func runSkill(for text: String, context c: AssistantContext) async -> ChatMessage? {
        guard let skill = Self.detect(text, c) else { return nil }
        var trips: [ChatTrip] = [], deps: [ChatDeparture] = [], disr: [Disruption] = []
        func message(_ text: String) -> ChatMessage {
            ChatMessage(role: "assistant", content: text, trips: trips.isEmpty ? nil : trips,
                        departures: deps.isEmpty ? nil : deps, disruptions: disr.isEmpty ? nil : disr)
        }
        do {
            switch skill {
            case .disruptions:
                _ = try await execute("get_disruptions", .object([:]), trips: &trips, departures: &deps, disruptions: &disr)
                return message(disr.isEmpty ? String(localized: "Aktuell sind keine Störungen gemeldet.")
                                            : String(localized: "Das ist aktuell gemeldet:"))

            case .departures(let stop):
                guard let target = stop.map({ ($0.stopId, $0.stopName) }) ?? c.nearest.map({ ($0.id, $0.name) }) else { return nil }
                _ = try await execute("get_departures", .object(["stopId": .string(target.0)]), trips: &trips, departures: &deps, disruptions: &disr)
                return message(deps.isEmpty ? String(localized: "Bei «\(target.1)» sind gerade keine Abfahrten gemeldet.")
                                            : String(localized: "Nächste Abfahrten bei «\(target.1)»:"))

            case .trip(let fromName, let toName):
                typealias Hit = (id: String, name: String)
                /// Ein Treffer, oder mehrere gleich plausible zur Rückfrage.
                func lookup(_ name: String) async throws -> (hit: Hit?, options: [StopResult]?) {
                    let r = try await efa.searchStops(name)
                    if let alt = Self.ambiguity(r, query: name, ref: c.location) { return (nil, alt) }
                    let exact = r.first { $0.name.lowercased() == name.lowercased() }
                    return ((exact ?? Self.closest(r, to: c.location)).map { ($0.id, $0.name) }, nil)
                }
                func ask(_ query: String, _ opts: [StopResult], isFrom: Bool) -> ChatMessage {
                    ChatMessage(role: "assistant",
                                content: String(localized: "Mehrere Haltestellen passen zu «\(query)». Welche meinst du?"),
                                choices: opts.map { o in
                        let label = o.place.isEmpty || o.name.contains(o.place) ? o.name : "\(o.name) (\(o.place))"
                        let reply = isFrom ? "Von \(o.name) nach \(toName)"
                                           : (fromName.map { "Von \($0) nach \(o.name)" } ?? "Wie komme ich nach \(o.name)")
                        return ChatOption(label: label, reply: reply)
                    })
                }
                var from: Hit
                if let fromName {
                    let f = try await lookup(fromName)
                    if let opts = f.options { return ask(fromName, opts, isFrom: true) }
                    guard let h = f.hit else { return nil }
                    from = h
                } else {
                    guard let n = c.nearest else { return nil }
                    from = (n.id, n.name)
                }
                let t = try await lookup(toName)
                if let opts = t.options { return ask(toName, opts, isFrom: false) }
                guard let to = t.hit, from.id != to.id else { return nil }
                _ = try await execute("plan_trip", .object(["originId": .string(from.id), "destinationId": .string(to.id),
                                                            "dateTime": .string(Self.isoNow(c.now)), "depArr": .string("dep")]),
                                      trips: &trips, departures: &deps, disruptions: &disr)
                guard !trips.isEmpty else { return nil }
                return message(String(localized: "So kommst du von «\(from.name)» nach «\(to.name)»:"))

            case .tripHome:
                guard let home = c.home, let from = c.nearest else { return nil }
                if from.id == home.stopId { return message(String(localized: "Du bist schon bei deiner Heimhaltestelle «\(home.stopName)».")) }
                _ = try await execute("plan_trip", .object(["originId": .string(from.id), "destinationId": .string(home.stopId),
                                                            "dateTime": .string(Self.isoNow(c.now)), "depArr": .string("dep")]),
                                      trips: &trips, departures: &deps, disruptions: &disr)
                guard !trips.isEmpty else { return nil }
                return message(String(localized: "So kommst du von «\(from.name)» nach Hause:"))
            }
        } catch {
            return nil
        }
    }
}
