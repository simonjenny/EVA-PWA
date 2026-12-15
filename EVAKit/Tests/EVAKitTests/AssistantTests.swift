import Foundation
import XCTest
@testable import EVAKit

final class AssistantTests: XCTestCase {
    func test_markdownBlocks() {
        let md = "# Titel\n- eins\n* zwei\n1. drei\n---\n| A | B |\n|---|---|\n| 1 | 2 |\n\nText **fett**"
        XCTAssertEqual(MarkdownBlock.parse(md), [
            .heading("Titel"), .bullet(marker: "•", text: "eins"), .bullet(marker: "•", text: "zwei"),
            .bullet(marker: "1.", text: "drei"), .rule,
            .table(header: ["A", "B"], rows: [["1", "2"]]), .spacer, .paragraph("Text **fett**"),
        ])
    }

    func test_parseISOUsesZurichTime() {
        let d = AssistantAgent.parseISO("2026-12-11T14:30:00")!
        XCTAssertEqual(d.timeIntervalSince1970, 1_796_995_800, accuracy: 0)  // 13:30 UTC
    }

    func test_systemPromptMentionsHome() {
        let p = AssistantAgent.systemPrompt(AssistantContext(home: Stop(stopId: "1", stopName: "Aeschenplatz")))
        XCTAssertTrue(p.contains("\"Aeschenplatz\" (Stop-ID: 1)"))
        XCTAssertTrue(AssistantAgent.systemPrompt(AssistantContext()).contains("keine Heimhaltestelle"))
    }

    func test_disruptionsDecodeSingleObjectAndNesting() throws {
        let json = #"{"infos":{"current":{"id":"7","urlText":"Tram 10","content":"c","properties":{"additionalContent":"Details","genericParams":{"AlertCause":"CONSTRUCTION"}},"timestamps":{"validity":{"from":"a","to":"b"}},"affected":{"lines":{"number":"10","name":"Tram 10"},"stops":[{"name":"Aeschen"}]}}}}"#
        let items = try JSONDecoder().decode(DisruptionEnvelope.self, from: Data(json.utf8)).items
        XCTAssertEqual(items.count, 1)
        XCTAssertEqual(items[0].description, "Details")
        XCTAssertEqual(items[0].cause, "CONSTRUCTION")
        XCTAssertEqual(items[0].validFrom, "a")
        XCTAssertEqual(items[0].affectedLines, ["10"])
        XCTAssertEqual(items[0].affectedStops, ["Aeschen"])
    }

    func test_modelsFilteredAndSorted() async throws {
        let body = #"{"data":[{"id":"b","name":"Zeta","supported_parameters":["tools"]},{"id":"a","name":"Alpha","supported_parameters":["tools","x"]},{"id":"c","name":"NoTools","supported_parameters":["x"]}]}"#
        let c = OpenRouterClient { _ in (Data(body.utf8), 200) }
        let m = try await c.fetchToolCapableModels(apiKey: "k")
        XCTAssertEqual(m.map(\.id), ["a", "b"])
    }

    func test_httpErrorUsesApiMessage() async {
        let c = OpenRouterClient { _ in (Data(#"{"error":{"message":"Bad key"}}"#.utf8), 401) }
        do { _ = try await c.send(apiKey: "k", model: "m", messages: [], tools: []); XCTFail() }
        catch { XCTAssertEqual((error as? AssistantError)?.message, "Bad key") }
    }

    func test_toolLoopRunsToolThenAnswers() async throws {
        final class Counter: @unchecked Sendable { var n = 0 }
        let counter = Counter()
        let call = #"{"choices":[{"finish_reason":"tool_calls","message":{"role":"assistant","content":null,"tool_calls":[{"id":"t1","type":"function","function":{"name":"get_disruptions","arguments":"{}"}}]}}]}"#
        let final = #"{"choices":[{"finish_reason":"stop","message":{"role":"assistant","content":"Fertig"}}]}"#
        let or = OpenRouterClient { req in
            counter.n += 1
            if counter.n == 2 {  // zweite Anfrage enthält das Tool-Ergebnis
                XCTAssertTrue(String(data: req.httpBody ?? Data(), encoding: .utf8)!.contains("tool_call_id"))
            }
            return (Data((counter.n == 1 ? call : final).utf8), 200)
        }
        let efa = EFAClient { _ in Data(#"{"infos":{"current":[]}}"#.utf8) }
        let agent = AssistantAgent(openRouter: or, efa: efa, location: { throw AssistantError("x") })
        let r = try await agent.respond(history: [ChatMessage(role: "user", content: "Hi")], apiKey: "k", model: "m", context: AssistantContext())
        XCTAssertEqual(r?.content, "Fertig")
        XCTAssertEqual(counter.n, 2)
    }

    @MainActor func test_storeKeepsLastTenAndPersists() {
        let d = UserDefaults(suiteName: "assistant-test")!; d.removePersistentDomain(forName: "assistant-test")
        let s = AssistantStore(defaults: d, secret: SecretStore(load: { "" }, save: { _ in }))
        for i in 0..<12 { s.addMessage(ChatMessage(role: "user", content: "\(i)")) }
        XCTAssertEqual(s.history.count, 10)
        XCTAssertEqual(s.history.first?.content, "2")
        let s2 = AssistantStore(defaults: d, secret: SecretStore(load: { "" }, save: { _ in }))
        XCTAssertEqual(s2.history.count, 10)
        s2.clearHistory(); XCTAssertTrue(s2.history.isEmpty)
    }
}
