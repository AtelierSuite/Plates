import AppIntents
import CoreSpotlight
import CulinaryIntelligence
import CoreTransferable
import UniformTypeIdentifiers

/// A recipe as Siri, Spotlight, and Shortcuts see it. It carries what a question about cooking
/// needs, such as the ingredients and the time, and the recipe as text and as its file, so it
/// can be passed to another app.
struct RecipeEntity: IndexedEntity {
    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Intent.Recipe.Type")
    static let defaultQuery = RecipeQuery()
    /// The activity a recipe on screen is shown under, so Siri knows which recipe "this" is.
    static let activityType = "com.tsubuzaki.Plates.Recipe"

    let id: String

    @Property(title: "Intent.Recipe.Name")
    var title: String

    @Property(title: "Intent.Recipe.Ingredients")
    var ingredients: [String]

    @Property(title: "Intent.Recipe.Minutes")
    var minutes: Int?

    @Property(title: "Intent.Recipe.Serves")
    var serves: String

    @Property(title: "Intent.Recipe.Tried")
    var tried: Bool

    @Property(title: "Intent.Recipe.StepCount")
    var stepCount: Int

    let tags: [String]
    let text: String
    let file: Data
    let drawing: URL?

    @MainActor
    init(recipe: Recipe, in directory: URL?) {
        id = recipe.id
        tags = recipe.tags.map { RecipeTagOption($0).name }
        text = recipe.plainText
        file = recipe.fileContents()
        let drawing = directory?.appending(path: "\(recipe.id).png", directoryHint: .notDirectory)
        self.drawing = drawing.flatMap { FileManager.default.fileExists(atPath: $0.path(percentEncoded: false)) ? $0 : nil }
        title = recipe.title
        ingredients = recipe.allIngredients.map(\.item)
        minutes = Recipe.minutes(in: recipe.time)
        serves = recipe.serves
        tried = recipe.tried == true
        stepCount = recipe.steps.count
    }

    var displayRepresentation: DisplayRepresentation {
        let subtitle = [minutes.map { Duration.seconds($0 * 60).formatted(.units(allowed: [.hours, .minutes], width: .abbreviated)) }, serves.isEmpty ? nil : serves]
            .compactMap(\.self)
            .joined(separator: String(localized: "Intent.Recipe.SubtitleSeparator"))
        return DisplayRepresentation(
            title: "\(title)",
            subtitle: "\(subtitle)",
            image: drawing.map { DisplayRepresentation.Image(url: $0) } ?? DisplayRepresentation.Image(systemName: "fork.knife")
        )
    }

    /// The ingredients and tags go into the index as text, so a question such as "what can I
    /// make with leeks and chicken" finds the recipe by what is in it.
    var attributeSet: CSSearchableItemAttributeSet {
        let set = defaultAttributeSet
        set.title = title
        set.displayName = title
        set.contentDescription = ingredients.joined(separator: String(localized: "Intent.Recipe.ListSeparator"))
        set.keywords = ingredients + tags
        if let minutes { set.duration = NSNumber(value: minutes * 60) }
        if let drawing { set.thumbnailURL = drawing }
        return set
    }
}

extension RecipeEntity: Transferable {
    static var transferRepresentation: some TransferRepresentation {
        ProxyRepresentation(exporting: \.text)
        DataRepresentation(exportedContentType: .json) { $0.file }
            .suggestedFileName { "\($0.id).json" }
    }
}

/// Finds recipes for Siri and Shortcuts by name or by an ingredient in them.
nonisolated struct RecipeQuery: EntityStringQuery {
    @MainActor
    func entities(for identifiers: [RecipeEntity.ID]) async throws -> [RecipeEntity] {
        let store = RecipeStore.shared
        return identifiers.compactMap { id in
            store.recipes.first { $0.id == id }.map { RecipeEntity(recipe: $0, in: store.directory) }
        }
    }

    @MainActor
    func entities(matching string: String) async throws -> [RecipeEntity] {
        let store = RecipeStore.shared
        let text = string.trimmingCharacters(in: .whitespacesAndNewlines)
        let named = store.recipes.filter { $0.title.localizedCaseInsensitiveContains(text) }
        let carrying = store.recipes.filter { !named.contains($0) && $0.carries(text) }
        return (named + carrying).map { RecipeEntity(recipe: $0, in: store.directory) }
    }

    @MainActor
    func suggestedEntities() async throws -> [RecipeEntity] {
        let store = RecipeStore.shared
        return store.recipes.map { RecipeEntity(recipe: $0, in: store.directory) }
    }
}

/// Keeps the Spotlight index in step with the folder. Saves come in bursts, as when every
/// recipe's dish is decided after a load, so it waits for them to settle and then writes only
/// the recipes that changed. The first write of a launch, and a new folder, write them all.
@MainActor
enum RecipeIndex {
    private static var pending: Task<Void, Never>?
    private static var writing: Task<Void, Never>?
    private static var indexed: [String: Recipe] = [:]
    private static var indexedDirectory: URL?
    private static var hasWrittenAll = false

    static func update(_ recipes: [Recipe], in directory: URL?) {
        pending?.cancel()
        pending = Task {
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            await writing?.value
            guard !Task.isCancelled else { return }
            writing = Task { await write(recipes, in: directory) }
        }
    }

    private static func write(_ recipes: [Recipe], in directory: URL?) async {
        let index = CSSearchableIndex.default()
        let current = Dictionary(recipes.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        if !hasWrittenAll || directory != indexedDirectory {
            try? await index.deleteAppEntities(ofType: RecipeEntity.self)
            try? await index.indexAppEntities(recipes.map { RecipeEntity(recipe: $0, in: directory) })
        } else {
            let removed = indexed.keys.filter { current[$0] == nil }
            let changed = recipes.filter { indexed[$0.id] != $0 }
            if !removed.isEmpty {
                try? await index.deleteAppEntities(identifiedBy: Array(removed), ofType: RecipeEntity.self)
            }
            if !changed.isEmpty {
                try? await index.indexAppEntities(changed.map { RecipeEntity(recipe: $0, in: directory) })
            }
        }
        indexed = current
        indexedDirectory = directory
        hasWrittenAll = true
    }
}
