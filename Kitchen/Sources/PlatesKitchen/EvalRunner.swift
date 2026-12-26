import Foundation

@MainActor
final class EvalRunner: ObservableObject {
    @Published var serverPath = UserDefaults.standard.string(forKey: "serverPath") ?? ""
    @Published var modelPaths = UserDefaults.standard.dictionary(forKey: "modelPaths") as? [String: String] ?? [:]
    @Published var selectedModels: Set<String> = ["gemma3-1b", "granite4-1b", "lfm25-12b", "lfm25-jp"]
    @Published var huggingFaceToken = ""
    @Published var downloadingModelID: String?
    @Published var repetitions = 3
    @Published var concurrency = 2
    @Published var runs: [EvalRun] = [] {
        didSet { saveSession() }
    }
    @Published var status = "Choose llama-server and the GGUF files to begin."
    @Published var isRunning = false

    private var task: Task<Void, Never>?
    private let server = LlamaServer(logPrefix: "plates-kitchen-llama")
    private let structurer = AppleRecipeStructurer()
    private let sessionURL: URL

    var appleIntelligenceAvailable: Bool { structurer.isAvailable }

    init(sessionURL: URL? = nil) {
        self.sessionURL = sessionURL ?? Self.defaultSessionURL
        if let data = try? Data(contentsOf: self.sessionURL) {
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            runs = (try? decoder.decode([EvalRun].self, from: data)) ?? []
            if !runs.isEmpty { status = "Restored \(runs.count) saved runs." }
        }
        for candidate in Candidate.all {
            let path = Self.modelsDirectory.appendingPathComponent(candidate.fileName).path
            if FileManager.default.fileExists(atPath: path) && modelPaths[candidate.id] == nil {
                modelPaths[candidate.id] = path
            }
        }
    }

    private static var defaultSessionURL: URL {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return support.appendingPathComponent("Plates Kitchen/session.json")
    }

    private static var modelsDirectory: URL {
        defaultSessionURL.deletingLastPathComponent().appendingPathComponent("Models")
    }

    func download(_ candidate: Candidate) {
        guard downloadingModelID == nil else { return }
        if candidate.id == "gemma3-1b" && huggingFaceToken.isEmpty {
            status = "Gemma requires accepted model access and a Hugging Face token. Open Source first."
            return
        }
        downloadingModelID = candidate.id
        status = "Downloading \(candidate.name) from Hugging Face..."
        Task {
            do {
                let directory = Self.modelsDirectory
                try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
                let destination = directory.appendingPathComponent(candidate.fileName)
                if !FileManager.default.fileExists(atPath: destination.path) {
                    let url = URL(string: "https://huggingface.co/\(candidate.repository)/resolve/main/\(candidate.fileName)")!
                    var request = URLRequest(url: url)
                    if !huggingFaceToken.isEmpty {
                        request.setValue("Bearer \(huggingFaceToken)", forHTTPHeaderField: "Authorization")
                    }
                    let (temporary, response) = try await URLSession.shared.download(for: request)
                    guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
                        throw DownloadError.http((response as? HTTPURLResponse)?.statusCode ?? 0)
                    }
                    try FileManager.default.moveItem(at: temporary, to: destination)
                }
                setModel(destination, for: candidate)
                status = "\(candidate.name) is ready."
            } catch {
                status = "Download failed for \(candidate.name): \(error.localizedDescription)"
            }
            downloadingModelID = nil
        }
    }

    private func saveSession() {
        let file = sessionURL
        do {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            try encoder.encode(runs).write(to: file, options: .atomic)
        } catch {
            status = "Could not save results: \(error.localizedDescription)"
        }
    }

    func setServer(_ url: URL) {
        serverPath = url.path
        UserDefaults.standard.set(serverPath, forKey: "serverPath")
    }

    func setModel(_ url: URL, for candidate: Candidate) {
        modelPaths[candidate.id] = url.path
        UserDefaults.standard.set(modelPaths, forKey: "modelPaths")
    }

    func start() {
        guard !isRunning else { return }
        guard structurer.isAvailable else {
            status = "Apple Intelligence is unavailable. Enable it and wait for its model to finish downloading."
            return
        }
        guard FileManager.default.isExecutableFile(atPath: serverPath) else {
            status = "Choose an executable llama-server binary."
            return
        }
        let candidates = Candidate.all.filter { selectedModels.contains($0.id) }
        guard !candidates.isEmpty else { status = "Select at least one model."; return }
        guard candidates.allSatisfy({ FileManager.default.fileExists(atPath: modelPaths[$0.id] ?? "") }) else {
            status = "Choose a GGUF file for each selected model."
            return
        }
        do { try archiveSessionIfNeeded() }
        catch {
            status = "Could not archive the current results: \(error.localizedDescription)"
            return
        }
        runs = []
        isRunning = true
        task = Task {
            for candidate in candidates {
                if Task.isCancelled { break }
                do {
                    status = "Loading \(candidate.name)..."
                    try await server.launch(executable: serverPath, model: modelPaths[candidate.id]!, concurrency: concurrency)
                    let jobs = EvalCase.all.flatMap { testCase in
                        EvalLanguage.allCases.flatMap { language in
                            (1...max(1, min(repetitions, 10))).map {
                                RecipeJob(testCase: testCase, language: language, repetition: $0)
                            }
                        }
                    }
                    status = "\(candidate.name): running up to \(min(concurrency, 4)) recipes at once"
                    await EvalConcurrency.run(jobs, limit: concurrency) { job in
                        await self.generate(candidate, job.testCase, job.language, job.repetition)
                    } onResult: { run in
                        self.runs.append(run)
                    }
                } catch {
                    status = "\(candidate.name): \(error.localizedDescription)"
                    runs.append(EvalRun(id: UUID(), modelID: candidate.id, modelFile: modelPaths[candidate.id] ?? "", caseID: "startup", language: .english, repetition: 0, startedAt: .now, durationSeconds: 0, rawText: "", recipe: nil, checks: [], error: error.localizedDescription, structuringError: nil, structureDurationSeconds: nil, structuredByApple: nil, review: Review()))
                }
                server.stop()
            }
            isRunning = false
            status = Task.isCancelled ? "Stopped. Results so far are available." : "Finished \(runs.count) runs. Review and export the results."
            task = nil
        }
    }

    func stop() {
        task?.cancel()
        server.stop()
    }

    func structureSavedOutputs() {
        guard !isRunning else { return }
        guard structurer.isAvailable else {
            status = "Apple Intelligence is unavailable. Enable it and wait for its model to finish downloading."
            return
        }
        do { try archiveSessionIfNeeded() }
        catch {
            status = "Could not archive the current results: \(error.localizedDescription)"
            return
        }
        isRunning = true
        task = Task {
            let jobs = runs.enumerated().compactMap { index, run -> StructuringJob? in
                guard !run.rawText.isEmpty,
                      let testCase = EvalCase.all.first(where: { $0.id == run.caseID }) else { return nil }
                return StructuringJob(index: index, run: run, testCase: testCase)
            }
            var unchanged = 0
            status = "Structuring up to \(min(concurrency, 4)) saved recipes at once"
            await EvalConcurrency.run(jobs, limit: concurrency) { job in
                (job.index, await self.structure(job.run.rawText, for: job.testCase, language: job.run.language))
            } onResult: { index, result in
                if !self.runs[index].restructure(result, cancelled: Task.isCancelled) { unchanged += 1 }
            }
            isRunning = false
            if Task.isCancelled {
                status = "Structuring stopped. Completed results are saved."
            } else if unchanged > 0 {
                status = "Finished structuring. \(unchanged) could not be structured again and kept their earlier recipe."
            } else {
                status = "Finished structuring saved outputs. Review source fidelity and cooking quality."
            }
            task = nil
        }
    }

    private func archiveSessionIfNeeded() throws {
        guard !runs.isEmpty else { return }
        let data = try Data(contentsOf: sessionURL)
        let archive = sessionURL.deletingLastPathComponent()
            .appendingPathComponent("session-before-\(Int(Date.now.timeIntervalSince1970))-\(UUID().uuidString).json")
        try data.write(to: archive, options: .atomic)
    }

    private func generate(_ candidate: Candidate, _ testCase: EvalCase, _ language: EvalLanguage, _ repetition: Int) async -> EvalRun {
        let start = Date.now
        var raw = ""
        var errorText: String?
        do {
            let url = URL(string: "http://127.0.0.1:\(server.port)/v1/chat/completions")!
            var request = URLRequest(url: url)
            request.httpMethod = "POST"
            request.timeoutInterval = 180
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONSerialization.data(withJSONObject: [
                "model": candidate.name,
                "temperature": 0.7,
                "seed": 1000 + repetition,
                "max_tokens": 1400,
                "messages": [
                    ["role": "system", "content": Prompt.system(language: language) + (candidate.prefersNonThinkingMode ? "\n/no_think" : "")],
                    ["role": "user", "content": testCase.request(in: language)]
                ]
            ])
            let (data, response) = try await URLSession.shared.data(for: request)
            guard (response as? HTTPURLResponse)?.statusCode == 200 else {
                throw RunnerError.http(String(data: data, encoding: .utf8) ?? "Unknown response")
            }
            let completion = try JSONDecoder().decode(ChatCompletion.self, from: data)
            raw = completion.choices.first?.message.content ?? ""
            if raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { throw RunnerError.empty }
        } catch {
            errorText = error.localizedDescription
        }
        let generationDuration = Date.now.timeIntervalSince(start)
        let structured = errorText == nil
            ? await structure(raw, for: testCase, language: language)
            : StructuringResult()
        return EvalRun(
            id: UUID(), modelID: candidate.id, modelFile: modelPaths[candidate.id] ?? "",
            caseID: testCase.id, language: language, repetition: repetition, startedAt: start,
            durationSeconds: generationDuration, rawText: raw, recipe: structured.recipe,
            checks: structured.checks, error: errorText, structuringError: structured.error,
            structureDurationSeconds: structured.duration, structuredByApple: structured.recipe != nil,
            review: Review()
        )
    }

    private func structure(_ raw: String, for testCase: EvalCase, language: EvalLanguage) async -> StructuringResult {
        let start = Date.now
        do {
            let recipe = try await structurer.structure(raw, for: testCase, language: language)
            return StructuringResult(recipe: recipe, checks: RecipeChecks.evaluate(recipe, caseID: testCase.id),
                                     duration: Date.now.timeIntervalSince(start))
        } catch {
            return StructuringResult(error: error.localizedDescription, duration: Date.now.timeIntervalSince(start))
        }
    }

    func export(to url: URL) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        try encoder.encode(runs).write(to: url, options: .atomic)
    }
}

private struct RecipeJob: Sendable {
    let testCase: EvalCase
    let language: EvalLanguage
    let repetition: Int
}

private struct StructuringJob: Sendable {
    let index: Int
    let run: EvalRun
    let testCase: EvalCase
}

private enum RunnerError: LocalizedError {
    case http(String)
    case empty

    var errorDescription: String? {
        switch self {
        case .http(let response): "Inference request failed: \(response)"
        case .empty: "The model returned an empty recipe"
        }
    }
}

private enum DownloadError: LocalizedError {
    case http(Int)

    var errorDescription: String? {
        switch self {
        case .http(401), .http(403): "Access denied. Accept the model terms on Hugging Face and check your token."
        case .http(let code): "Hugging Face returned HTTP \(code)."
        }
    }
}

private enum Prompt {
    static func system(language: EvalLanguage) -> String {
        let style = language == .japanese
            ? "Write the entire recipe in Japanese using plain です・ます style."
            : "Write the entire recipe in plain US English."
        return """
        You are writing a practical home recipe. Follow the cook's request exactly. Keep tools, ingredients, and method consistent. Give safe, workable heat and cooking instructions. \(style)
        Write the recipe as plain cookbook text with a title, total time, servings, measured ingredients, tools, and ordered method steps. Add troubleshooting only when useful. Do not write JSON or code.
        Use 2 to 8 steps. Include only tools the cook needs. Do not use an ingredient in a step unless it is in the ingredient list.
        """
    }
}
