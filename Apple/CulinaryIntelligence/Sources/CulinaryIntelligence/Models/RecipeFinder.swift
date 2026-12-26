import Foundation

/// What a recipe can be looked up by besides its ingredients. Each one is read in code from
/// the recipe itself, since the schema has no tags.
public nonisolated enum RecipeTag: String, CaseIterable, Sendable {
    case quick
    case tried
    case meatFree

    /// A recipe is quick when its time reads 30 minutes or less.
    public static let quickMinutes = 30
}

/// A recipe that carries some of the ingredients asked about, and the ones it asks for that
/// were not named.
public nonisolated struct RecipeMatch: Hashable, Sendable {
    public let id: String
    public let found: [String]
    public let missing: [String]

    public init(id: String, found: [String], missing: [String]) {
        self.id = id
        self.found = found
        self.missing = missing
    }
}

extension Recipe {
    /// Every ingredient the recipe needs, optional ones left out.
    public var neededIngredients: [Ingredient] {
        ingredientList(in: .ingredients)
    }

    public var allIngredients: [Ingredient] { ingredients.all }

    public var tags: [RecipeTag] {
        RecipeTag.allCases.filter(has)
    }

    public func has(_ tag: RecipeTag) -> Bool {
        switch tag {
        case .quick: minutes <= RecipeTag.quickMinutes
        case .tried: tried == true
        case .meatFree: !allIngredients.contains(where: Recipe.isMeat)
        }
    }

    /// Fish the catalog keeps among the preserved ingredients.
    private static let preservedFish = ["canned-tuna", "kamaboko", "katsuobushi"]
    private static let meatIcons: Set<String> = Set(
        IngredientCategory.meat.icons + IngredientCategory.seafood.icons + preservedFish
    )
    private static let meatNames: [String] = meatIcons.flatMap {
        [$0.replacingOccurrences(of: "-", with: " "), IconCatalog.displayName(for: $0)]
    }

    /// Whether a line is meat or fish, by its icon, or by a meat or fish name written in it when
    /// it has no icon, so a line written by hand such as "bacon lardons" still counts.
    static func isMeat(_ ingredient: Ingredient) -> Bool {
        if let icon = IconCatalog.iconName(for: ingredient.icon) { return meatIcons.contains(icon) }
        if let asset = IconCatalog.ingredient(named: ingredient.item) { return meatIcons.contains(asset) }
        return meatNames.contains { Step.mentions($0, in: ingredient.item) }
    }

    /// Whether the recipe lists an ingredient by a name a cook says. The name is matched to the
    /// catalog first, so "leeks" finds the leek icon whatever language the recipe is written in,
    /// and to the line as written when the catalog has no such name.
    public func carries(_ name: String) -> Bool {
        allIngredients.contains { Recipe.ingredient($0, isNamed: name) }
    }

    static func ingredient(_ ingredient: Ingredient, isNamed name: String) -> Bool {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return false }
        if let asset = IconCatalog.ingredient(named: name),
           IconCatalog.iconName(for: ingredient.icon) == asset {
            return true
        }
        return Step.mentions(name, in: ingredient.item)
    }

    /// The recipe as plain text, for passing to another app such as Messages or Notes.
    public var plainText: String {
        var lines = [title, "\(formattedTime) · " + String(format: String(culinary: "Recipe.Text.Serves"), serves), ""]
        lines.append(String(culinary: "Recipe.Text.Ingredients"))
        lines += neededIngredients.map { "- " + Recipe.line(for: $0) }
        if let optional = ingredients.optional, !optional.isEmpty {
            lines += ["", String(culinary: "Recipe.Text.Optional")]
            lines += optional.map { "- " + Recipe.line(for: $0) }
        }
        lines += ["", String(culinary: "Recipe.Text.Steps")]
        for (index, step) in steps.enumerated() {
            lines.append("\(index + 1). \(step.title)")
            lines += step.points.map { "   " + $0 }
        }
        return lines.joined(separator: "\n")
    }

    /// One ingredient line as a shopping list or a reader wants it: "Pork belly, 300 g".
    public static func line(for ingredient: Ingredient) -> String {
        let amount = ingredient.amount.trimmingCharacters(in: .whitespaces)
        return amount.isEmpty ? ingredient.item : "\(ingredient.item), \(amount)"
    }

    /// One step read aloud: its title, then its points.
    public func spokenStep(at index: Int) -> String? {
        guard steps.indices.contains(index) else { return nil }
        let step = steps[index]
        let heading = String(format: String(culinary: "Recipe.Text.StepOf"), index + 1, steps.count, step.title)
        return ([heading] + step.points).joined(separator: "\n")
    }
}

public enum RecipeFinder {
    /// The recipes that carry any of the named ingredients and every tag, the ones that carry the
    /// most first, then the ones that need the fewest others, then the quickest. With no names,
    /// every recipe with the tags is a match, quickest first.
    public static func matches(in recipes: [Recipe], having names: [String], tags: [RecipeTag] = []) -> [RecipeMatch] {
        let names = names.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        let tagged = recipes.filter { recipe in tags.allSatisfy(recipe.has) }
        let scored: [(recipe: Recipe, match: RecipeMatch)] = tagged.compactMap { recipe in
            let found = names.filter(recipe.carries)
            guard names.isEmpty || !found.isEmpty else { return nil }
            let missing = recipe.neededIngredients
                .filter { ingredient in !names.contains { Recipe.ingredient(ingredient, isNamed: $0) } }
                .map(\.item)
            return (recipe, RecipeMatch(id: recipe.id, found: found, missing: missing))
        }
        return scored.sorted { lhs, rhs in
            if lhs.match.found.count != rhs.match.found.count {
                return lhs.match.found.count > rhs.match.found.count
            }
            if lhs.match.missing.count != rhs.match.missing.count {
                return lhs.match.missing.count < rhs.match.missing.count
            }
            return lhs.recipe.minutes < rhs.recipe.minutes
        }
        .map(\.match)
    }
}
