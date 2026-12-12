import Foundation

public struct ToolCall: Codable, Hashable, Sendable {
    public struct Function: Codable, Hashable, Sendable { public var name: String; public var arguments: String }
    public var id: String
    public var type: String
    public var function: Function
}

/// Nachricht im OpenRouter-/OpenAI-Format.
public struct APIMessage: Codable, Hashable, Sendable {
    public var role: String
    public var content: String?
    public var tool_calls: [ToolCall]?
    public var tool_call_id: String?

    public init(role: String, content: String?, tool_calls: [ToolCall]? = nil, tool_call_id: String? = nil) {
        self.role = role; self.content = content; self.tool_calls = tool_calls; self.tool_call_id = tool_call_id
    }

    enum CodingKeys: String, CodingKey { case role, content, tool_calls, tool_call_id }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(role, forKey: .role)
        try c.encode(content, forKey: .content)   // null bei Tool-Call-Nachrichten
        try c.encodeIfPresent(tool_calls, forKey: .tool_calls)
        try c.encodeIfPresent(tool_call_id, forKey: .tool_call_id)
    }
}

public struct ChatChoice: Decodable, Sendable {
    public var finish_reason: String?
    public var message: APIMessage?
}

public struct ModelInfo: Hashable, Sendable, Identifiable {
    public var id: String; public var name: String
    public init(id: String, name: String) { self.id = id; self.name = name }
}

public struct AssistantError: Error, LocalizedError, Equatable, Sendable {
    public var message: String
    public init(_ message: String) { self.message = message }
    public var errorDescription: String? { message }
}

/// Port von `src/services/openrouter.js`.
public struct OpenRouterClient: Sendable {
    public typealias Transport = @Sendable (URLRequest) async throws -> (Data, Int)
    public static let baseURL = "https://openrouter.ai/api/v1"
    private let transport: Transport

    public init(transport: @escaping Transport) { self.transport = transport }

    public init(session: URLSession = .shared) {
        transport = { req in
            let (data, resp) = try await session.data(for: req)
            return (data, (resp as? HTTPURLResponse)?.statusCode ?? 0)
        }
    }

    public static let live = OpenRouterClient()

    private func call(_ req: URLRequest) async throws -> (Data, Int) {
        do { return try await transport(req) }
        catch let e as URLError where e.code == .timedOut { throw AssistantError(String(localized: "Zeitüberschreitung – bitte erneut versuchen.")) }
        catch let e as URLError { throw AssistantError(e.localizedDescription) }
    }

    /// Nur Modelle mit `tools`-Unterstützung, nach Name sortiert (de).
    public func fetchToolCapableModels(apiKey: String) async throws -> [ModelInfo] {
        var req = URLRequest(url: URL(string: "\(Self.baseURL)/models")!, timeoutInterval: 10)
        req.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        let (data, status) = try await call(req)
        guard (200..<300).contains(status) else { throw AssistantError("HTTP \(status)") }
        struct Model: Decodable { var id: String; var name: String?; var supported_parameters: [String]? }
        struct Resp: Decodable { var data: [Model]? }
        let models = (try? JSONDecoder().decode(Resp.self, from: data))?.data ?? []
        return models.filter { $0.supported_parameters?.contains("tools") == true }
            .map { ModelInfo(id: $0.id, name: $0.name ?? $0.id) }
            .sorted { $0.name.compare($1.name, locale: Locale(identifier: "de")) == .orderedAscending }
    }

    public func send(apiKey: String, model: String, messages: [APIMessage], tools: [JSONValue]) async throws -> ChatChoice? {
        var body: [String: JSONValue] = [
            "model": .string(model),
            "messages": try JSONDecoder().decode(JSONValue.self, from: JSONEncoder().encode(messages)),
        ]
        if !tools.isEmpty { body["tools"] = .array(tools); body["tool_choice"] = .string("auto") }
        var req = URLRequest(url: URL(string: "\(Self.baseURL)/chat/completions")!, timeoutInterval: 30)
        req.httpMethod = "POST"
        req.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("https://ov.b65.ch", forHTTPHeaderField: "HTTP-Referer")
        req.httpBody = try JSONEncoder().encode(JSONValue.object(body))
        let (data, status) = try await call(req)
        guard (200..<300).contains(status) else {
            let msg = (try? JSONDecoder().decode(JSONValue.self, from: data))?["error"]?["message"]?.string
            throw AssistantError(msg ?? "HTTP \(status)")
        }
        struct Resp: Decodable { var choices: [ChatChoice]? }
        return (try? JSONDecoder().decode(Resp.self, from: data))?.choices?.first
    }
}
