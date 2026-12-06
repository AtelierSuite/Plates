import Foundation

/// One entry in the live agentic generation thread shown to the cook while a recipe is planned,
/// checked, drafted, and revised.
public struct AgentThreadItem: Identifiable, Equatable, Sendable {
    public struct ToolEvent: Equatable, Sendable {
        public enum Status: Equatable, Sendable {
            case running
            case done
            case failed
        }

        public let name: String
        public let title: String
        public var detail: String
        public var status: Status

        public init(name: String, title: String, detail: String = "", status: Status = .running) {
            self.name = name
            self.title = title
            self.detail = detail
            self.status = status
        }
    }

    public enum Kind: Equatable, Sendable {
        case user(String)
        case assistant(String)
        case tool(ToolEvent)
        case ideas([RecipeIdea])
        case recipe(Recipe)
        case error(String)
    }

    public let id: UUID
    public var kind: Kind

    public init(id: UUID = UUID(), kind: Kind) {
        self.id = id
        self.kind = kind
    }
}
