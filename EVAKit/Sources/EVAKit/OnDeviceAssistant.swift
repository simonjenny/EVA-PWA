import Foundation
#if canImport(FoundationModels) && !os(watchOS)
import FoundationModels
#endif

/// Assistent ohne API-Key: Apples Sprachmodell auf dem Gerät (iOS 26+, Apple Intelligence) mit denselben EFA-Tools.
extension AssistantAgent {
    /// `true`, wenn das Modell auf diesem Gerät bereit ist.
    public static var onDeviceAvailable: Bool {
        #if canImport(FoundationModels) && !os(watchOS)
        if #available(iOS 26.0, macOS 26.0, *), case .available = SystemLanguageModel.default.availability { return true }
        #endif
        return false
    }

    public func respondOnDevice(history: [ChatMessage], context: AssistantContext) async throws -> ChatMessage? {
        #if canImport(FoundationModels) && !os(watchOS)
        if #available(iOS 26.0, macOS 26.0, *), Self.onDeviceAvailable {
            return try await respondWithFoundationModels(history: history, context: context)
        }
        #endif
        throw AssistantError(String(localized: "Das Sprachmodell auf dem Gerät ist nicht verfügbar. Aktiviere Apple Intelligence oder gib einen OpenRouter-Key ein."))
    }
}

#if canImport(FoundationModels) && !os(watchOS)
@available(iOS 26.0, macOS 26.0, *)
private actor Collected {
    var calls = 0
    var trips: [ChatTrip] = [], departures: [ChatDeparture] = [], disruptions: [Disruption] = []
    func merge(_ t: [ChatTrip], _ d: [ChatDeparture], _ s: [Disruption]) {
        calls += 1
        if !t.isEmpty { trips = t }
        if !d.isEmpty { departures = d }
        if !s.isEmpty { disruptions = s }
    }
}

@available(iOS 26.0, macOS 26.0, *)
private struct EFATool<Args: Generable>: Tool {
    let name: String
    let description: String
    let toJSON: @Sendable (Args) -> JSONValue
    let run: @Sendable (String, JSONValue) async -> String

    func call(arguments: Args) async throws -> String { await run(name, toJSON(arguments)) }
}

@available(iOS 26.0, macOS 26.0, *)
@Generable private struct QueryArgs { @Guide(description: "Name der Haltestelle") var query: String }
@available(iOS 26.0, macOS 26.0, *)
@Generable private struct StopArgs { @Guide(description: "EFA-Haltestellennummer aus search_stops") var stopId: String }
@available(iOS 26.0, macOS 26.0, *)
@Generable private struct TripArgs {
    @Guide(description: "EFA-ID der Starthaltestelle") var originId: String
    @Guide(description: "EFA-ID der Zielhaltestelle") var destinationId: String
    @Guide(description: "ISO 8601 Datum/Zeit, z.B. 2024-01-15T14:30:00") var dateTime: String
    @Guide(description: "dep = Abfahrt, arr = Ankunft") var depArr: String
}
@available(iOS 26.0, macOS 26.0, *)
@Generable private struct NoArgs {}

@available(iOS 26.0, macOS 26.0, *)
extension AssistantAgent {
    fileprivate func respondWithFoundationModels(history: [ChatMessage], context: AssistantContext) async throws -> ChatMessage? {
        let collected = Collected()
        let agent = self
        let run: @Sendable (String, JSONValue) async -> String = { name, args in
            var t: [ChatTrip] = [], d: [ChatDeparture] = [], s: [Disruption] = []
            let result: JSONValue
            do {
                result = try await agent.execute(name, args, trips: &t, departures: &d, disruptions: &s)
            } catch {
                result = .object(["error": .string((error as? LocalizedError)?.errorDescription ?? error.localizedDescription)])
            }
            await collected.merge(t, d, s)
            // ponytail: hartes Zeichenlimit, das Modell hat nur ~4k Token Kontext. Besser: Ergebnisse pro Tool kürzen.
            return String(result.jsonString.prefix(1500))
        }
        let tools: [any Tool] = [
            EFATool<QueryArgs>(name: "search_stops", description: "Sucht Haltestellen im BVB-Netz Basel anhand eines Namens.",
                               toJSON: { .object(["query": .string($0.query)]) }, run: run),
            EFATool<StopArgs>(name: "get_departures", description: "Aktuelle Abfahrten an einer Haltestelle. Erst search_stops aufrufen.",
                              toJSON: { .object(["stopId": .string($0.stopId)]) }, run: run),
            EFATool<TripArgs>(name: "plan_trip", description: "Plant eine Reise zwischen zwei Haltestellen. Erst search_stops aufrufen.",
                              toJSON: { .object(["originId": .string($0.originId), "destinationId": .string($0.destinationId),
                                                 "dateTime": .string($0.dateTime), "depArr": .string($0.depArr)]) }, run: run),
            EFATool<NoArgs>(name: "get_disruptions", description: "Aktuelle Störungen und Baustellen im BVB-Netz.",
                            toJSON: { _ in .object([:]) }, run: run),
            EFATool<NoArgs>(name: "get_nearest_stop", description: "Nächstgelegene Haltestelle zum GPS-Standort des Benutzers.",
                            toJSON: { _ in .object([:]) }, run: run),
        ]
        // ponytail: kein Mehrfach-Turn-Transcript, nur die letzten Nachrichten als Text im Prompt.
        let prompt = history.suffix(5).map { ($0.role == "user" ? "Benutzer: " : "Assistent: ") + $0.content }.joined(separator: "\n")
        let session = LanguageModelSession(tools: tools, instructions: Self.systemPrompt(context))
        var text = try await session.respond(to: prompt).content
        // Das kleine Modell antwortet gern ohne Tool-Aufruf und erfindet dann Inhalte: einmal nachfassen.
        if await collected.calls == 0 {
            text = try await session.respond(to: "Du hast kein Tool benutzt. Rufe zuerst die passenden Tools auf (search_stops, dann plan_trip oder get_departures) und antworte erst danach.").content
        }
        guard !text.isEmpty else { return nil }
        let (t, d, s) = (await collected.trips, await collected.departures, await collected.disruptions)
        return ChatMessage(role: "assistant", content: text, trips: t.isEmpty ? nil : t,
                           departures: d.isEmpty ? nil : d, disruptions: s.isEmpty ? nil : s)
    }
}
#endif
