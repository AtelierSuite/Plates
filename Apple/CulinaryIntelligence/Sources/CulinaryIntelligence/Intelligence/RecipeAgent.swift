import Foundation

/// A stateful, tool-using recipe agent for keyed writers (Claude and GPT 6.1 Sol). Instead of
/// running a fixed translate -> write -> parse -> line-by-line sort pipeline, the agent decides
/// when to inspect the pantry or library, resolve catalog icons, validate its own draft against
/// `DraftCheck` and readability rules, and submit a structured `Recipe` directly in the reader's
/// language. The same session stays alive for idea selection and follow-up revisions.
@MainActor
final class RecipeAgent {
    enum Result: Sendable {
        case recipe(Recipe)
        case ideas([RecipeIdea])
    }

    private let writer: any KeyedWriter
    private var messages: [AgentMessage] = []
    private(set) var thread: [AgentThreadItem] = []
    private var request = GenerationRequest()
    private var context = KitchenContext()
    private var sessionAllowsIdeas = false
    private var lastPreview: Recipe?

    /// Maximum model turns per user action so the agent never loops indefinitely on a cook's key.
    static let maxTurns = 6
    /// Response token budget per turn (thinking / reasoning allowance is added by each client).
    static let turnTokenLimit = 4000

    init(writer: any KeyedWriter) {
        self.writer = writer
    }

    /// True once this session has an active conversation that can handle follow-up revisions.
    var hasSession: Bool { !messages.isEmpty }

    /// Starts a fresh agent session for a cook's request. When `allowIdeas` is true, the agent
    /// may call `offer_ideas` for open-ended or goal-based requests instead of drafting immediately.
    func start(
        request: GenerationRequest,
        context: KitchenContext,
        allowIdeas: Bool,
        onProgress: (GenerationProgress) -> Void,
        onThread: ([AgentThreadItem]) -> Void = { _ in }
    ) async throws -> Result {
        self.request = request
        self.context = context
        self.sessionAllowsIdeas = allowIdeas
        self.messages = [.user(Self.initialPrompt(for: request, allowIdeas: allowIdeas))]
        self.thread = []
        self.lastPreview = nil
        let userText = request.trimmedDescription.isEmpty
            ? String(culinary: "Generate.Agent.User.AnyDish")
            : request.trimmedDescription
        append(.init(kind: .user(userText)), onThread: onThread)
        return try await loop(allowIdeas: allowIdeas, onProgress: onProgress, onThread: onThread)
    }

    /// Continues an existing session after the cook picks one of the offered ideas.
    func selectIdea(
        _ idea: RecipeIdea,
        onProgress: (GenerationProgress) -> Void,
        onThread: ([AgentThreadItem]) -> Void = { _ in }
    ) async throws -> Recipe {
        append(.init(kind: .user(idea.title)), onThread: onThread)
        let prompt = Self.text("Generate.Agent.SelectIdea", idea.title, idea.summary)
        messages.append(.user(prompt))
        let result = try await loop(allowIdeas: false, onProgress: onProgress, onThread: onThread)
        guard case let .recipe(recipe) = result else { throw CloudError.noResponse }
        return recipe
    }

    /// Continues the warm session to apply a cook's requested revision on the confirmation screen.
    func revise(
        _ feedback: String,
        onProgress: (GenerationProgress) -> Void,
        onThread: ([AgentThreadItem]) -> Void = { _ in }
    ) async throws -> Recipe {
        append(.init(kind: .user(feedback)), onThread: onThread)
        let prompt = Self.text("Generate.Agent.Revise", feedback)
        messages.append(.user(prompt))
        let result = try await loop(allowIdeas: false, onProgress: onProgress, onThread: onThread)
        guard case let .recipe(recipe) = result else { throw CloudError.noResponse }
        return recipe
    }

    // MARK: - Agent Loop

    private func loop(
        allowIdeas: Bool,
        onProgress: (GenerationProgress) -> Void,
        onThread: ([AgentThreadItem]) -> Void
    ) async throws -> Result {
        var progress = GenerationProgress()
        progress.stage = .write
        progress.status = String(culinary: "Generate.Agent.Status.Thinking")
        onProgress(progress)

        // Keep system, tools, and model fixed across turns so Opus 5.6 thinking signatures stay bound.
        let tools = sessionAllowsIdeas
            ? RecipeAgentTools.definitions
            : RecipeAgentTools.definitions.filter { $0.name != "offer_ideas" }
        let system = Self.systemInstructions(allowIdeas: sessionAllowsIdeas)

        var nudged = false
        for _ in 0..<Self.maxTurns {
            try Task.checkCancellation()
            let reply = try await writer.turn(
                .write,
                system: system,
                messages: messages,
                tools: tools,
                maximumTokens: Self.turnTokenLimit
            )
            messages.append(.assistant(text: reply.text, toolCalls: reply.toolCalls, thinking: reply.thinking))

            let prose = reply.text.trimmingCharacters(in: .whitespacesAndNewlines)
            if !prose.isEmpty {
                append(.init(kind: .assistant(prose)), onThread: onThread)
            }

            if reply.toolCalls.isEmpty {
                if let lastPreview {
                    append(.init(kind: .recipe(lastPreview)), onThread: onThread)
                    progress.isFinished = true
                    onProgress(progress)
                    return .recipe(lastPreview)
                }
                guard !nudged else { throw CloudError.noResponse }
                nudged = true
                messages.append(.user(allowIdeas
                    ? "Use submit_recipe to deliver the finished recipe, or offer_ideas to propose 3 to 5 dishes."
                    : "Use validate_recipe and then submit_recipe to deliver the finished recipe."))
                continue
            }

            var terminalOutcome: RecipeAgentTools.Outcome?
            for call in reply.toolCalls {
                try Task.checkCancellation()
                updateStatus(for: call.name, progress: &progress)
                onProgress(progress)

                let toolID = UUID()
                let title = Self.title(for: call.name)
                append(.init(id: toolID, kind: .tool(.init(name: call.name, title: title, status: .running))), onThread: onThread)

                let execution = RecipeAgentTools.execute(call, request: request, context: context)
                messages.append(.toolResult(
                    callID: call.id,
                    name: call.name,
                    content: execution.output,
                    isError: execution.isError
                ))

                updateTool(
                    id: toolID,
                    detail: execution.summary,
                    status: execution.isError ? .failed : .done,
                    onThread: onThread
                )

                if let preview = execution.preview {
                    lastPreview = preview
                    applyPreview(preview, to: &progress)
                    onProgress(progress)
                }
                if let outcome = execution.outcome {
                    terminalOutcome = outcome
                }
            }

            if let terminalOutcome {
                progress.isFinished = true
                onProgress(progress)
                switch terminalOutcome {
                case let .recipe(recipe):
                    append(.init(kind: .recipe(recipe)), onThread: onThread)
                    return .recipe(recipe)
                case let .ideas(ideas):
                    append(.init(kind: .ideas(ideas)), onThread: onThread)
                    return .ideas(ideas)
                }
            }
        }

        if let lastPreview {
            append(.init(kind: .recipe(lastPreview)), onThread: onThread)
            progress.isFinished = true
            onProgress(progress)
            return .recipe(lastPreview)
        }
        throw CloudError.noResponse
    }

    private func append(_ item: AgentThreadItem, onThread: ([AgentThreadItem]) -> Void) {
        thread.append(item)
        onThread(thread)
    }

    private func updateTool(
        id: UUID,
        detail: String,
        status: AgentThreadItem.ToolEvent.Status,
        onThread: ([AgentThreadItem]) -> Void
    ) {
        guard let index = thread.firstIndex(where: { $0.id == id }),
              case var .tool(event) = thread[index].kind else { return }
        event.detail = detail
        event.status = status
        thread[index].kind = .tool(event)
        onThread(thread)
    }

    private static func title(for toolName: String) -> String {
        switch toolName {
        case "read_pantry": String(culinary: "Generate.Agent.Status.Pantry")
        case "search_library": String(culinary: "Generate.Agent.Status.Library")
        case "lookup_icons": String(culinary: "Generate.Agent.Status.Icons")
        case "validate_recipe": String(culinary: "Generate.Agent.Status.Validate")
        case "offer_ideas": String(culinary: "Generate.Agent.Status.Ideas")
        case "submit_recipe": String(culinary: "Generate.Agent.Status.Submit")
        default: toolName
        }
    }

    // MARK: - Progress

    private func updateStatus(for toolName: String, progress: inout GenerationProgress) {
        switch toolName {
        case "read_pantry":
            progress.stage = .write
            progress.status = String(culinary: "Generate.Agent.Status.Pantry")
        case "search_library":
            progress.stage = .write
            progress.status = String(culinary: "Generate.Agent.Status.Library")
        case "lookup_icons":
            progress.stage = .shopping
            progress.status = String(culinary: "Generate.Agent.Status.Icons")
        case "validate_recipe":
            progress.stage = .shopping
            progress.status = String(culinary: "Generate.Agent.Status.Validate")
        case "offer_ideas":
            progress.stage = .write
            progress.status = String(culinary: "Generate.Agent.Status.Ideas")
        case "submit_recipe":
            progress.stage = .method
            progress.status = String(culinary: "Generate.Agent.Status.Submit")
        default:
            break
        }
    }

    private func applyPreview(_ recipe: Recipe, to progress: inout GenerationProgress) {
        progress.stage = .method
        progress.title = recipe.title
        progress.time = recipe.time
        progress.serves = recipe.serves
        let allIngredients = [recipe.ingredients.supermarket, recipe.ingredients.general, recipe.ingredients.optional]
            .compactMap { $0 }
            .flatMap { $0 }
        progress.ingredients = allIngredients.map { .init(name: $0.item, detail: $0.amount) }
        progress.ingredientCount = allIngredients.count
        progress.tools = recipe.tools.map { .init(name: $0.name, detail: $0.note ?? "") }
        progress.toolCount = recipe.tools.count
        progress.outline = recipe.steps.map(\.title)
        progress.stepCount = recipe.steps.count
        progress.problems = recipe.troubleshooting.map(\.problem)
        progress.troubleshootingCount = recipe.troubleshooting.count
    }

    // MARK: - Prompts

    private static func systemInstructions(allowIdeas: Bool) -> String {
        let languageRule = Measures.readsJapanese
            ? text("Generate.Agent.Language")
            : "Write the final recipe and ideas in plain English (US)."
        let unitRule = Measures.readsMetric
            ? "Use metric units (g, ml, cm, °C) and standard spoons (tbsp/tsp or 大さじ/小さじ). Use weights or counts for produce and solids, never cups or milliliters for chopped vegetables."
            : "Use US kitchen measures (tbsp, tsp, cup, oz, lb, °F) consistently, and use weights or counts for produce and meat."
        let branchRule = allowIdeas
            ? "If the cook named one specific dish that can be cooked, draft it directly. If the request is open-ended, describes goals ('something high protein', 'quick weeknight dinner'), or asks to cook from what they have without naming a dish, call read_pantry if helpful and call offer_ideas with 3 to 5 distinct options."
            : "Write the requested recipe directly; do not offer ideas."

        return [
            RecipeGenerator.english("Generate.Prompt.HouseStyle"),
            "You are Plates' recipe agent. Use the provided tools to inspect the cook's kitchen when relevant, resolve catalog icons with lookup_icons when unsure, validate your recipe with validate_recipe, fix any reported issues, and then call submit_recipe.",
            branchRule,
            languageRule,
            unitRule,
            "Make every recipe friendly to read and cook from on a phone: keep ingredient amounts short (move qualifiers or swaps to note), use 3 to 10 focused steps with 2 to 4 plain sentences per step and at most 3 timers per step, split heavy prep into logical steps, and keep ingredient names identical between the ingredient list and the steps.",
        ].joined(separator: "\n\n")
    }

    private static func initialPrompt(for request: GenerationRequest, allowIdeas: Bool) -> String {
        var lines: [String] = []
        let description = request.trimmedDescription
        if description.isEmpty {
            lines.append("The cook did not name a dish. Check their pantry if needed and suggest or write a recipe they can cook tonight.")
        } else {
            lines.append("Cook's request: \(description)")
        }
        if !request.ingredients.isEmpty {
            let names = request.ingredients.prefix(GenerationRequest.listLimit).map(IconCatalog.displayName)
            lines.append("Explicitly selected ingredients: \(names.joined(separator: ", "))")
        }
        if !request.tools.isEmpty {
            let names = request.tools.prefix(GenerationRequest.listLimit).map(IconCatalog.displayName)
            lines.append("Explicitly selected tools: \(names.joined(separator: ", "))")
        }
        if !allowIdeas {
            lines.append("Draft, validate with validate_recipe, and submit the recipe with submit_recipe.")
        }
        return lines.joined(separator: "\n")
    }

    private static func text(_ key: String.LocalizationValue, _ arguments: CVarArg...) -> String {
        let format = String(culinary: key)
        return arguments.isEmpty ? format : String(format: format, arguments: arguments)
    }
}
