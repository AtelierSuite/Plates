import Foundation

/// Which of a recipe's four card lists something sits in, so an edit knows where to write back.
public nonisolated enum RecipeList: String, Identifiable, CaseIterable, Sendable {
    case ingredients
    case optionalIngredients
    case tools
    case optionalTools

    public var id: String { rawValue }

    public var isIngredients: Bool { self == .ingredients || self == .optionalIngredients }
}

extension Recipe {
    /// The ingredients one of the lists shows. The shopping list is written in two sections but
    /// read as one, so both come back together.
    public func ingredientList(in list: RecipeList) -> [Ingredient] {
        switch list {
        case .ingredients: (ingredients.supermarket ?? []) + (ingredients.general ?? [])
        case .optionalIngredients: ingredients.optional ?? []
        default: []
        }
    }

    /// One of the ingredient lists after the catalog picker changed it. A line whose icon was
    /// unpicked goes, and a new pick is added at the end. A line with no icon was never a pick, so
    /// it stays.
    public func ingredientList(in list: RecipeList, picking assets: [String]) -> [Ingredient] {
        let existing = ingredientList(in: list)
        return Self.picked(assets, from: existing, icon: \.icon) { asset in
            Ingredient(item: IconCatalog.displayName(for: asset), icon: IconCatalog.ingredientPath(for: asset), amount: "")
        }
    }

    public func toolList(in list: RecipeList, picking assets: [String]) -> [Tool] {
        Self.picked(assets, from: toolList(in: list), icon: \.icon) { asset in
            Tool(
                name: IconCatalog.displayName(for: asset),
                icon: IconCatalog.toolPath(for: asset),
                required: list == .tools,
                note: nil
            )
        }
    }

    private static func picked<Entry>(
        _ assets: [String],
        from existing: [Entry],
        icon: (Entry) -> String,
        new: (String) -> Entry
    ) -> [Entry] {
        let icons = existing.map { IconCatalog.iconName(for: icon($0)) }
        let kept = zip(existing, icons).filter { $1.map(assets.contains) ?? true }.map(\.0)
        return kept + assets.filter { !icons.contains($0) }.map(new)
    }

    public func toolList(in list: RecipeList) -> [Tool] {
        tools.filter { $0.required == (list == .tools) }
    }
}
