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

    func cook(_ recipeID: String, at step: Int) {
        cooking = (recipeID, step)
    }

    func stopCooking(_ recipeID: String) {
        if cooking?.recipeID == recipeID { cooking = nil }
    }

    private static let lastStepKey = "Intents.LastStep."

    /// The step the cook is on: the one on screen in cooking mode, or else the one last read
    /// aloud for this recipe. Nil when neither has happened.
    func currentStep(for recipeID: String) -> Int? {
        if let cooking, cooking.recipeID == recipeID { return cooking.step }
        return UserDefaults.standard.object(forKey: Self.lastStepKey + recipeID) as? Int
    }

    func didRead(step: Int, of recipeID: String) {
        UserDefaults.standard.set(step, forKey: Self.lastStepKey + recipeID)
        if cooking?.recipeID == recipeID { requestedStep = step }
    }
}
