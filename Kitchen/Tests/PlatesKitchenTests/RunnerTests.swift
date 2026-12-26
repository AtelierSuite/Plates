import XCTest
@testable import PlatesKitchen

@MainActor
final class RunnerTests: XCTestCase {
    private let recipe = EvalRecipe(title: "Toast", time: "5 min", serves: "1", ingredients: [], tools: [], steps: [], troubleshooting: [])

    private func run(recipe: EvalRecipe?) -> EvalRun {
        EvalRun(id: UUID(), modelID: "granite4-1b", modelFile: "", caseID: "grilled-cheese", language: .english,
                repetition: 1, startedAt: .now, durationSeconds: 1, rawText: "Toast", recipe: recipe, checks: ["Kept"],
                error: nil, structuringError: nil, structureDurationSeconds: nil, structuredByApple: nil,
                review: Review(notes: "Typed while structuring"))
    }

    func testFailedRestructuringKeepsAnEarlierRecipe() {
        var saved = run(recipe: recipe)
        XCTAssertFalse(saved.restructure(StructuringResult(error: "Failed"), cancelled: false))
        XCTAssertEqual(saved.recipe?.title, "Toast")
        XCTAssertEqual(saved.checks, ["Kept"])
        XCTAssertNil(saved.structuringError)
    }

    func testRestructuringRecordsAFailureOnlyWhenItWasNotStopped() {
        var saved = run(recipe: nil)
        XCTAssertFalse(saved.restructure(StructuringResult(error: "Cancelled"), cancelled: true))
        XCTAssertNil(saved.structuringError)
        XCTAssertTrue(saved.restructure(StructuringResult(error: "Failed"), cancelled: false))
        XCTAssertEqual(saved.structuringError, "Failed")
    }

    func testRestructuringKeepsTheReview() {
        var saved = run(recipe: nil)
        XCTAssertTrue(saved.restructure(StructuringResult(recipe: recipe), cancelled: false))
        XCTAssertEqual(saved.recipe?.title, "Toast")
        XCTAssertEqual(saved.review.notes, "Typed while structuring")
    }

    func testSVGRunnerPrefersAChosenModelFile() throws {
        let runner = SVGRunner(outputURL: temporaryFile())
        let candidate = try XCTUnwrap(Candidate.all.first)
        runner.modelDirectory = URL(fileURLWithPath: "/models")
        XCTAssertEqual(runner.modelPath(for: candidate), "/models/\(candidate.fileName)")
        runner.modelPaths = [candidate.id: "/elsewhere/chosen.gguf"]
        XCTAssertEqual(runner.modelPath(for: candidate), "/elsewhere/chosen.gguf")
    }

    func testRepeatedScenePlansAreNumbered() throws {
        let output = temporaryFile()
        defer { try? FileManager.default.removeItem(at: output) }
        let runner = SVGRunner(outputURL: output)
        let asset = try XCTUnwrap(runner.assets.first)
        XCTAssertEqual(runner.nextSceneRepetition(for: asset), 1)
        runner.runs = [SVGRun(id: UUID(), modelID: "apple-scene", assetID: asset.id, recipeID: asset.recipeID, kind: asset.kind,
                              repetition: 1, startedAt: .now, durationSeconds: 0, rawText: "", svg: nil, formatWarning: nil,
                              checks: [], error: nil, review: SVGReview())]
        XCTAssertEqual(runner.nextSceneRepetition(for: asset), 2)
    }

    private func temporaryFile() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).json")
    }
}
