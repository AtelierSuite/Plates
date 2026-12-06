import Foundation

/// What the cook has in their kitchen and library, handed to the recipe agent so its tools can
/// look up pantry items and saved titles only when the request calls for them.
public struct KitchenContext: Equatable, Sendable {
    /// Ingredient catalog asset names currently in the cook's pantry.
    public var pantryIngredients: [String]
    /// Tool catalog asset names currently in the cook's kitchen.
    public var pantryTools: [String]
    /// Titles of recipes already saved in the cook's library.
    public var libraryTitles: [String]

    public init(
        pantryIngredients: [String] = [],
        pantryTools: [String] = [],
        libraryTitles: [String] = []
    ) {
        self.pantryIngredients = pantryIngredients
        self.pantryTools = pantryTools
        self.libraryTitles = libraryTitles
    }
}

/// Structured recipe payload passed to `validate_recipe` and `submit_recipe`.
nonisolated struct AgentRecipePayload: Decodable, Sendable {
    struct IngredientEntry: Decodable, Sendable {
        let item: String
        let section: String?
        let icon: String?
        let amount: String
        let note: String?
    }

    struct ToolEntry: Decodable, Sendable {
        let name: String
        let icon: String?
        let required: Bool?
        let note: String?
    }

    struct StepEntry: Decodable, Sendable {
        let title: String
        let points: [String]
    }

    struct TroubleshootingEntry: Decodable, Sendable {
        let problem: String
        let solution: String
    }

    let title: String
    let time: String
    let serves: String
    let ingredients: [IngredientEntry]
    let tools: [ToolEntry]
    let steps: [StepEntry]
    let troubleshooting: [TroubleshootingEntry]?
}

/// Ideas payload passed to `offer_ideas` when a request is open-ended or cannot be made as asked.
nonisolated struct AgentIdeasPayload: Decodable, Sendable {
    struct IdeaEntry: Decodable, Sendable {
        let title: String
        let summary: String
        let englishTitle: String?
        let englishSummary: String?
    }

    let ideas: [IdeaEntry]
}

/// Deterministic tools exposed to `RecipeAgent`: pantry and library lookup, catalog icon
/// resolution, recipe validation, offering ideas, and submitting the final recipe.
enum RecipeAgentTools {
    enum Outcome: Sendable {
        case recipe(Recipe)
        case ideas([RecipeIdea])
    }

    struct Execution: Sendable {
        let output: String
        let isError: Bool
        let summary: String
        let outcome: Outcome?
        let preview: Recipe?
    }

    static let definitions: [AgentToolDefinition] = [
        AgentToolDefinition(
            name: "read_pantry",
            description: "Read the ingredients and tools currently in the cook's kitchen pantry. Call this when the cook asks to use what they have or wants ideas based on their kitchen.",
            parameters: [
                "type": "object",
                "properties": [String: Any](),
                "required": [String](),
            ]
        ),
        AgentToolDefinition(
            name: "search_library",
            description: "Search the cook's saved recipe titles to avoid duplicates or see what dishes they already cook.",
            parameters: [
                "type": "object",
                "properties": [
                    "query": [
                        "type": "string",
                        "description": "Optional keyword to filter saved recipe titles. Leave empty to list recent titles.",
                    ],
                ],
                "required": [String](),
            ]
        ),
        AgentToolDefinition(
            name: "lookup_icons",
            description: "Look up exact catalog icon IDs for ingredient or tool names.",
            parameters: [
                "type": "object",
                "properties": [
                    "ingredients": [
                        "type": "array",
                        "items": ["type": "string"],
                        "description": "Ingredient names to resolve to catalog icon IDs.",
                    ],
                    "tools": [
                        "type": "array",
                        "items": ["type": "string"],
                        "description": "Tool names to resolve to catalog icon IDs.",
                    ],
                ],
                "required": [String](),
            ]
        ),
        AgentToolDefinition(
            name: "validate_recipe",
            description: "Check a candidate recipe for safety, consistency, step length, timer density, units, and catalog icons before submitting it. Always call this before submit_recipe.",
            parameters: recipeParameters
        ),
        AgentToolDefinition(
            name: "offer_ideas",
            description: "Offer 3 to 5 distinct dish ideas when the cook's request is open-ended, goal-based, or cannot be made with their listed ingredients.",
            parameters: [
                "type": "object",
                "properties": [
                    "ideas": [
                        "type": "array",
                        "items": [
                            "type": "object",
                            "properties": [
                                "title": ["type": "string", "description": "Dish name in the reader's language (2 to 5 words)."],
                                "summary": ["type": "string", "description": "One plain sentence saying what the dish is, its main ingredients, and about how long it takes."],
                                "englishTitle": ["type": "string", "description": "Dish name in English."],
                                "englishSummary": ["type": "string", "description": "One-sentence summary in English."],
                            ],
                            "required": ["title", "summary"],
                        ],
                    ],
                ],
                "required": ["ideas"],
            ]
        ),
        AgentToolDefinition(
            name: "submit_recipe",
            description: "Submit the final recipe in the reader's language after validate_recipe passes.",
            parameters: recipeParameters
        ),
    ]

    private static var recipeParameters: [String: Any] {
        [
            "type": "object",
            "properties": [
                "title": ["type": "string", "description": "Short dish title in the reader's language (2 to 5 words)."],
                "time": ["type": "string", "description": "Total time as a minute count, such as '35 min'."],
                "serves": ["type": "string", "description": "Serving count or range using 'to', such as '2' or '4 to 6'."],
                "ingredients": [
                    "type": "array",
                    "items": [
                        "type": "object",
                        "properties": [
                            "item": ["type": "string", "description": "Ingredient name without amount or prep."],
                            "section": [
                                "type": "string",
                                "enum": ["fresh", "pantry", "optional"],
                                "description": "Where it is bought: fresh, pantry, or optional.",
                            ],
                            "icon": ["type": "string", "description": "Catalog icon ID in lowercase kebab-case, such as 'spring-onion'."],
                            "amount": ["type": "string", "description": "Concise quantity only, such as '200 g', '2 tbsp', '2', or 'to taste'."],
                            "note": ["type": "string", "description": "Optional one-sentence buying or substitution note."],
                        ],
                        "required": ["item", "section", "amount"],
                    ],
                ],
                "tools": [
                    "type": "array",
                    "items": [
                        "type": "object",
                        "properties": [
                            "name": ["type": "string", "description": "Tool name on its own, without size."],
                            "icon": ["type": "string", "description": "Catalog tool icon ID in lowercase kebab-case, such as 'frying-pan' or 'wok'."],
                            "required": ["type": "boolean", "description": "True when the recipe cannot be cooked without it."],
                            "note": ["type": "string", "description": "Optional one-sentence note for size, purpose, or swap."],
                        ],
                        "required": ["name", "required"],
                    ],
                ],
                "steps": [
                    "type": "array",
                    "items": [
                        "type": "object",
                        "properties": [
                            "title": ["type": "string", "description": "Short imperative step title."],
                            "points": [
                                "type": "array",
                                "items": ["type": "string"],
                                "description": "2 to 4 plain sentences for this step, in order.",
                            ],
                        ],
                        "required": ["title", "points"],
                    ],
                ],
                "troubleshooting": [
                    "type": "array",
                    "items": [
                        "type": "object",
                        "properties": [
                            "problem": ["type": "string", "description": "Short symptom with no closing period."],
                            "solution": ["type": "string", "description": "One to three plain sentences that fix it."],
                        ],
                        "required": ["problem", "solution"],
                    ],
                ],
            ],
            "required": ["title", "time", "serves", "ingredients", "tools", "steps", "troubleshooting"],
        ]
    }

    /// Executes one tool call deterministically in Swift and returns JSON output for the model.
    static func execute(
        _ call: AgentToolCall,
        request: GenerationRequest,
        context: KitchenContext
    ) -> Execution {
        switch call.name {
        case "read_pantry":
            return readPantry(request: request, context: context)
        case "search_library":
            let query = (call.argumentsObject["query"] as? String) ?? ""
            return searchLibrary(query: query, context: context)
        case "lookup_icons":
            let ingredients = (call.argumentsObject["ingredients"] as? [String]) ?? []
            let tools = (call.argumentsObject["tools"] as? [String]) ?? []
            return lookupIcons(ingredients: ingredients, tools: tools)
        case "validate_recipe":
            return validateCall(call, request: request)
        case "offer_ideas":
            return offerIdeasCall(call)
        case "submit_recipe":
            return submitRecipeCall(call)
        default:
            return Execution(
                output: encodeJSON(["error": "Unknown tool: \(call.name)"]),
                isError: true,
                summary: call.name,
                outcome: nil,
                preview: nil
            )
        }
    }

    // MARK: - Tool Implementations

    private static func readPantry(request: GenerationRequest, context: KitchenContext) -> Execution {
        let ingredientIDs = request.ingredients.isEmpty ? context.pantryIngredients : request.ingredients
        let toolIDs = request.tools.isEmpty ? context.pantryTools : request.tools
        let ingredients = ingredientIDs.prefix(GenerationRequest.listLimit).map { asset in
            ["id": asset, "name": IconCatalog.displayName(for: asset)]
        }
        let tools = toolIDs.prefix(GenerationRequest.listLimit).map { asset in
            ["id": asset, "name": IconCatalog.displayName(for: asset)]
        }
        let summary = (ingredients.isEmpty && tools.isEmpty)
            ? String(culinary: "Generate.Agent.Summary.PantryEmpty")
            : String(format: String(culinary: "Generate.Agent.Summary.Pantry"), ingredients.count, tools.count)
        return Execution(
            output: encodeJSON([
                "ingredients": ingredients,
                "tools": tools,
                "empty": ingredients.isEmpty && tools.isEmpty,
            ]),
            isError: false,
            summary: summary,
            outcome: nil,
            preview: nil
        )
    }

    private static func searchLibrary(query: String, context: KitchenContext) -> Execution {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let matches: [String]
        if trimmed.isEmpty {
            matches = Array(context.libraryTitles.prefix(15))
        } else {
            matches = context.libraryTitles.filter { $0.localizedCaseInsensitiveContains(trimmed) }.prefix(15).map { $0 }
        }
        let summary = matches.isEmpty
            ? String(culinary: "Generate.Agent.Summary.LibraryEmpty")
            : String(format: String(culinary: "Generate.Agent.Summary.Library"), matches.count)
        return Execution(
            output: encodeJSON(["titles": matches, "totalCount": context.libraryTitles.count]),
            isError: false,
            summary: summary,
            outcome: nil,
            preview: nil
        )
    }

    private static func lookupIcons(ingredients: [String], tools: [String]) -> Execution {
        var resolvedIngredients: [String: String] = [:]
        for name in ingredients {
            let match = RecipeGenerator.namedIngredient(in: name) ?? IconCatalog.resolveIngredient("", itemName: name)
            resolvedIngredients[name] = match
        }
        var resolvedTools: [String: String] = [:]
        for name in tools {
            let match = IconCatalog.resolveTool("", itemName: name)
            resolvedTools[name] = match
        }
        let total = resolvedIngredients.count + resolvedTools.count
        let summary = String(format: String(culinary: "Generate.Agent.Summary.Icons"), total)
        return Execution(
            output: encodeJSON([
                "ingredients": resolvedIngredients,
                "tools": resolvedTools,
            ]),
            isError: false,
            summary: summary,
            outcome: nil,
            preview: nil
        )
    }

    private static func validateCall(_ call: AgentToolCall, request: GenerationRequest) -> Execution {
        guard let data = call.arguments.data(using: .utf8),
              let payload = try? JSONDecoder().decode(AgentRecipePayload.self, from: data)
        else {
            return Execution(
                output: encodeJSON(["ok": false, "issues": ["Invalid JSON payload for validate_recipe."]]),
                isError: true,
                summary: String(culinary: "Generate.Agent.Summary.Invalid"),
                outcome: nil,
                preview: nil
            )
        }
        let (issues, recipe) = validate(payload, request: request)
        let summary = issues.isEmpty
            ? String(culinary: "Generate.Agent.Summary.Valid")
            : String(format: String(culinary: "Generate.Agent.Summary.Issues"), issues.count)
        return Execution(
            output: encodeJSON(["ok": issues.isEmpty, "issues": issues]),
            isError: false,
            summary: summary,
            outcome: nil,
            preview: recipe
        )
    }

    private static func offerIdeasCall(_ call: AgentToolCall) -> Execution {
        guard let data = call.arguments.data(using: .utf8),
              let payload = try? JSONDecoder().decode(AgentIdeasPayload.self, from: data),
              payload.ideas.count >= 2
        else {
            return Execution(
                output: encodeJSON(["error": "offer_ideas requires at least 2 ideas with title and summary."]),
                isError: true,
                summary: String(culinary: "Generate.Agent.Summary.Invalid"),
                outcome: nil,
                preview: nil
            )
        }
        let ideas = payload.ideas.prefix(RecipeGenerator.ideaCount).enumerated().map { index, entry in
            RecipeIdea(
                id: index,
                title: entry.title.withoutLeakedSyntax,
                summary: entry.summary.withoutLeakedSyntax,
                englishTitle: (entry.englishTitle ?? entry.title).withoutLeakedSyntax,
                englishSummary: (entry.englishSummary ?? entry.summary).withoutLeakedSyntax
            )
        }
        let summary = String(format: String(culinary: "Generate.Agent.Summary.Ideas"), ideas.count)
        return Execution(
            output: encodeJSON(["offered": ideas.count]),
            isError: false,
            summary: summary,
            outcome: .ideas(ideas),
            preview: nil
        )
    }

    private static func submitRecipeCall(_ call: AgentToolCall) -> Execution {
        guard let data = call.arguments.data(using: .utf8),
              let payload = try? JSONDecoder().decode(AgentRecipePayload.self, from: data),
              !payload.ingredients.isEmpty,
              !payload.steps.isEmpty
        else {
            return Execution(
                output: encodeJSON(["error": "submit_recipe requires title, time, serves, ingredients, tools, and steps."]),
                isError: true,
                summary: String(culinary: "Generate.Agent.Summary.Invalid"),
                outcome: nil,
                preview: nil
            )
        }
        var recipe = makeRecipe(from: payload)
        recipe.dish = Dish.planned(for: recipe)
        return Execution(
            output: encodeJSON(["submitted": true, "id": recipe.id]),
            isError: false,
            summary: recipe.title,
            outcome: .recipe(recipe),
            preview: recipe
        )
    }

    // MARK: - Validation & Assembly

    /// Checks a candidate recipe for safety, readability, timers, and consistency.
    static func validate(_ payload: AgentRecipePayload, request: GenerationRequest) -> (issues: [String], recipe: Recipe) {
        let recipe = makeRecipe(from: payload)
        var issues: [String] = []

        if recipe.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            issues.append("Title is empty.")
        }
        if (Recipe.minutes(in: recipe.time) ?? 0) <= 0 {
            issues.append("Time must be a positive minute count such as '30 min'.")
        }
        if recipe.serves.isEmpty {
            issues.append("Serves must include a serving count such as '2' or '4'.")
        }
        if recipe.ingredients.isEmpty {
            issues.append("Ingredients list is empty.")
        }
        if !(3...10).contains(recipe.steps.count) {
            issues.append("Use 3 to 10 steps (currently \(recipe.steps.count)).")
        }
        if !(2...4).contains(recipe.troubleshooting.count) {
            issues.append("Include 2 to 4 troubleshooting entries (currently \(recipe.troubleshooting.count)).")
        }

        // Readability checks for Cooking Mode and IconTile cards.
        for (index, step) in recipe.steps.enumerated() {
            if step.points.isEmpty {
                issues.append("Step \(index + 1) ('\(step.title)') has no points.")
            } else if step.points.count > 5 {
                issues.append("Step \(index + 1) ('\(step.title)') has \(step.points.count) sentences; split it so each step has 2 to 4 sentences.")
            }
            if step.durations.count > 3 {
                issues.append("Step \(index + 1) ('\(step.title)') has \(step.durations.count) timers; split into shorter steps so each has at most 3 timers.")
            }
        }

        let allIngredients = [recipe.ingredients.supermarket, recipe.ingredients.general, recipe.ingredients.optional]
            .compactMap { $0 }
            .flatMap { $0 }
        for ingredient in allIngredients where ingredient.amount.count > 32 {
            issues.append("Amount for '\(ingredient.item)' is too long for a card ('\(ingredient.amount)'); keep amount concise and move extra detail to note.")
        }

        // Reuse DraftCheck safety checks on a WrittenRecipe representation.
        let written = WrittenRecipe(
            title: recipe.title,
            time: recipe.time,
            serves: recipe.serves,
            ingredients: allIngredients.map { "\($0.amount) \($0.item)" },
            tools: recipe.tools.map(\.name),
            steps: recipe.steps.map { $0.points.joined(separator: " ") },
            problems: recipe.troubleshooting.map { "\($0.problem). \($0.solution)" }
        )
        if !DraftCheck.ovenTemperaturesAreSane(in: written) {
            issues.append("An oven temperature is outside a normal home oven range.")
        }
        if !DraftCheck.stepTimesFit(written) {
            issues.append("Step durations add up to well over the stated total time ('\(recipe.time)').")
        }
        if DraftCheck.perServing(.salt, in: written) > DraftCheck.saltLimit {
            issues.append("Salt per serving exceeds a safe range; double-check the salt amount.")
        }
        if DraftCheck.perServing(.sugar, in: written) > DraftCheck.sugarLimit {
            issues.append("Sugar per serving is unusually high; double-check the sugar amount.")
        }
        if !request.trimmedDescription.isEmpty, !DraftCheck.listsStarch(of: request, in: written) {
            issues.append("The dish names a starch that is missing from the ingredients list.")
        }

        return (issues, recipe)
    }

    /// Converts an `AgentRecipePayload` into the app's `Recipe` model with normalized amounts,
    /// resolved catalog icons, and computed step icons.
    static func makeRecipe(from payload: AgentRecipePayload) -> Recipe {
        func mapIngredient(_ entry: AgentRecipePayload.IngredientEntry) -> Ingredient {
            let item = entry.item.withoutLeakedSyntax
            let guess = (entry.icon ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let asset = IconCatalog.resolveIngredient(guess, itemName: item)
            let rawAmount = entry.amount.withoutLeakedSyntax
            let amount = Measures.tidied(Measures.readsJapanese ? Measures.japanese(rawAmount) : rawAmount)
            let note = trimmed(entry.note?.withoutLeakedSyntax)
            return Ingredient(
                item: item,
                icon: IconCatalog.ingredientPath(for: asset),
                amount: amount,
                note: note
            )
        }

        var fresh: [Ingredient] = []
        var pantry: [Ingredient] = []
        var optional: [Ingredient] = []
        for entry in payload.ingredients {
            let mapped = mapIngredient(entry)
            switch entry.section?.lowercased() {
            case "pantry", "general": pantry.append(mapped)
            case "optional": optional.append(mapped)
            default: fresh.append(mapped)
            }
        }

        let sections = IngredientSections(
            supermarket: fresh.isEmpty ? nil : fresh,
            general: pantry.isEmpty ? nil : pantry,
            optional: optional.isEmpty ? nil : optional
        )

        var seenTools: Set<String> = []
        let tools: [Tool] = payload.tools.compactMap { entry in
            let name = entry.name.withoutLeakedSyntax
            guard !name.isEmpty, seenTools.insert(name.lowercased()).inserted else { return nil }
            let guess = (entry.icon ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let asset = IconCatalog.resolveTool(guess, itemName: name)
            return Tool(
                name: name,
                icon: IconCatalog.toolPath(for: asset),
                required: entry.required ?? true,
                note: trimmed(entry.note?.withoutLeakedSyntax)
            )
        }

        let allIngredients = fresh + pantry + optional
        let steps: [Step] = payload.steps.compactMap { entry in
            let title = entry.title.withoutLeakedSyntax
            let points = entry.points
                .map { $0.withoutLeakedSyntax }
                .filter { !$0.isEmpty }
            guard !title.isEmpty, !points.isEmpty else { return nil }
            return Step(
                title: title,
                icons: Step.icons(
                    forText: ([title] + points).joined(separator: " "),
                    ingredients: allIngredients,
                    tools: tools
                ),
                points: points
            )
        }

        let troubleshooting: [Troubleshooting] = (payload.troubleshooting ?? []).compactMap { entry in
            let problem = entry.problem.withoutLeakedSyntax
            let solution = entry.solution.withoutLeakedSyntax
            guard !problem.isEmpty, !solution.isEmpty else { return nil }
            return Troubleshooting(problem: problem, solution: solution)
        }

        let title = RecipeGenerator.titleCased(payload.title.withoutLeakedSyntax)
        let time = RecipeGenerator.time(from: payload.time).isEmpty
            ? payload.time.withoutLeakedSyntax
            : RecipeGenerator.time(from: payload.time)
        let serves = RecipeGenerator.serves(from: payload.serves).isEmpty
            ? payload.serves.withoutLeakedSyntax
            : RecipeGenerator.serves(from: payload.serves)

        return Recipe(
            id: Recipe.makeID(from: title),
            title: title,
            time: time,
            serves: serves,
            tried: nil,
            ingredients: sections,
            tools: tools,
            steps: steps,
            troubleshooting: troubleshooting
        )
    }

    private static func trimmed(_ text: String?) -> String? {
        guard let value = text?.trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty else { return nil }
        return value
    }

    private static func encodeJSON(_ object: [String: Any]) -> String {
        guard let data = try? JSONSerialization.data(withJSONObject: object),
              let string = String(data: data, encoding: .utf8)
        else { return "{}" }
        return string
    }
}
