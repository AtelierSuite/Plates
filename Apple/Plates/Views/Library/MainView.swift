import CulinaryIntelligence
import SwiftUI

/// The app's one screen: the recipes, what is sorted and searched out of them, and the menus
/// that act on the store.
struct MainView: View {
    @Environment(\.scenePhase) private var scenePhase

    enum SortOrder: String, CaseIterable, Identifiable {
        case alphabetical
        case quickest

        var id: String { rawValue }

        var title: LocalizedStringResource {
            switch self {
            case .alphabetical: "Sort.Alphabetical"
            case .quickest: "Sort.Quickest"
            }
        }
    }

    @State private var store = RecipeStore.shared
    @State private var router = IntentRouter.shared
    @State private var sortOrder: SortOrder = .alphabetical
    @State private var showTriedOnly = false
    @State private var search = ""
    @State private var generation: Generation?
    /// The shared web page being sorted, one at a time.
    @State private var sharedImport: SharedImport?
    @State private var isShowingLimits = false
    @State private var isShowingInventory = false
    @AppStorage("Onboarding.Completed") private var onboardingCompleted = false
    @State private var isOnboarding = false
    /// Set by plates://onboardme, so onboarding opens once the sheets in its way are gone.
    @State private var isOnboardingRequested = false
    /// The dish named at the end of onboarding, written in once the recipe sheet opens.
    @State private var firstDish = ""
    /// Whether recipes are generated, or only written by hand, as the cook chose in onboarding
    /// or later in the menu.
    @AppStorage(Plates.allowedKey) private var isGenerationAllowed = false
    @State private var isShowingAIProcessing = false
    /// Who writes: Plates, or a provider on the cook's own key.
    @AppStorage(WriterProvider.selectedKey) private var provider: WriterProvider = .plates
    @State private var isShowingWriter = false
    @State private var path = NavigationPath()
    /// The title a recipe written by hand starts with, once the recipe sheet is gone.
    @State private var byHandTitle: String?
    @State private var saveError: String?

    var body: some View {
        NavigationStack(path: $path) {
            RecipesGridView(recipes: visibleRecipes, delete: store.delete)
                .navigationTitle("Recipe.List.Title")
                .toolbarTitleDisplayMode(.inlineLarge)
                .navigationDestination(for: Recipe.self) { RecipeDetailView(recipe: $0, store: store) }
                .navigationDestination(for: ByHand.self) {
                    RecipeDetailView(recipe: $0.recipe, store: store, isEditing: true)
                }
                .searchable(text: $search, prompt: Text("Recipe.List.Search.Prompt"))
                .overlay {
                    if store.recipes.isEmpty {
                        emptyState
                    } else if visibleRecipes.isEmpty {
                        ContentUnavailableView.search(text: search)
                    }
                }
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            isShowingInventory = true
                        } label: {
                            Label("Menu.Inventory", systemImage: "refrigerator")
                        }
                    }
                    ToolbarSpacer(.fixed, placement: .topBarTrailing)
                    ToolbarItem(placement: .topBarTrailing) {
                        menu
                    }
                    ToolbarItem(placement: .bottomBar) {
                        sortFilterMenu
                    }
                    ToolbarSpacer(.fixed, placement: .bottomBar)
                    DefaultToolbarItem(kind: .search, placement: .bottomBar)
                    ToolbarSpacer(.fixed, placement: .bottomBar)
                    ToolbarItem(placement: .bottomBar) {
                        Button { newRecipe() } label: {
                            Label(newRecipeTitle, systemImage: "plus")
                        }
                    }
                }
                .sheet(item: $generation, onDismiss: generationDismissed) { generation in
                    GenerateRecipeView(store: store, dish: generation.dish) { title in
                        byHandTitle = title
                        self.generation = nil
                    }
                }
        }
        .sheet(isPresented: $isShowingLimits, onDismiss: openNextImport) {
            LimitsView()
        }
        .sheet(isPresented: $isShowingInventory, onDismiss: openNextImport) {
            InventoryView()
        }
        .sheet(item: $sharedImport, onDismiss: openNextImport) { shared in
            ImportRecipeView(store: store, shared: shared)
        }
        .sheet(isPresented: $isOnboarding, onDismiss: openFirstRecipe) {
            OnboardingView { dish in
                onboardingCompleted = true
                firstDish = dish ?? ""
                isOnboarding = false
            }
        }
        .sheet(isPresented: $isShowingAIProcessing, onDismiss: openNextImport) {
            AIProcessingView()
        }
        .sheet(isPresented: $isShowingWriter, onDismiss: writerDismissed) {
            RecipeWriterView()
        }
        .onAppear {
            #if DEBUG && ATELIER_SCREENSHOTS && targetEnvironment(simulator)
            if path.isEmpty, let view = UserDefaults.standard.string(forKey: "ScreenshotScreen") {
                if view == "search" {
                    search = Locale.preferredLanguages.first?.hasPrefix("ja") == true ? "部" : "Club"
                }
                if ["tomato", "tips", "edit", "shopping"].contains(view),
                   let pasta = store.recipes.first(where: { $0.id == "club-pasta" }) {
                    path.append(pasta)
                }
                if view == "inventory" { isShowingInventory = true }
            }
            #else
            store.importSharedRecipes()
            if !onboardingCompleted { isOnboarding = true }
            openNextImport()
            #endif
        }
        .onChange(of: router.recipeID, initial: true) { openRequestedRecipe() }
        .onChange(of: router.newDish, initial: true) { startRequestedRecipe() }
        .onChange(of: isShowingSheet, initial: true) { router.cover("main", isShown: isShowingSheet) }
        .errorAlert("Recipe.Save.Error", message: $saveError)
        // A request that came while something was open waits for it to close.
        .onChange(of: router.isCovered) {
            openRequestedRecipe()
            startRequestedRecipe()
        }
        .onOpenURL { url in
            guard url.scheme == "plates", url.host() == "onboardme" else { return }
            onboardAgain()
        }
        #if !(DEBUG && ATELIER_SCREENSHOTS && targetEnvironment(simulator))
        .onChange(of: scenePhase) {
            guard scenePhase == .active else { return }
            store.importSharedRecipes()
            openNextImport()
        }
        #endif
    }

    /// What the recipe sheet opens with. It is handed over whole, since a sheet shown from a
    /// flag can be built before the values set beside the flag reach it.
    struct Generation: Identifiable {
        let id = UUID()
        var dish = ""
    }

    /// A recipe started by hand, opened in the editor rather than read.
    struct ByHand: Hashable {
        let recipe: Recipe
    }

    private var isShowingSheet: Bool {
        generation != nil || sharedImport != nil || isShowingLimits || isShowingInventory
            || isOnboarding || isShowingAIProcessing || isShowingWriter
    }

    /// Opens the recipe Siri or Shortcuts asked for, over whatever recipe was open.
    private func openRequestedRecipe() {
        guard let id = router.recipeID, !router.isCovered else { return }
        router.recipeID = nil
        guard let recipe = store.recipes.first(where: { $0.id == id }) else { return }
        path = NavigationPath()
        path.append(recipe)
    }

    /// Starts the recipe Siri or Shortcuts asked for, the way the new recipe button does.
    private func startRequestedRecipe() {
        guard let dish = router.newDish, !router.isCovered else { return }
        router.newDish = nil
        newRecipe(dish)
    }

    private var newRecipeTitle: LocalizedStringKey {
        isGenerationAllowed ? "Menu.Generate" : "Menu.New"
    }

    /// The recipe sheet when recipes are generated, and a blank recipe when they are not.
    private func newRecipe(_ dish: String = "") {
        if isGenerationAllowed {
            generation = Generation(dish: dish)
        } else {
            writeByHand(titled: dish)
        }
    }

    /// Writes out a blank recipe and opens it in the editor, where every change is saved as it
    /// is made.
    private func writeByHand(titled title: String) {
        let recipe = Recipe(
            id: "",
            title: title.isEmpty ? String(localized: "Recipe.New.Untitled") : title,
            time: "30 min",
            serves: "2",
            ingredients: IngredientSections(),
            tools: [],
            steps: [],
            troubleshooting: []
        )
        guard let created = store.create(recipe) else {
            saveError = store.loadError ?? ""
            return
        }
        path.append(ByHand(recipe: created))
    }

    private func generationDismissed() {
        if let byHandTitle { writeByHand(titled: byHandTitle) }
        byHandTitle = nil
        openNextImport()
    }

    /// The recipe sheet waits for onboarding to be gone, since one sheet cannot open over
    /// another that is closing.
    private func openFirstRecipe() {
        if !firstDish.isEmpty { newRecipe(firstDish) }
        firstDish = ""
        openNextImport()
    }

    /// Closes whatever sheet is open and brings onboarding back, which opens from
    /// `openNextImport` once the sheet is gone.
    private func onboardAgain() {
        guard !isOnboarding else { return }
        isOnboardingRequested = true
        generation = nil
        sharedImport = nil
        isShowingLimits = false
        isShowingInventory = false
        isShowingAIProcessing = false
        isShowingWriter = false
        openNextImport()
    }

    /// A provider left with no key, as when the cook picks Claude or GPT and closes the page without
    /// saving one, or removes the key, goes back to Plates, so a recipe can still be written.
    private func writerDismissed() {
        if provider.needsKey, !provider.hasKey {
            provider = .plates
        }
        openNextImport()
    }

    /// Opens the next shared web page once nothing else is on screen, so a page shared while
    /// the cook was busy waits its turn rather than covering what they were doing. Onboarding
    /// asked for by URL goes first.
    private func openNextImport() {
        guard !isShowingSheet else { return }
        if isOnboardingRequested {
            isOnboardingRequested = false
            isOnboarding = true
            return
        }
        sharedImport = store.sharedPages.first
    }

    private var menu: some View {
        Menu {
            Section("Menu.Storage.Title") {
                Picker(
                    "Menu.Storage.Title",
                    selection: Binding(get: { store.location }, set: { store.location = $0 })
                ) {
                    ForEach(StorageLocation.allCases) { location in
                        Label {
                            Text(location.title)
                        } icon: {
                            Image(systemName: location.symbol)
                        }
                        .tag(location)
                    }
                }
                .pickerStyle(.inline)
            }

            Section {
                if store.recipes.isEmpty {
                    Button {
                        store.addSampleRecipes()
                    } label: {
                        Label("Menu.AddSamples", systemImage: "tray.and.arrow.down")
                    }
                }
                Button {
                    store.load()
                } label: {
                    Label("Menu.Refresh", systemImage: "arrow.clockwise")
                }
            }

            Section {
                Button {
                    isShowingAIProcessing = true
                } label: {
                    Label("Menu.AIProcessing", systemImage: "apple.intelligence")
                }

                if isGenerationAllowed {
                    Button {
                        isShowingWriter = true
                    } label: {
                        Label {
                            Text("Menu.Writer")
                            Text(provider.name)
                        } icon: {
                            Image(systemName: "pencil.and.scribble")
                        }
                    }
                }

                if isGenerationAllowed, provider.needsKey || Plates.shared.isConfigured {
                    Button {
                        isShowingLimits = true
                    } label: {
                        Label("Menu.Limits", systemImage: "gauge.with.dots.needle.33percent")
                    }
                }
            }

            Section {
                Link(destination: URL(string: "https://github.com/AtelierSuite/Plates")!) {
                    Label {
                        Text("Menu.SourceCode")
                        Text(verbatim: "AtelierSuite/Plates")
                    } icon: {
                        Image(systemName: "chevron.left.forwardslash.chevron.right")
                    }
                }
            }
        } label: {
            Label("Menu.Label", systemImage: "ellipsis")
        }
    }

    private var sortFilterMenu: some View {
        Menu {
            Picker("Menu.Sort.Title", selection: $sortOrder) {
                ForEach(SortOrder.allCases) { order in
                    Text(order.title).tag(order)
                }
            }
            .pickerStyle(.inline)
            Toggle("Menu.Sort.TriedOnly", isOn: $showTriedOnly)
        } label: {
            Label("Menu.Sort.Title", systemImage: "line.3.horizontal.decrease")
        }
    }

    private var emptyState: some View {
        ContentUnavailableView {
            Label("Recipe.List.Empty.Title", systemImage: "frying.pan")
        } description: {
            if let loadError = store.loadError {
                Text(verbatim: loadError)
            } else if isGenerationAllowed {
                Text("Recipe.List.Empty.Description")
            } else {
                Text("Recipe.List.Empty.Description.ByHand")
            }
        } actions: {
            Button(newRecipeTitle) { newRecipe() }
                .buttonStyle(.borderedProminent)
            Button("Menu.AddSamples") { store.addSampleRecipes() }
        }
    }

    /// Sorted and filtered on every render, so the order files come back in never matters.
    private var visibleRecipes: [Recipe] {
        var list = store.recipes
        if showTriedOnly {
            list = list.filter { $0.tried == true }
        }
        if !search.isEmpty {
            list = list.filter { $0.title.localizedCaseInsensitiveContains(search) }
        }
        switch sortOrder {
        case .alphabetical:
            list.sort { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
        case .quickest:
            list.sort {
                $0.minutes == $1.minutes
                    ? $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending
                    : $0.minutes < $1.minutes
            }
        }
        return list
    }
}

#Preview {
    MainView()
}
