import Foundation
import Observation
import Security

// MARK: - Chat-Modell

/// Verbindung im Chat; speichert das rohe EFA-JSON, damit der Verlauf neu startbar bleibt.
public struct ChatTrip: Codable, Hashable, Sendable {
    public var raw: Data
    public init(raw: Data) { self.raw = raw }

    public var trip: Trip? { try? JSONDecoder().decode(Trip.self, from: raw) }
}

/// Eine Abfahrt für die Chat-Karte (Departure selbst ist nicht Codable).
public struct ChatDeparture: Codable, Hashable, Sendable {
    public var line: String, symbol: String, motType: Int, direction: String, platform: String
    public var minutes: Int?, delay: Int?, cancelled: Bool

    public init(_ d: Departure) {
        let l = d.servingLine
        line = l?.number ?? ""; symbol = l?.symbol ?? ""; motType = l?.motType ?? 5
        direction = l?.direction ?? ""; platform = d.platformName
        minutes = d.countdown; delay = l?.delay; cancelled = d.cancelled
    }

    public var serving: ServingLine { ServingLine(number: line, symbol: symbol, motType: motType, direction: direction, delay: delay) }
}

/// Antwortvorschlag zum Antippen, wenn der Assistent nachfragt. `reply` wird als Benutzernachricht gesendet.
public struct ChatOption: Codable, Hashable, Sendable {
    public var label: String, reply: String
    public init(label: String, reply: String) { self.label = label; self.reply = reply }
}

public struct ChatMessage: Codable, Hashable, Sendable {
    public var role: String          // "user" | "assistant"
    public var content: String
    public var trips: [ChatTrip]?
    public var departures: [ChatDeparture]?
    public var disruptions: [Disruption]?
    public var choices: [ChatOption]?
    public init(role: String, content: String, trips: [ChatTrip]? = nil, departures: [ChatDeparture]? = nil, disruptions: [Disruption]? = nil, choices: [ChatOption]? = nil) {
        self.role = role; self.content = content; self.trips = trips; self.departures = departures; self.disruptions = disruptions; self.choices = choices
    }
}

/// Kompakte Verbindungskarte (Port von `getTripSummary`).
public struct TripSummary: Sendable, Equatable {
    public var depTime, arrTime, origin, destination, duration: String
    public var lines: [TripLeg]
    public var changes: Int

    public init?(_ trip: Trip) {
        guard !trip.legs.isEmpty else { return nil }
        depTime = trip.departure?.dateTime?.label ?? "–"
        arrTime = trip.arrival?.dateTime?.label ?? "–"
        origin = trip.departure?.name ?? ""
        destination = trip.arrival?.name ?? ""
        let p = trip.duration.split(separator: ":").compactMap { Int($0) }
        let (h, m) = (p.first ?? 0, p.count > 1 ? p[1] : 0)
        duration = h > 0 ? (m > 0 ? "\(h) h \(m) min" : "\(h) h") : "\(m) min"
        lines = trip.transitLegs.filter { !$0.number.isEmpty }
        changes = trip.changes
    }
}

// MARK: - Speicher

/// Schlüsselbund-Zugriff für den API-Key (nicht in UserDefaults).
public struct SecretStore: Sendable {
    public var load: @Sendable () -> String
    public var save: @Sendable (String) -> Void

    public init(load: @escaping @Sendable () -> String, save: @escaping @Sendable (String) -> Void) {
        self.load = load; self.save = save
    }

    private static func query() -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: "ch.b65.ov.assistant",
         kSecAttrAccount as String: "openrouter-api-key"]
    }

    public static let keychain: SecretStore = {
        return SecretStore(
            load: {
                let q = query()
                var out: CFTypeRef?
                let status = SecItemCopyMatching(q.merging([kSecReturnData as String: true]) { $1 } as CFDictionary, &out)
                return status == errSecSuccess ? (out as? Data).flatMap { String(data: $0, encoding: .utf8) } ?? "" : ""
            },
            save: { value in
                let q = query()
                SecItemDelete(q as CFDictionary)
                guard !value.isEmpty else { return }
                SecItemAdd(q.merging([kSecValueData as String: Data(value.utf8)]) { $1 } as CFDictionary, nil)
            })
    }()
}

/// Port von `stores/assistant.js`. Lokal auf dem iPhone – nicht in der App Group, nicht auf der Watch.
@MainActor @Observable
public final class AssistantStore {
    public static let maxMessages = 10

    public private(set) var apiKey: String
    public private(set) var model: String
    public private(set) var history: [ChatMessage]
    /// Standort, Heim- und Lieblingshaltestellen an das Sprachmodell mitgeben (Standard: ja).
    public private(set) var shareContext: Bool

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let secret: SecretStore

    public init(defaults: UserDefaults = .standard, secret: SecretStore = .keychain) {
        self.defaults = defaults; self.secret = secret
        apiKey = secret.load()
        model = defaults.string(forKey: "assistant-model-v1") ?? ""
        history = defaults.data(forKey: "assistant-history-v1").flatMap { try? JSONDecoder().decode([ChatMessage].self, from: $0) } ?? []
        shareContext = defaults.object(forKey: "assistant-context-v1") as? Bool ?? true
    }

    public var isConfigured: Bool { !apiKey.isEmpty && !model.isEmpty }

    /// Ohne Key ist ein gewähltes Modell sinnlos – es wird mit zurückgesetzt.
    public func setApiKey(_ key: String) {
        apiKey = key; secret.save(key)
        if key.isEmpty { setModel("") }
    }
    public func setModel(_ m: String) { model = m; defaults.set(m, forKey: "assistant-model-v1") }
    public func setShareContext(_ on: Bool) { shareContext = on; defaults.set(on, forKey: "assistant-context-v1") }
    public func addMessage(_ m: ChatMessage) {
        history = Array((history + [m]).suffix(Self.maxMessages)); persist()
    }
    public func clearHistory() { history = []; persist() }
    private func persist() { defaults.set(try? JSONEncoder().encode(history), forKey: "assistant-history-v1") }
}

/// Was der Assistent über den Benutzer weiss. Wird pro Anfrage frisch aus App-Zustand gebaut.
public struct AssistantContext: Sendable {
    public var home: Stop?
    public var monitor: Stop?
    public var favorites: [Stop]
    public var routes: [SavedRoute]
    public var location: (lat: Double, lon: Double)?
    public var nearest: StopResult?
    public var now: Date

    public init(home: Stop? = nil, monitor: Stop? = nil, favorites: [Stop] = [], routes: [SavedRoute] = [],
                location: (lat: Double, lon: Double)? = nil, nearest: StopResult? = nil, now: Date = Date()) {
        self.home = home; self.monitor = monitor; self.favorites = favorites; self.routes = routes
        self.location = location; self.nearest = nearest; self.now = now
    }

    /// Alles weglassen, was der Benutzer nicht teilen will (nur Datum/Zeit bleibt).
    public static var empty: AssistantContext { AssistantContext() }
}

// MARK: - Agent

public struct AssistantAgent: Sendable {
    public var openRouter: OpenRouterClient = .live
    public var efa: EFAClient = .live
    /// GPS-Position des Geräts (wirft, wenn nicht verfügbar).
    public var location: @Sendable () async throws -> (lat: Double, lon: Double)

    public init(openRouter: OpenRouterClient = .live, efa: EFAClient = .live,
                location: @escaping @Sendable () async throws -> (lat: Double, lon: Double)) {
        self.openRouter = openRouter; self.efa = efa; self.location = location
    }

    /// Kompakt halten: das Gerätemodell hat nur ~4k Token Kontext.
    public static func systemPrompt(_ c: AssistantContext) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "de_CH"); f.timeZone = EFA.timeZone
        f.dateFormat = "EEEE, d. MMMM y, HH:mm"
        let lang = Locale.current.language.languageCode?.identifier == "de" ? "Deutsch" : "der Sprache des Benutzers (Standard: Englisch)"

        var ctx: [String] = ["Jetzt: \(f.string(from: c.now)) Uhr (Europe/Zurich)."]
        if let n = c.nearest {
            ctx.append("Aktueller Standort bekannt. Nächste Haltestelle: \"\(n.name)\" (ID \(n.id)).")
        } else {
            ctx.append("Kein Standort verfügbar.")
        }
        ctx.append(c.home.map { "Zuhause: \"\($0.stopName)\" (ID \($0.stopId))." } ?? "Keine Heimhaltestelle gesetzt.")
        if let m = c.monitor { ctx.append("Monitor-Haltestelle: \"\(m.stopName)\" (ID \(m.stopId)).") }
        if !c.favorites.isEmpty {
            ctx.append("Gespeicherte Haltestellen: " + c.favorites.prefix(8).map { "\($0.stopName) (\($0.stopId))" }.joined(separator: "; ") + ".")
        }
        if !c.routes.isEmpty {
            ctx.append("Gespeicherte Routen: " + c.routes.prefix(4).map { "\($0.from.name) (\($0.from.id)) → \($0.to.name) (\($0.to.id))" }.joined(separator: "; ") + ".")
        }

        return """
        Du bist der Eki-Assistent für den öffentlichen Verkehr in Basel und Umgebung (BVB, BLT, SBB, DB). Antworte immer auf \(lang), kurz und freundlich.

        KONTEXT DES BENUTZERS
        \(ctx.joined(separator: "\n"))

        SO VERSTEHST DU ANFRAGEN
        - «hier», «von hier», «bei mir», «in der Nähe» = nächste Haltestelle aus dem Kontext (ID direkt verwenden; sonst get_nearest_stop).
        - «nach Hause», «heim», «Heimweg» = Ziel ist die Heimhaltestelle. Start = Standort-Haltestelle, wenn nichts anderes genannt wird.
        - «von Hause», «von zuhause» = Start ist die Heimhaltestelle.
        - Eine Haltestelle aus der Liste «Gespeicherte Haltestellen» oder eine Route daraus: ID direkt verwenden, kein search_stops.
        - Nur Haltestellen, die nicht im Kontext stehen, mit search_stops suchen. Gibt es mehrere gleich plausible Haltestellen in verschiedenen Orten (z. B. «Messe» in Basel und in Lörrach), frage kurz nach, welche gemeint ist. Sonst nimm das beste Resultat.
        - Zeitangaben: «jetzt» oder keine Angabe = aktuelle Zeit. «in 20 Minuten», «um 8», «morgen früh» rechnest du anhand von «Jetzt» in ISO 8601 um (Europe/Zurich). «um 8 Uhr ankommen» = depArr "arr".
        - «Störungen», «Ausfälle», «Baustellen» = get_disruptions.

        REGELN
        - Erfinde nie Abfahrten, Zeiten oder IDs. Nutze die Tools.
        - Abfahrten und Verbindungen erscheinen als Karten. Schreibe nur einen kurzen Satz davor, keine Aufzählung der Karteninhalte.
        - Frage höchstens einmal nach, wenn Start oder Ziel wirklich fehlt (z. B. kein Standort und kein Start genannt).
        - Du beantwortest nur Fragen zum öffentlichen Verkehr. Bei anderem sag freundlich, dass du dafür nicht da bist.
        - Keine nummerierten Listen; falls nötig einfache Aufzählungspunkte (- ).
        """
    }

    public static let tools: [JSONValue] = [
        tool("search_stops", "Sucht nach Haltestellen anhand eines Namens im BVB-Netz Basel.",
             ["query": ("string", "Name der Haltestelle")], required: ["query"]),
        tool("get_departures", "Gibt aktuelle Abfahrten an einer Haltestelle zurück. Erst search_stops aufrufen.",
             ["stopId": ("string", "EFA-Haltestellennummer")], required: ["stopId"]),
        tool("plan_trip", "Plant eine Reise zwischen zwei Haltestellen. Erst search_stops aufrufen.",
             ["originId": ("string", "EFA-ID der Starthaltestelle"),
              "destinationId": ("string", "EFA-ID der Zielhaltestelle"),
              "dateTime": ("string", "ISO 8601 Datum/Zeit (z.B. 2024-01-15T14:30:00)"),
              "depArr": ("string", "dep = Abfahrt, arr = Ankunft")],
             required: ["originId", "destinationId", "dateTime", "depArr"]),
        tool("get_disruptions", "Gibt aktuelle Störungen und Baustellen im BVB-Netz zurück.", [:], required: []),
        tool("get_nearest_stop", "Ermittelt den aktuellen GPS-Standort des Benutzers und gibt die nächstgelegene Haltestelle zurück. Verwende dieses Tool wenn der Benutzer \"von hier\", \"von meinem Standort\" schreibt oder keine Starthaltestelle nennt.",
             [:], required: []),
    ]

    private static func tool(_ name: String, _ desc: String, _ props: [String: (String, String)], required: [String]) -> JSONValue {
        .object(["type": .string("function"), "function": .object([
            "name": .string(name), "description": .string(desc),
            "parameters": .object([
                "type": .string("object"),
                "properties": .object(props.mapValues { .object(["type": .string($0.0), "description": .string($0.1)]) }),
                "required": .array(required.map { .string($0) }),
            ]),
        ])])
    }

    private func encode<T: Encodable>(_ v: T) -> JSONValue {
        (try? JSONDecoder().decode(JSONValue.self, from: JSONEncoder().encode(v))) ?? .null
    }

    /// Führt ein Tool aus; Verbindungen werden für die Chat-Karten in `trips` gesammelt.
    func execute(_ name: String, _ args: JSONValue, trips: inout [ChatTrip], departures: inout [ChatDeparture], disruptions: inout [Disruption]) async throws -> JSONValue {
        switch name {
        case "search_stops":
            // Nach Nähe sortieren (Standort, sonst Basel), damit «Messe» die Basler und nicht die Lörracher ist.
            let found = try await efa.searchStops(args["query"]?.string ?? "")
            let ref = (try? await location()) ?? Self.basel
            func dist(_ s: StopResult) -> Double {
                guard let la = s.lat, let lo = s.lon else { return .infinity }
                return pow((lo - ref.lon) * cos(ref.lat * .pi / 180), 2) + pow(la - ref.lat, 2)
            }
            return encode(Array(found.prefix(8)).sorted { dist($0) < dist($1) })
        case "get_departures":
            let deps = try await efa.getDepartures(stopId: args["stopId"]?.string ?? "")
            departures = deps.prefix(4).map(ChatDeparture.init)
            return .array(deps.map { d in .object([
                "line": .string(d.servingLine?.displayNumber ?? ""),
                "direction": .string(d.servingLine?.direction ?? ""),
                "countdownMinutes": d.countdown.map { .number(Double($0)) } ?? .null,
                "platform": .string(d.platformName),
                "delayMinutes": d.servingLine?.delay.map { .number(Double($0)) } ?? .null,
            ]) })
        case "plan_trip":
            guard let iso = args["dateTime"]?.string, let date = Self.parseISO(iso) else { throw AssistantError(String(localized: "Ungültiges Datum")) }
            let found = try await efa.planTripRaw(originId: args["originId"]?.string ?? "",
                                                  destinationId: args["destinationId"]?.string ?? "",
                                                  at: date, arrival: args["depArr"]?.string == "arr")
            trips = found.prefix(5).map { ChatTrip(raw: $0.raw) }
            return .array(found.compactMap { TripSummary($0.trip) }.map { s in .object([
                "origin": .string(s.origin), "destination": .string(s.destination),
                "departure": .string(s.depTime), "arrival": .string(s.arrTime),
                "duration": .string(s.duration), "changes": .number(Double(s.changes)),
                "lines": .array(s.lines.map { .string($0.number) }),
            ]) })
        case "get_disruptions":
            let all = try await efa.getDisruptions()
            disruptions = Array(all.prefix(3))
            return encode(all)
        case "get_nearest_stop":
            let p = try await location()
            guard let stop = try await efa.findNearestStop(lat: p.lat, lon: p.lon) else {
                throw AssistantError(String(localized: "Keine Haltestelle in der Nähe gefunden."))
            }
            return encode(stop)
        default:
            throw AssistantError("Unbekanntes Tool: \(name)")
        }
    }

    /// `new Date("2024-01-15T14:30:00")` = Ortszeit; EFA erwartet Europe/Zurich.
    static func parseISO(_ s: String) -> Date? {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = EFA.timeZone
        for fmt in ["yyyy-MM-dd'T'HH:mm:ss", "yyyy-MM-dd'T'HH:mm", "yyyy-MM-dd HH:mm", "yyyy-MM-dd"] {
            f.dateFormat = fmt
            if let d = f.date(from: s) { return d }
        }
        return ISO8601DateFormatter().date(from: s)
    }

    /// Antwort auf den Verlauf (letzte Nachricht = Benutzer). Bis zu 5 Tool-Runden. `nil` = leere Antwort.
    public func respond(history: [ChatMessage], apiKey: String, model: String, context: AssistantContext) async throws -> ChatMessage? {
        var msgs = [APIMessage(role: "system", content: Self.systemPrompt(context))]
            + history.map { APIMessage(role: $0.role, content: $0.content) }
        var trips: [ChatTrip] = []
        var departures: [ChatDeparture] = []
        var disruptions: [Disruption] = []
        var choice = try await openRouter.send(apiKey: apiKey, model: model, messages: msgs, tools: Self.tools)
        var rounds = 0
        while choice?.finish_reason == "tool_calls", let calls = choice?.message?.tool_calls, !calls.isEmpty, rounds < 5 {
            rounds += 1
            msgs.append(choice!.message!)
            for tc in calls {
                let result: JSONValue
                do {
                    let args = (try? JSONDecoder().decode(JSONValue.self, from: Data((tc.function.arguments.isEmpty ? "{}" : tc.function.arguments).utf8))) ?? .object([:])
                    result = try await execute(tc.function.name, args, trips: &trips, departures: &departures, disruptions: &disruptions)
                } catch {
                    result = .object(["error": .string((error as? LocalizedError)?.errorDescription ?? error.localizedDescription)])
                }
                msgs.append(APIMessage(role: "tool", content: result.jsonString, tool_call_id: tc.id))
            }
            choice = try await openRouter.send(apiKey: apiKey, model: model, messages: msgs, tools: Self.tools)
        }
        guard let text = choice?.message?.content, !text.isEmpty else { return nil }
        return ChatMessage(role: "assistant", content: text, trips: trips.isEmpty ? nil : trips, departures: departures.isEmpty ? nil : departures, disruptions: disruptions.isEmpty ? nil : disruptions)
    }
}

// MARK: - Markdown (Block-Ebene; Inline übernimmt AttributedString)

public enum MarkdownBlock: Equatable, Sendable {
    case heading(String), bullet(marker: String, text: String), rule, spacer, paragraph(String)
    case table(header: [String], rows: [[String]])

    /// Port von `renderMarkdown` aus AssistantView.vue.
    public static func parse(_ text: String) -> [MarkdownBlock] {
        func cells(_ row: String) -> [String] {
            var p = row.split(separator: "|", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }
            if p.first == "" { p.removeFirst() }
            if p.last == "" { p.removeLast() }
            return p
        }
        func isSeparator(_ row: String) -> Bool {
            row.filter { !"|-: ".contains($0) }.trimmingCharacters(in: .whitespaces).isEmpty
        }
        let lines = text.components(separatedBy: "\n")
        var out: [MarkdownBlock] = []
        var i = 0
        while i < lines.count {
            let line = lines[i]
            let t = line.trimmingCharacters(in: .whitespaces)
            if t.isEmpty { out.append(.spacer); i += 1; continue }
            if let m = line.firstMatch(of: /^#{1,3} (.+)/) { out.append(.heading(String(m.1))); i += 1; continue }
            if t.count >= 3, t.allSatisfy({ $0 == "-" }) { out.append(.rule); i += 1; continue }
            if t.hasPrefix("|") {
                var tbl: [String] = []
                while i < lines.count, lines[i].trimmingCharacters(in: .whitespaces).hasPrefix("|") { tbl.append(lines[i]); i += 1 }
                let body = tbl.filter { !isSeparator($0) }
                if let head = body.first { out.append(.table(header: cells(head), rows: body.dropFirst().map(cells))) }
                continue
            }
            if let m = line.firstMatch(of: /^[-*•] (.+)/) { out.append(.bullet(marker: "•", text: String(m.1))); i += 1; continue }
            if let m = line.firstMatch(of: /^(\d+)\. (.+)/) { out.append(.bullet(marker: "\(m.1).", text: String(m.2))); i += 1; continue }
            out.append(.paragraph(line)); i += 1
        }
        return out
    }
}
