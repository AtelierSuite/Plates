import AppIntents
import CulinaryIntelligence
import EventKit
import Foundation
import UniformTypeIdentifiers

nonisolated enum RecipeTagOption: String, AppEnum {
    case quick
    case tried
    case meatFree

    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Intent.Tag.Type")
    static let caseDisplayRepresentations: [RecipeTagOption: DisplayRepresentation] = [
        .quick: DisplayRepresentation(title: "Intent.Tag.Quick"),
        .tried: DisplayRepresentation(title: "Intent.Tag.Tried"),
        .meatFree: DisplayRepresentation(title: "Intent.Tag.MeatFree"),
    ]

    init(_ tag: RecipeTag) {
        switch tag {
        case .quick: self = .quick
        case .tried: self = .tried
        case .meatFree: self = .meatFree
        }
    }

    var tag: RecipeTag {
        switch self {
        case .quick: .quick
        case .tried: .tried
        case .meatFree: .meatFree
        }
    }

    var name: String {
        switch self {
        case .quick: String(localized: "Intent.Tag.Quick")
        case .tried: String(localized: "Intent.Tag.Tried")
        case .meatFree: String(localized: "Intent.Tag.MeatFree")
        }
    }
}

nonisolated enum StepPosition: String, AppEnum {
    case current
    case next
    case previous
    case first

    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Intent.Step.Position.Type")
    static let caseDisplayRepresentations: [StepPosition: DisplayRepresentation] = [
        .current: DisplayRepresentation(title: "Intent.Step.Position.Current"),
        .next: DisplayRepresentation(title: "Intent.Step.Position.Next"),
        .previous: DisplayRepresentation(title: "Intent.Step.Position.Previous"),
        .first: DisplayRepresentation(title: "Intent.Step.Position.First"),
    ]
}

nonisolated enum PlatesIntentError: Error, CustomLocalizedStringResourceConvertible {
    case recipeMissing
    case noSteps
    case remindersDenied
    case noReminderList
    case noListNamed
    case unreadableFile
    case unreadableServings
    case screenCovered
    case untitledDraft
    case saveFailed

    var localizedStringResource: LocalizedStringResource {
        switch self {
        case .recipeMissing: "Intent.Error.RecipeMissing"
        case .noSteps: "Intent.Error.NoSteps"
        case .remindersDenied: "Intent.Error.RemindersDenied"
        case .noReminderList: "Intent.Error.NoReminderList"
        case .noListNamed: "Intent.Error.NoListNamed"
        case .unreadableFile: "Intent.Error.UnreadableFile"
        case .unreadableServings: "Intent.Error.UnreadableServings"
        case .screenCovered: "Intent.Error.ScreenCovered"
        case .untitledDraft: "Intent.Error.UntitledDraft"
        case .saveFailed: "Intent.Error.SaveFailed"
        }
    }
}

@MainActor
private func entity(for recipe: Recipe) -> RecipeEntity {
    RecipeEntity(recipe: recipe, in: RecipeStore.shared.directory)
}

private func formatted(_ key: String.LocalizationValue, _ arguments: CVarArg...) -> String {
    String(format: String(localized: key), arguments: arguments)
}

private func listed(_ items: [String]) -> String {
    items.joined(separator: String(localized: "Intent.Recipe.ListSeparator"))
}

/// Finds recipes by the ingredients in them, by a tag, or by what is in the cook's inventory.
struct FindRecipesIntent: AppIntent {
    static let title: LocalizedStringResource = "Intent.Find.Title"
    static let description = IntentDescription("Intent.Find.Description", categoryName: "Intent.Category.Recipes")
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

    @Parameter(title: "Intent.Find.Ingredients", description: "Intent.Find.Ingredients.Description")
    var ingredients: [String]?

    @Parameter(title: "Intent.Find.Tag", description: "Intent.Find.Tag.Description")
    var tag: RecipeTagOption?

    @Parameter(title: "Intent.Find.Inventory", description: "Intent.Find.Inventory.Description", default: false)
    var usesInventory: Bool

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<[RecipeEntity]> & ProvidesDialog {
        let store = RecipeStore.shared
        var names = ingredients ?? []
        if usesInventory {
            let pantry = Pantry.ingredients
            guard !pantry.isEmpty || !names.isEmpty else {
                return .result(value: [], dialog: IntentDialog(stringLiteral: String(localized: "Intent.Find.EmptyInventory")))
            }
            names += pantry.map(IconCatalog.displayName(for:))
        }
        let matches = RecipeFinder.matches(in: store.recipes, having: names, tags: tag.map { [$0.tag] } ?? [])
            .prefix(10)
        let found = matches.compactMap { match in store.recipes.first { $0.id == match.id } }
        guard let best = matches.first, let first = found.first else {
            return .result(value: [], dialog: IntentDialog(stringLiteral: String(localized: "Intent.Find.None")))
        }
        var text = formatted("Intent.Find.Found", found.count, listed(found.map(\.title)))
        if !names.isEmpty, !best.missing.isEmpty {
            text += "\n" + formatted("Intent.Find.Missing", first.title, listed(best.missing))
        }
        return .result(value: found.map(entity(for:)), dialog: IntentDialog(stringLiteral: text))
    }
}

/// Opens a recipe on screen.
struct OpenRecipeIntent: OpenIntent {
    static let title: LocalizedStringResource = "Intent.Open.Title"
    static let description = IntentDescription("Intent.Open.Description", categoryName: "Intent.Category.Recipes")
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication
    static let supportedModes: IntentModes = .foreground

    @Parameter(title: "Intent.Recipe.Type", description: "Intent.Open.Recipe.Description")
    var target: RecipeEntity

    @MainActor
    func perform() async throws -> some IntentResult {
        guard !IntentRouter.shared.isCovered else { throw PlatesIntentError.screenCovered }
        IntentRouter.shared.recipeID = target.id
        return .result()
    }
}

/// Reads one step aloud, for cooking with busy hands. With no recipe named, it reads from the
/// recipe open in cooking mode.
struct ReadStepIntent: AppIntent {
    static let title: LocalizedStringResource = "Intent.Step.Title"
    static let description = IntentDescription("Intent.Step.Description", categoryName: "Intent.Category.Cooking")
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

    @Parameter(title: "Intent.Recipe.Type", description: "Intent.Step.Recipe.Description")
    var recipe: RecipeEntity?

    @Parameter(title: "Intent.Step.Position", description: "Intent.Step.Position.Description", default: .next)
    var position: StepPosition

    @Parameter(title: "Intent.Step.Number", description: "Intent.Step.Number.Description", inclusiveRange: (1, 100))
    var number: Int?

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let router = IntentRouter.shared
        let id = recipe?.id ?? router.cooking?.recipeID
        guard let id, let cooked = RecipeStore.shared.recipes.first(where: { $0.id == id }) else {
            throw $recipe.needsValueError()
        }
        guard !cooked.steps.isEmpty else { throw PlatesIntentError.noSteps }
        let current = router.currentStep(for: id)
        var index: Int
        if let number {
            index = number - 1
        } else {
            switch position {
            case .current: index = current ?? 0
            case .next: index = current.map { $0 + 1 } ?? 0
            case .previous: index = (current ?? 1) - 1
            case .first: index = 0
            }
        }
        index = max(index, 0)
        guard index < cooked.steps.count else {
            let text = formatted("Intent.Step.PastEnd", cooked.title)
            return .result(value: text, dialog: IntentDialog(stringLiteral: text))
        }
        router.didRead(step: index, of: id)
        var text = cooked.spokenStep(at: index) ?? ""
        if index == cooked.steps.count - 1 {
            text += "\n" + String(localized: "Intent.Step.Last")
        }
        return .result(value: text, dialog: IntentDialog(stringLiteral: text))
    }
}

/// Lists a recipe's ingredients, all of them or only what the inventory is missing, written up
/// or down to a serving count when one is given.
struct GetIngredientsIntent: AppIntent {
    static let title: LocalizedStringResource = "Intent.Ingredients.Title"
    static let description = IntentDescription("Intent.Ingredients.Description", categoryName: "Intent.Category.Recipes")
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

    @Parameter(title: "Intent.Recipe.Type", description: "Intent.Ingredients.Recipe.Description")
    var recipe: RecipeEntity

    @Parameter(title: "Intent.Ingredients.OnlyMissing", description: "Intent.Ingredients.OnlyMissing.Description", default: false)
    var onlyMissing: Bool

    @Parameter(title: "Intent.Ingredients.Servings", description: "Intent.Ingredients.Servings.Description", inclusiveRange: (1, 100))
    var servings: Int?

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<[String]> & ProvidesDialog {
        var found = try PlatesIntents.recipe(for: recipe)
        if let servings {
            try PlatesIntents.scale(&found, to: servings)
        }
        let lines = PlatesIntents.lines(of: found, onlyMissing: onlyMissing)
        let text: String
        if lines.isEmpty {
            text = String(localized: "Intent.Ingredients.NoneMissing")
        } else {
            text = formatted(onlyMissing ? "Intent.Ingredients.Missing" : "Intent.Ingredients.All", found.title, listed(lines))
        }
        return .result(value: lines, dialog: IntentDialog(stringLiteral: text))
    }
}

/// Adds a recipe's ingredients to a list in Reminders, by default only the ones the inventory
/// does not hold.
struct AddToRemindersIntent: AppIntent {
    static let title: LocalizedStringResource = "Intent.Reminders.Title"
    static let description = IntentDescription("Intent.Reminders.Description", categoryName: "Intent.Category.Shopping")
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

    @Parameter(title: "Intent.Recipe.Type", description: "Intent.Reminders.Recipe.Description")
    var recipe: RecipeEntity

    @Parameter(title: "Intent.Ingredients.OnlyMissing", description: "Intent.Ingredients.OnlyMissing.Description", default: true)
    var onlyMissing: Bool

    @Parameter(title: "Intent.Reminders.List", description: "Intent.Reminders.List.Description")
    var listName: String?

    @Parameter(title: "Intent.Ingredients.Servings", description: "Intent.Reminders.Servings.Description", inclusiveRange: (1, 100))
    var servings: Int?

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<[String]> & ProvidesDialog {
        var found = try PlatesIntents.recipe(for: recipe)
        if let servings {
            try PlatesIntents.scale(&found, to: servings)
        }
        let ingredients = PlatesIntents.ingredients(of: found, onlyMissing: onlyMissing)
        guard !ingredients.isEmpty else {
            return .result(value: [], dialog: IntentDialog(stringLiteral: String(localized: "Intent.Ingredients.NoneMissing")))
        }
        let events = EKEventStore()
        guard try await events.requestFullAccessToReminders() else { throw PlatesIntentError.remindersDenied }
        let list: EKCalendar
        if let name = listName?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty {
            let named = events.calendars(for: .reminder).first { $0.title.localizedCaseInsensitiveCompare(name) == .orderedSame }
            guard let named else { throw PlatesIntentError.noListNamed }
            list = named
        } else {
            guard let fallback = events.defaultCalendarForNewReminders() else { throw PlatesIntentError.noReminderList }
            list = fallback
        }
        var onList = await PlatesIntents.openItems(in: list, of: events)
        let lines = ingredients
            .filter { onList.insert($0.item.trimmingCharacters(in: .whitespaces).lowercased()).inserted }
            .map(Recipe.line(for:))
        guard !lines.isEmpty else {
            let text = formatted("Intent.Reminders.AllListed", found.title, list.title)
            return .result(value: [], dialog: IntentDialog(stringLiteral: text))
        }
        for line in lines {
            let reminder = EKReminder(eventStore: events)
            reminder.title = line
            reminder.notes = found.title
            reminder.calendar = list
            try events.save(reminder, commit: false)
        }
        try events.commit()
        let text = formatted("Intent.Reminders.Added", list.title, found.title, listed(lines))
        return .result(value: lines, dialog: IntentDialog(stringLiteral: text))
    }
}

/// Starts a new recipe for a dish: the recipe writer when recipes are generated, or a blank
/// recipe under that title when they are written by hand.
struct NewRecipeIntent: AppIntent {
    static let title: LocalizedStringResource = "Intent.New.Title"
    static let description = IntentDescription("Intent.New.Description", categoryName: "Intent.Category.Recipes")
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication
    static let supportedModes: IntentModes = .foreground

    @Parameter(title: "Intent.New.Dish", description: "Intent.New.Dish.Description")
    var dish: String

    @MainActor
    func perform() async throws -> some IntentResult {
        guard !IntentRouter.shared.isCovered else { throw PlatesIntentError.screenCovered }
        IntentRouter.shared.newDish = dish
        return .result()
    }
}

/// Adds a recipe file in the app's own format, such as one shared from Plates on another device.
struct ImportRecipeIntent: AppIntent {
    static let title: LocalizedStringResource = "Intent.Import.Title"
    static let description = IntentDescription("Intent.Import.Description", categoryName: "Intent.Category.Recipes")
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

    @Parameter(title: "Intent.Import.File", description: "Intent.Import.File.Description", supportedContentTypes: [.json, .data])
    var file: IntentFile

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<RecipeEntity> & ProvidesDialog {
        let data = try await file.data(contentType: .data)
        guard let read = try? JSONDecoder().decode(Recipe.self, from: data) else {
            throw PlatesIntentError.unreadableFile
        }
        let store = RecipeStore.shared
        guard let saved = store.create(store.asRead(read)) else { throw PlatesIntentError.saveFailed }
        let text = formatted("Intent.Import.Done", saved.title)
        return .result(value: entity(for: saved), dialog: IntentDialog(stringLiteral: text))
    }
}

/// Writes a recipe up or down to a serving count, every amount with it, and saves it.
struct ScaleRecipeIntent: AppIntent {
    static let title: LocalizedStringResource = "Intent.Scale.Title"
    static let description = IntentDescription("Intent.Scale.Description", categoryName: "Intent.Category.Recipes")
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

    @Parameter(title: "Intent.Recipe.Type", description: "Intent.Scale.Recipe.Description")
    var recipe: RecipeEntity

    @Parameter(title: "Intent.Scale.Servings", description: "Intent.Scale.Servings.Description", inclusiveRange: (1, 100))
    var servings: Int

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<RecipeEntity> & ProvidesDialog {
        var found = try PlatesIntents.recipe(for: recipe)
        let prompt = formatted("Intent.Scale.Confirm", found.title, found.serves, servings)
        guard Recipe.servings(in: found.serves) != nil else { throw PlatesIntentError.unreadableServings }
        try await requestConfirmation(actionName: .set, dialog: IntentDialog(stringLiteral: prompt))
        try PlatesIntents.scale(&found, to: servings)
        found.resizePans(to: String(servings))
        found.serves = String(servings)
        guard RecipeStore.shared.save(found) else { throw PlatesIntentError.saveFailed }
        let text = formatted("Intent.Scale.Done", found.title, servings)
        return .result(value: entity(for: found), dialog: IntentDialog(stringLiteral: text))
    }
}

/// What the intents share. Named so the intents' own parameters, such as `recipe`, do not hide
/// the helpers.
@MainActor
enum PlatesIntents {
    static func recipe(for entity: RecipeEntity) throws -> Recipe {
        guard let recipe = RecipeStore.shared.recipes.first(where: { $0.id == entity.id }) else {
            throw PlatesIntentError.recipeMissing
        }
        return recipe
    }

    /// Writes every amount up or down to a serving count. A recipe whose count cannot be read
    /// is refused rather than given amounts that do not match what it says it serves.
    static func scale(_ recipe: inout Recipe, to servings: Int) throws {
        guard let before = Recipe.servings(in: recipe.serves) else { throw PlatesIntentError.unreadableServings }
        recipe.scaleAmounts(by: Double(servings) / before)
    }

    static func ingredients(of recipe: Recipe, onlyMissing: Bool) -> [Ingredient] {
        onlyMissing
            ? ShoppingList(recipe: recipe, in: .ingredients, inventoryIngredients: Pantry.ingredients, inventoryTools: Pantry.tools).ingredients
            : recipe.neededIngredients
    }

    static func lines(of recipe: Recipe, onlyMissing: Bool) -> [String] {
        ingredients(of: recipe, onlyMissing: onlyMissing).map(Recipe.line(for:))
    }

    /// The items not yet ticked off in a Reminders list, lowercased and without the amount that
    /// follows the comma, so an ingredient already on the list for another recipe is not added
    /// twice.
    static func openItems(in list: EKCalendar, of events: EKEventStore) async -> Set<String> {
        let predicate = events.predicateForIncompleteReminders(withDueDateStarting: nil, ending: nil, calendars: [list])
        let titles = await withCheckedContinuation { continuation in
            events.fetchReminders(matching: predicate) { reminders in
                continuation.resume(returning: (reminders ?? []).compactMap(\.title))
            }
        }
        return Set(titles.map { title in
            let item = title.split(separator: ",", maxSplits: 1).first.map(String.init) ?? title
            return item.trimmingCharacters(in: .whitespaces).lowercased()
        })
    }
}

@available(iOS 27.3, *) extension FindRecipesIntent: ToolIntent {}
@available(iOS 27.3, *) extension OpenRecipeIntent: ToolIntent {}
@available(iOS 27.3, *) extension ReadStepIntent: ToolIntent {}
@available(iOS 27.3, *) extension GetIngredientsIntent: ToolIntent {}
@available(iOS 27.3, *) extension AddToRemindersIntent: ToolIntent {}
@available(iOS 27.3, *) extension NewRecipeIntent: ToolIntent {}
@available(iOS 27.3, *) extension ScaleRecipeIntent: ToolIntent {}
