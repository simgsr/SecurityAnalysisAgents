import AppKit
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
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

    var body: some Scene {
        WindowGroup("Security Analysis Agents") {
            RootView()
                .environmentObject(model)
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
                Button("Clear Checkpoints…") { model.requestClearCheckpoints() }
                    .disabled(model.engineRoot == nil)
                Divider()
                Button("Reset Settings…") { model.requestResetSettings() }
            }
        }
    }
}
