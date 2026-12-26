import Foundation

@MainActor
final class LlamaServer {
    private(set) var port = 0
    private var process: Process?
    private let logPrefix: String

    init(logPrefix: String) { self.logPrefix = logPrefix }

    func launch(executable: String, model: String, concurrency: Int) async throws {
        stop()
        port = try LocalServerPort.available()
        let slots = max(1, min(concurrency, 4))
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = ["-m", model, "--host", "127.0.0.1", "--port", String(port),
                             "-c", String(4096 * slots), "--parallel", String(slots), "-ngl", "99"]
        let log = FileManager.default.temporaryDirectory.appendingPathComponent("\(logPrefix)-\(UUID().uuidString).log")
        FileManager.default.createFile(atPath: log.path, contents: nil)
        let handle = try FileHandle(forWritingTo: log)
        process.standardOutput = handle
        process.standardError = handle
        try process.run()
        self.process = process
        let health = URL(string: "http://127.0.0.1:\(port)/health")!
        for _ in 0..<120 {
            try Task.checkCancellation()
            if !process.isRunning { throw LlamaServerError.stopped(log.path) }
            if let (_, response) = try? await URLSession.shared.data(from: health),
               (response as? HTTPURLResponse)?.statusCode == 200 { return }
            try await Task.sleep(for: .seconds(1))
        }
        throw LlamaServerError.startupTimeout(log.path)
    }

    func stop() {
        if let process, process.isRunning {
            process.terminate()
            process.waitUntilExit()
        }
        process = nil
    }
}

struct ChatCompletion: Decodable {
    struct Choice: Decodable { let message: Message }
    struct Message: Decodable { let content: String? }
    let choices: [Choice]
}

private enum LlamaServerError: LocalizedError {
    case stopped(String), startupTimeout(String)

    var errorDescription: String? {
        switch self {
        case .stopped(let log): "llama-server stopped. See \(log)"
        case .startupTimeout(let log): "Model did not load within two minutes. See \(log)"
        }
    }
}
