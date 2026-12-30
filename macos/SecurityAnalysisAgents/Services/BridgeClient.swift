import Foundation

enum BridgeError: LocalizedError {
    case missingPython(URL)
    case launchFailed(String)
    case invalidOutput(String)
    case commandFailed(Int32, String)

    var errorDescription: String? {
        switch self {
        case .missingPython(let root):
            return "Python environment not found at \(root.path)/.venv/bin/python. Run `make install` in the project folder, then retry."
        case .launchFailed(let detail):
            return "Could not launch the Python analysis engine: \(detail)"
        case .invalidOutput(let detail):
            return "The analysis engine returned unreadable output: \(detail)"
        case .commandFailed(let code, let detail):
            let trimmed = detail.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty
                ? "The analysis engine exited with code \(code)."
                : trimmed
        }
    }
}

/// Runs `securityanalysisagents.macos_bridge` in the selected `.venv`.
enum BridgeClient {
    static let module = "securityanalysisagents.macos_bridge"

    private static func makeProcess(
        engineRoot: URL,
        arguments: [String],
        extraEnvironment: [String: String]
    ) throws -> (Process, Pipe, Pipe, Pipe) {
        guard let python = EngineLocator.pythonURL(in: engineRoot) else {
            throw BridgeError.missingPython(engineRoot)
        }
        let process = Process()
        process.executableURL = python
        process.arguments = ["-m", module] + arguments
        process.currentDirectoryURL = engineRoot

        var environment = ProcessInfo.processInfo.environment
        // Let the venv's interpreter resolve its own prefix and packages; do
        // not inherit shell hints that could point at another environment.
        environment.removeValue(forKey: "PYTHONHOME")
        environment.removeValue(forKey: "PYTHONPATH")
        environment["PYTHONUNBUFFERED"] = "1"
        environment["PYTHONDONTWRITEBYTECODE"] = "1"
        for (key, value) in extraEnvironment where !value.isEmpty {
            environment[key] = value
        }
        process.environment = environment

        let stdin = Pipe()
        let stdout = Pipe()
        let stderr = Pipe()
        process.standardInput = stdin
        process.standardOutput = stdout
        process.standardError = stderr
        return (process, stdin, stdout, stderr)
    }

    /// Run a short JSON command (providers, models, clear-checkpoints, save-report).
    @MainActor
    static func runCommand(
        engineRoot: URL,
        command: String,
        extraArguments: [String] = [],
        stdinData: Data? = nil,
        extraEnvironment: [String: String] = [:]
    ) async throws -> Data {
        let (process, stdin, stdout, stderr) = try makeProcess(
            engineRoot: engineRoot,
            arguments: [command] + extraArguments,
            extraEnvironment: extraEnvironment
        )
        return try await Task.detached {
            do {
                try process.run()
            } catch {
                throw BridgeError.launchFailed(error.localizedDescription)
            }
            // Drain stdout and stderr concurrently. Reading stderr to EOF
            // before stdout deadlocks as soon as the other pipe fills its
            // ~64 KB buffer (for example when ``latest-report`` returns a
            // completed run, or ``save-report`` echoes a large tree); the
            // child blocks writing stdout and the app never sees EOF.
            let outputTask = Task.detached { stdout.fileHandleForReading.readDataToEndOfFile() }
            let errorTask = Task.detached { stderr.fileHandleForReading.readDataToEndOfFile() }
            if let stdinData {
                try? stdin.fileHandleForWriting.write(contentsOf: stdinData)
            }
            try? stdin.fileHandleForWriting.close()
            let outputData = await outputTask.value
            let errorData = await errorTask.value
            process.waitUntilExit()
            if process.terminationStatus != 0 {
                let detail = String(data: errorData, encoding: .utf8) ?? ""
                let output = String(data: outputData, encoding: .utf8) ?? ""
                throw BridgeError.commandFailed(
                    process.terminationStatus,
                    detail.isEmpty ? output : detail
                )
            }
            return outputData
        }.value
    }

    /// Stream NDJSON events for one analysis request.
    ///
    /// The callback is invoked on the main actor with each decoded event. The
    /// returned stderr tail is useful when the bridge exits before emitting an
    /// error event.
    @MainActor
    static func stream(
        engineRoot: URL,
        requestData: Data,
        extraEnvironment: [String: String],
        onProcessStarted: @escaping (Process) -> Void,
        onEvent: @escaping (BridgeEvent) -> Void,
        command: String = "run"
    ) async throws -> (status: Int32, stderr: String) {
        let (process, stdin, stdout, stderr) = try makeProcess(
            engineRoot: engineRoot,
            arguments: [command],
            extraEnvironment: extraEnvironment
        )
        do {
            try process.run()
        } catch {
            throw BridgeError.launchFailed(error.localizedDescription)
        }
        onProcessStarted(process)

        try? stdin.fileHandleForWriting.write(contentsOf: requestData)
        try? stdin.fileHandleForWriting.close()

        let errorTask = Task.detached {
            stderr.fileHandleForReading.readDataToEndOfFile()
        }

        for try await line in stdout.fileHandleForReading.bytes.lines {
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, let data = trimmed.data(using: .utf8) else { continue }
            if let event = try? JSONDecoder().decode(BridgeEvent.self, from: data) {
                onEvent(event)
            }
        }

        let errorData = await errorTask.value
        let status = await Task.detached {
            process.waitUntilExit()
            return process.terminationStatus
        }.value
        return (status, String(data: errorData, encoding: .utf8) ?? "")
    }
}
