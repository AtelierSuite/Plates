import Foundation
import Observation

/// What Siri and Shortcuts ask the app's one screen to show, and the step being cooked, so a
/// spoken "next step" follows the page on screen.
@MainActor
@Observable
final class IntentRouter {
    static let shared = IntentRouter()

    /// A recipe to open, taken by the main view once it has opened it.
    var recipeID: String?
    /// A dish to start a new recipe from, taken by the main view.
    var newDish: String?

    /// The recipe open in cooking mode and the step on screen, nil when nothing is being cooked.
    private(set) var cooking: (recipeID: String, step: Int)?
    /// A step Siri read out, for cooking mode to scroll to.
    var requestedStep: Int?

    /// What is open over the recipe list, such as a sheet or cooking mode. A recipe opened
    /// behind one would not be seen, so Siri is told to close it first.
    private(set) var covers: Set<String> = []

    var isCovered: Bool { !covers.isEmpty }

    func cover(_ name: String, isShown: Bool) {
        if isShown { covers.insert(name) } else { covers.remove(name) }
    }

    func cook(_ recipeID: String, at step: Int) {
        cooking = (recipeID, step)
    }

    func stopCooking(_ recipeID: String) {
        if cooking?.recipeID == recipeID { cooking = nil }
    }

    private static let lastStepKey = "Intents.LastStep."
    /// How long a step read aloud is remembered. A recipe asked for again after that is a new
    /// time cooking it, so it starts from the top.
    private static let lastStepLifetime: TimeInterval = 6 * 60 * 60

    /// The step the cook is on: the one on screen in cooking mode, or else the one last read
    /// aloud for this recipe in the last few hours. Nil when neither has happened.
    func currentStep(for recipeID: String) -> Int? {
        if let cooking, cooking.recipeID == recipeID { return cooking.step }
        guard let saved = UserDefaults.standard.dictionary(forKey: Self.lastStepKey + recipeID),
              let step = saved["step"] as? Int,
              let date = saved["date"] as? Date,
              date.timeIntervalSinceNow > -Self.lastStepLifetime else { return nil }
        return step
    }

    func didRead(step: Int, of recipeID: String) {
        UserDefaults.standard.set(["step": step, "date": Date.now], forKey: Self.lastStepKey + recipeID)
        if cooking?.recipeID == recipeID { requestedStep = step }
    }
}
