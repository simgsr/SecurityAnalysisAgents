import AppKit
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        // Optional, app-local appearance override used by the rendered UI
        // review (SAA_AppearanceOverride = dark|light). No global system
        // setting is touched, and the app follows macOS when this is absent.
        if let appearance = UserDefaults.standard.string(forKey: "SAA_AppearanceOverride") {
            NSApp.appearance = NSAppearance(named: appearance == "dark" ? .darkAqua : .aqua)
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }

    func applicationWillTerminate(_ notification: Notification) {
        AppModel.shared?.shutdown()
    }
}

@main
struct SecurityAnalysisAgentsApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var model = AppModel()
    @StateObject private var research = ResearchModel()

    var body: some Scene {
        WindowGroup("Security Analysis Agents") {
            RootView()
                .environmentObject(model)
                .environmentObject(research)
        }
        .defaultSize(width: 1180, height: 820)
        .windowResizability(.contentMinSize)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("New Analysis") { model.newAnalysis() }
                    .keyboardShortcut("n", modifiers: .command)
            }
            CommandGroup(replacing: .appSettings) {
                Button("Settings…") { model.destination = .providers }
                    .keyboardShortcut(",", modifiers: .command)
            }
            CommandMenu("Analysis") {
                Button("Run Analysis") { model.startAnalysis() }
                    .keyboardShortcut("r", modifiers: .command)
                    .disabled(!model.canStartAnalysis)
                Button("Stop Analysis") { model.stopAnalysis() }
                    .keyboardShortcut(".", modifiers: .command)
                    .disabled(!model.isRunning)
                Divider()
                Button("Save Report…") {
                    Task { await model.saveReport() }
                }
                .keyboardShortcut("s", modifiers: .command)
                .disabled(model.runFinalState == nil || model.isSavingReport)
                Divider()
                Button("Copy Report") { model.copyReport() }
                    .disabled(!model.hasExportableReport)
                Button("Share Report…") { Task { await model.shareReport() } }
                    .disabled(!model.hasExportableReport || model.isExporting)
                Menu("Export") {
                    Button("PDF…") { Task { await model.exportReport(.pdf) } }
                    Button("HTML…") { Task { await model.exportReport(.html) } }
                    Button("Markdown…") { Task { await model.exportReport(.markdown) } }
                }
                .disabled(!model.hasExportableReport || model.isExporting)
                Button("Clear Checkpoints…") { model.requestClearCheckpoints() }
                    .disabled(model.engineRoot == nil)
                Divider()
                Button("Reset Settings…") { model.requestResetSettings() }
            }
            CommandMenu("Equity Research") {
                Button("Open Research Workspace") { model.destination = .research }
                Divider()
                Button("Copy Research Report") { research.copyReport() }
                    .disabled(research.result == nil)
                Menu("Export Research") {
                    Button("PDF…") { Task { await research.export(.pdf) } }
                    Button("HTML…") { Task { await research.export(.html) } }
                    Button("Markdown…") { Task { await research.export(.markdown) } }
                }
                .disabled(research.result == nil || research.isExporting)
            }
        }
    }
}
