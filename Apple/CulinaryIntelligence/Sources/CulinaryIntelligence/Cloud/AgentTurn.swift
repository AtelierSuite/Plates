import Foundation

/// A tool offered to a keyed writer during an agentic turn. Its schema is kept as encoded JSON
/// Schema data so the definition stays Sendable across isolation boundaries.
nonisolated struct AgentToolDefinition: Sendable {
    let name: String
    let description: String
    let parameters: Data

    init(name: String, description: String, parameters: [String: Any]) {
        self.name = name
        self.description = description
        self.parameters = (try? JSONSerialization.data(withJSONObject: parameters)) ?? Data("{}".utf8)
    }

    var parametersObject: [String: Any] {
        (try? JSONSerialization.jsonObject(with: parameters) as? [String: Any]) ?? [:]
    }
}

/// One tool invocation returned by the model.
nonisolated struct AgentToolCall: Equatable, Sendable {
    let id: String
    let name: String
    /// Raw JSON object string of the arguments the model passed.
    let arguments: String

    /// The decoded arguments dictionary, or an empty dictionary if parsing fails.
    var argumentsObject: [String: Any] {
        guard let data = arguments.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else { return [:] }
        return object
    }
}

/// One thinking block returned by a model, kept verbatim for multi-turn tool use.
nonisolated enum AgentThinkingBlock: Equatable, Sendable {
    case thinking(text: String, signature: String)
    case redacted(data: String)
}

/// One turn in an agent conversation, shared across Claude and OpenAI clients.
nonisolated enum AgentMessage: Equatable, Sendable {
    case user(String)
    case assistant(text: String, toolCalls: [AgentToolCall], thinking: [AgentThinkingBlock] = [])
    case toolResult(callID: String, name: String, content: String, isError: Bool)
}

/// The model's response to one agent turn: any prose it wrote, any tools it asked to call, and
/// why the turn stopped.
nonisolated struct AgentReply: Equatable, Sendable {
    enum StopReason: Equatable, Sendable {
        case endTurn
        case toolUse
        case maxTokens
    }

    let text: String
    let toolCalls: [AgentToolCall]
    let stopReason: StopReason
    let thinking: [AgentThinkingBlock]

    init(
        text: String,
        toolCalls: [AgentToolCall],
        stopReason: StopReason,
        thinking: [AgentThinkingBlock] = []
    ) {
        self.text = text
        self.toolCalls = toolCalls
        self.stopReason = stopReason
        self.thinking = thinking
    }
}
