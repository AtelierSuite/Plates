import Foundation
import Testing
@testable import CulinaryIntelligence

struct RecipeFinderTests {
    private static let samples = URL(filePath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent()
        .appending(path: "Fixtures/SampleRecipes")

    private func recipes(_ language: String) throws -> [Recipe] {
        let folder = Self.samples.appending(path: "\(language).lproj")
        return try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "json" }
            .map { try JSONDecoder().decode(Recipe.self, from: Data(contentsOf: $0)) }
    }

    @Test func unlistedMeatIsNotMeatFree() {
        func recipe(_ items: [String]) -> Recipe {
            Recipe(
                id: "test",
                title: "Test",
                time: "20 min",
                serves: "2",
                ingredients: IngredientSections(supermarket: items.map { Ingredient(item: $0, icon: "", amount: "") }),
                tools: [],
                steps: [],
                troubleshooting: []
            )
        }
        #expect(!recipe(["Spaghetti", "Bacon lardons"]).has(.meatFree))
        #expect(!recipe(["Spaghetti", "Smoked anchovies"]).has(.meatFree))
        #expect(recipe(["Spaghetti", "Parmesan"]).has(.meatFree))
    }

    @Test(arguments: [("canned-tuna", false), ("katsuobushi", false), ("kamaboko", false), ("kimchi", true)])
    func preservedFishIsNotMeatFree(_ icon: String, _ isMeatFree: Bool) {
        let recipe = Recipe(
            id: "test",
            title: "Test",
            time: "20 min",
            serves: "2",
            ingredients: IngredientSections(general: [
                Ingredient(item: "Test", icon: IconCatalog.ingredientPath(for: icon), amount: ""),
            ]),
            tools: [],
            steps: [],
            troubleshooting: []
        )
        #expect(recipe.has(.meatFree) == isMeatFree)
    }

    @Test func pickingKeepsLinesWithoutAnIconAndRepeatedOnes() {
        let egg = IconCatalog.ingredientPath(for: "egg")
        let recipe = Recipe(
            id: "test",
            title: "Test",
            time: "20 min",
            serves: "2",
            ingredients: IngredientSections(general: [
                Ingredient(item: "Eggs", icon: egg, amount: "2"),
                Ingredient(item: "House spice", icon: "", amount: "1 tsp"),
                Ingredient(item: "Egg, to serve", icon: egg, amount: "1"),
                Ingredient(item: "Kimchi", icon: IconCatalog.ingredientPath(for: "kimchi"), amount: "100 g"),
            ]),
            tools: [],
            steps: [],
            troubleshooting: []
        )
        let picked = recipe.ingredientList(in: .ingredients, picking: ["egg", "rice"])
        #expect(picked.map(\.amount) == ["2", "1 tsp", "1", ""])
        #expect(picked.last?.icon == IconCatalog.ingredientPath(for: "rice"))
    }

    @Test func pluralNameFindsTheCatalogIngredient() throws {
        let recipe = try recipes("en-US").first { $0.id == "kimchi-fried-rice" }
        #expect(recipe?.carries("eggs") == true)
        #expect(recipe?.carries("spring onions") == true)
        #expect(recipe?.carries("leeks") == false)
    }

    @Test func englishNameFindsAJapaneseRecipe() throws {
        let recipe = try recipes("ja").first { $0.id == "kimchi-fried-rice" }
        #expect(recipe?.carries("kimchi") == true)
        #expect(recipe?.carries("キムチ") == true)
    }

    @Test func recipesUsingMoreOfTheNamesComeFirst() throws {
        let matches = RecipeFinder.matches(in: try recipes("en-US"), having: ["kimchi", "egg"])
        #expect(matches.first?.id == "kimchi-fried-rice")
        #expect(matches.first?.found == ["kimchi", "egg"])
        #expect(matches.first?.missing.contains("Kimchi") == false)
        #expect(matches.allSatisfy { !$0.found.isEmpty })
    }

    @Test func tagsNarrowTheMatches() throws {
        let recipes = try recipes("en-US")
        let meatFree = RecipeFinder.matches(in: recipes, having: [], tags: [.meatFree]).map(\.id)
        #expect(!meatFree.contains("kimchi-fried-rice"))
        #expect(!meatFree.contains("seafood-curry"))
        #expect(meatFree.contains("butter-toast"))
    }

    @Test func spokenStepSaysWhereItIs() throws {
        let recipe = try #require(try recipes("en-US").first { $0.id == "kimchi-fried-rice" })
        let spoken = try #require(recipe.spokenStep(at: 0))
        let heading = String(format: String(culinary: "Recipe.Text.StepOf"), 1, recipe.steps.count, recipe.steps[0].title)
        #expect(spoken.hasPrefix(heading))
        #expect(heading.contains(recipe.steps[0].title) && heading.contains("\(recipe.steps.count)"))
        #expect(recipe.spokenStep(at: recipe.steps.count) == nil)
    }
}
