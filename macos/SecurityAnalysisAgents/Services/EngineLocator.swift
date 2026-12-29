import Foundation

/// Finds the repository checkout whose `.venv` runs the Python analysis engine.
enum EngineLocator {
    static let environmentOverride = "SECURITYANALYSISAGENTS_ENGINE_ROOT"
    private static let marker = "securityanalysisagents/macos_bridge.py"

    static func isEngineRoot(_ url: URL) -> Bool {
        let fm = FileManager.default
        return fm.fileExists(atPath: url.appendingPathComponent("pyproject.toml").path)
            && fm.fileExists(atPath: url.appendingPathComponent(marker).path)
    }

    static func pythonURL(in root: URL) -> URL? {
        let url = root.appendingPathComponent(".venv/bin/python")
        return FileManager.default.isExecutableFile(atPath: url.path) ? url : nil
    }

    static func locate(
        savedPath: String?,
        environment: [String: String] = ProcessInfo.processInfo.environment,
        bundleURL: URL = Bundle.main.bundleURL,
        currentDirectory: URL = URL(fileURLWithPath: FileManager.default.currentDirectoryPath),
        resourceURL: URL? = Bundle.main.resourceURL
    ) -> URL? {
        var candidates: [URL] = []
        if let override = environment[environmentOverride], !override.isEmpty {
            candidates.append(URL(fileURLWithPath: override, isDirectory: true))
        }
        if let savedPath, !savedPath.isEmpty {
            candidates.append(URL(fileURLWithPath: savedPath, isDirectory: true))
        }
        // A repo build writes this sidecar hint into Contents/Resources. It
        // survives copying the app to /Applications and points at the checkout
        // whose .venv runs the Python engine.
        if let resourceURL {
            let hint = resourceURL.appendingPathComponent("engine-root.txt")
            if let text = try? String(contentsOf: hint, encoding: .utf8) {
                let path = text.trimmingCharacters(in: .whitespacesAndNewlines)
                if !path.isEmpty {
                    candidates.append(URL(fileURLWithPath: path, isDirectory: true))
                }
            }
        }

        // Repo build: dist/SecurityAnalysisAgents.app → walk up to the checkout.
        var bundleCursor = bundleURL.standardizedFileURL
        for _ in 0..<8 {
            bundleCursor.deleteLastPathComponent()
            candidates.append(bundleCursor)
        }

        var cwd = currentDirectory.standardizedFileURL
        for _ in 0..<5 {
            candidates.append(cwd)
            cwd.deleteLastPathComponent()
        }

        for candidate in candidates {
            let root = candidate.standardizedFileURL
            if isEngineRoot(root) { return root }
        }
        return nil
    }
}
