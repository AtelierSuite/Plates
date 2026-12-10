import AppIntents

nonisolated struct PlatesShortcuts: AppShortcutsProvider {
    static let shortcutTileColor: ShortcutTileColor = .orange

    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: FindRecipesIntent(),
            phrases: [
                "Find a recipe in \(.applicationName)",
                "What can I make with \(.applicationName)",
                "Search \(.applicationName) for a recipe",
            ],
            shortTitle: "Shortcut.Find",
            systemImageName: "magnifyingglass"
        )
        AppShortcut(
            intent: OpenRecipeIntent(),
            phrases: [
                "Open \(\.$target) in \(.applicationName)",
                "Show \(\.$target) in \(.applicationName)",
            ],
            shortTitle: "Shortcut.Open",
            systemImageName: "book"
        )
        AppShortcut(
            intent: ReadStepIntent(),
            phrases: [
                "Read the next step in \(.applicationName)",
                "What's the next step in \(.applicationName)",
                "Read \(\.$recipe) in \(.applicationName)",
            ],
            shortTitle: "Shortcut.Step",
            systemImageName: "text.line.first.and.arrowtriangle.forward"
        )
        AppShortcut(
            intent: GetIngredientsIntent(),
            phrases: [
                "What goes in \(\.$recipe) in \(.applicationName)",
                "List the ingredients in \(.applicationName)",
            ],
            shortTitle: "Shortcut.Ingredients",
            systemImageName: "carrot"
        )
        AppShortcut(
            intent: AddToRemindersIntent(),
            phrases: [
                "Add \(\.$recipe) to my shopping list with \(.applicationName)",
                "Add the ingredients to Reminders with \(.applicationName)",
            ],
            shortTitle: "Shortcut.Reminders",
            systemImageName: "checklist"
        )
        AppShortcut(
            intent: NewRecipeIntent(),
            phrases: [
                "New recipe in \(.applicationName)",
                "Write a recipe in \(.applicationName)",
            ],
            shortTitle: "Shortcut.New",
            systemImageName: "plus"
        )
    }
}
