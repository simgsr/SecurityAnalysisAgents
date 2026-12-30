import AppKit
import Foundation

enum Platform {
    static func open(_ url: URL) {
        NSWorkspace.shared.open(url)
    }

    static func openOllama() {
        let app = URL(fileURLWithPath: "/Applications/Ollama.app")
        if FileManager.default.fileExists(atPath: app.path) {
            NSWorkspace.shared.open(app)
        } else if let download = URL(string: "https://ollama.com/download") {
            NSWorkspace.shared.open(download)
        }
    }

    static func openFolder(_ path: String) {
        let url = URL(fileURLWithPath: path, isDirectory: true)
        if FileManager.default.fileExists(atPath: url.path) {
            NSWorkspace.shared.open(url)
        }
    }

    /// macOS protects these three home folders with a TCC prompt. The app's
    /// checkout is frequently inside one of them, so the Python child cannot
    /// start until the user answers the prompt.
    static func protectedFolderName(for url: URL) -> String? {
        let home = FileManager.default.homeDirectoryForCurrentUser.standardizedFileURL.path
        let path = url.standardizedFileURL.path
        for name in ["Documents", "Desktop", "Downloads"] {
            let prefix = "\(home)/\(name)"
            if path == prefix || path.hasPrefix(prefix + "/") { return name }
        }
        return nil
    }

    static func openFilesAndFoldersSettings() {
        guard let url = URL(
            string: "x-apple.systempreferences:com.apple.preference.security?Privacy_FilesAndFolders"
        ) else { return }
        NSWorkspace.shared.open(url)
    }

    static var pastedText: String? {
        NSPasteboard.general.string(forType: .string)
    }
}
