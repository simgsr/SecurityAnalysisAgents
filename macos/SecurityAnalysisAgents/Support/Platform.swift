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

    static var pastedText: String? {
        NSPasteboard.general.string(forType: .string)
    }
}
