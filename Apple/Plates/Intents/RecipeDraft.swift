import AppIntents
import CulinaryIntelligence
import Foundation

/// A recipe Siri writes from what the cook says, such as one read out from a card or dictated
/// from memory, before it is saved to the library.
@available(iOS 27.3, *)
@AppEntity(.generable)
struct RecipeDraft {
    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Intent.Draft.Type")
    static let defaultQuery = RecipeDraftQuery()

    var id = UUID()

    @Property(title: "Intent.Recipe.Name", description: "Intent.Draft.Name.Description")
    var title: String

    @Property(title: "Intent.Recipe.Minutes", description: "Intent.Draft.Minutes.Description")
    var minutes: Int

    @Property(title: "Intent.Recipe.Serves", description: "Intent.Draft.Serves.Description")
    var serves: Int

    @Property(title: "Intent.Recipe.Ingredients", description: "Intent.Draft.Ingredients.Description")
    var ingredients: [String]

    @Property(title: "Intent.Draft.Steps", description: "Intent.Draft.Steps.Description")
    var steps: [String]

    init() {
        title = ""
        minutes = 30
        serves = 2
        ingredients = []
        steps = []
    }

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(title)")
    }

    /// The draft in the site's schema. An ingredient written "pork belly: 300 g" is split at
    /// the last colon, and each is given the catalog's icon when its name is one the catalog has.
    /// A step written "Fry the rice: stir it in" is split at the first colon into its title and
    /// its text, and one with no title is numbered, so no step is left without text.
    var recipe: Recipe {
        let ingredients = ingredients.map { line -> Ingredient in
            let parts = line.split(whereSeparator: Self.isColon)
            let item = (parts.count > 1 ? parts.dropLast().joined(separator: ":") : line)
                .trimmingCharacters(in: .whitespaces)
            let amount = parts.count > 1 ? String(parts.last ?? "").trimmingCharacters(in: .whitespaces) : ""
            let icon = IconCatalog.ingredient(named: item).map(IconCatalog.ingredientPath(for:)) ?? ""
            return Ingredient(item: item, icon: icon, amount: amount)
        }
        return Recipe(
            id: "",
            title: title,
            time: "\(minutes) min",
            serves: String(serves),
            ingredients: IngredientSections(supermarket: ingredients.isEmpty ? nil : ingredients),
            tools: [],
            steps: steps.enumerated().map { Self.step($1, number: $0 + 1) },
            troubleshooting: []
        )
    }

    private static func isColon(_ character: Character) -> Bool {
        character == ":" || character == "："
    }

    private static func step(_ line: String, number: Int) -> Step {
        let line = line.trimmingCharacters(in: .whitespaces)
        if let colon = line.firstIndex(where: isColon) {
            let title = line[..<colon].trimmingCharacters(in: .whitespaces)
            let text = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
            if !title.isEmpty, !text.isEmpty { return Step(title: title, points: [text]) }
        }
        let title = String(format: String(localized: "Intent.Draft.StepTitle"), number)
        return Step(title: title, points: [line])
    }
}

@available(iOS 27.3, *)
nonisolated struct RecipeDraftQuery: EntityQuery {
    func entities(for identifiers: [UUID]) async throws -> [RecipeDraft] { [] }
}

/// Saves a recipe Siri wrote from the cook's words to the library.
@available(iOS 27.3, *)
@AppIntent(.tool)
struct SaveRecipeDraftIntent: AppIntent {
    static let title: LocalizedStringResource = "Intent.Draft.Title"
    static let description = IntentDescription("Intent.Draft.Description", categoryName: "Intent.Category.Recipes")
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

    @Parameter(title: "Intent.Draft.Type", description: "Intent.Draft.Recipe.Description")
    var draft: RecipeDraft

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<RecipeEntity> & ProvidesDialog {
        let store = RecipeStore.shared
        guard !draft.title.trimmingCharacters(in: .whitespaces).isEmpty else { throw PlatesIntentError.untitledDraft }
        let prompt = String(format: String(localized: "Intent.Draft.Confirm"), draft.title)
        try await requestConfirmation(actionName: .add, dialog: IntentDialog(stringLiteral: prompt))
        guard let saved = store.create(draft.recipe) else { throw PlatesIntentError.saveFailed }
        let text = String(format: String(localized: "Intent.Import.Done"), saved.title)
        return .result(
            value: RecipeEntity(recipe: saved, in: store.directory),
            dialog: IntentDialog(stringLiteral: text)
        )
    }
}
