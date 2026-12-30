import AppKit
import Combine
import Foundation

enum ResearchPhase: Equatable {
    case idle
    case running
    case completed
    case failed
    case cancelled

    var isActive: Bool { self == .running }
}

/// Owns the separate Equity Research stream and result. It deliberately does
/// not merge into the trading Run state, whose rating vocabulary is different.
@MainActor
final class ResearchModel: ObservableObject {
    @Published var phase: ResearchPhase = .idle
    @Published var result: ResearchResult?
    @Published var error: String?
    @Published var stageName = ""
    @Published var stageDetail = ""
    @Published var stageElapsed: Double = 0
    @Published var isLoadingLatest = false
    @Published var isExporting = false
    @Published var feedback: String?

    private var runProcess: Process?
    private var runTask: Task<Void, Never>?
    private var wasStopped = false
    private var sharePicker: NSSharingServicePicker?

    var isRunning: Bool { phase == .running }

    func start(request: ResearchRequest, engineRoot: URL, environment: [String: String]) {
        guard phase != .running else { return }
        guard let data = try? JSONEncoder().encode(request) else {
            phase = .failed
            error = "Could not encode the Equity Research request."
            return
        }
        error = nil
        feedback = nil
        result = nil
        wasStopped = false
        phase = .running
        stageName = "Starting"
        stageDetail = "Preparing the evidence-first review"
        stageElapsed = 0
        runTask?.cancel()
        runTask = Task { [weak self] in
            await self?.execute(engineRoot: engineRoot, requestData: data, environment: environment)
        }
    }

    private func execute(engineRoot: URL, requestData: Data, environment: [String: String]) async {
        do {
            let outcome = try await BridgeClient.stream(
                engineRoot: engineRoot,
                requestData: requestData,
                extraEnvironment: environment,
                onProcessStarted: { [weak self] process in
                    self?.runProcess = process
                },
                onEvent: { [weak self] event in
                    self?.handle(event)
                },
                command: "research-run"
            )
            runProcess = nil
            if wasStopped {
                phase = .cancelled
                error = error ?? "Research cancelled."
                return
            }
            guard phase == .running else { return }
            if outcome.status == 0 {
                if result == nil {
                    phase = .failed
                    error = "The research engine finished without a result."
                }
            } else {
                phase = .failed
                let tail = outcome.stderr
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                error = error ?? (tail.isEmpty
                    ? "The research engine exited with code \(outcome.status)."
                    : String(tail.suffix(900)))
            }
        } catch {
            runProcess = nil
            phase = wasStopped ? .cancelled : .failed
            self.error = wasStopped ? "Research cancelled." : error.localizedDescription
        }
    }

    private func handle(_ event: BridgeEvent) {
        guard !wasStopped else { return }
        switch event.type {
        case "started":
            stageName = "Started"
            if let elapsed = event.elapsed { stageElapsed = elapsed }
        case "stage":
            stageName = event.stage ?? ""
            stageDetail = event.detail ?? ""
            if let elapsed = event.elapsed { stageElapsed = elapsed }
        case "complete":
            if let research = event.research {
                result = research
                phase = .completed
                stageName = "Complete"
                if let elapsed = research.elapsed { stageElapsed = elapsed }
            } else {
                phase = .failed
                error = "The research engine completed without a result."
            }
        case "error":
            phase = .failed
            error = event.message ?? "Equity Research failed."
        default:
            break
        }
    }

    func stop() {
        guard phase == .running else { return }
        wasStopped = true
        phase = .cancelled
        error = "Research cancelled."
        if let process = runProcess, process.isRunning {
            process.interrupt()
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                if process.isRunning { process.terminate() }
            }
        }
    }

    func loadLatest(engineRoot: URL) async {
        guard phase != .running else { return }
        isLoadingLatest = true
        defer { isLoadingLatest = false }
        do {
            let data = try await BridgeClient.runCommand(
                engineRoot: engineRoot,
                command: "latest-research"
            )
            let response = try JSONDecoder().decode(LatestResearchResponse.self, from: data)
            guard response.ok, let research = response.research else {
                feedback = response.message ?? "No saved equity research was found yet."
                return
            }
            result = research
            phase = .completed
            error = nil
            feedback = "Opened the most recent saved equity research."
        } catch {
            self.error = "Could not open saved equity research: \(error.localizedDescription)"
        }
    }

    // MARK: Export / copy / share

    func currentExportDocument() -> ReportExportDocument? {
        guard let result else { return nil }
        return ReportExportDocument(
            ticker: result.ticker,
            analysisDate: result.asOf,
            provider: "Equity Research · \(result.currency)",
            signal: nil,
            generatedAt: Date(),
            sections: [
                ReportExportSection(
                    id: "equity_research",
                    title: "Equity Research Report",
                    markdown: result.reportMarkdown
                )
            ]
        )
    }

    func export(_ format: ReportExportFormat) async {
        guard !isExporting, let document = currentExportDocument() else {
            feedback = "There is no completed equity research report to export yet."
            return
        }
        isExporting = true
        defer { isExporting = false }
        feedback = "Preparing \(format.fileExtension.uppercased()) export…"
        do {
            if let url = try await ReportExporter.export(document: document, format: format) {
                feedback = "Exported \(format.fileExtension.uppercased()) to \(url.path)"
            } else {
                feedback = nil
            }
        } catch {
            feedback = "Export failed: \(error.localizedDescription)"
        }
    }

    func copyReport() {
        guard let document = currentExportDocument() else {
            feedback = "There is no completed equity research report to copy yet."
            return
        }
        do {
            try ReportExporter.copy(document: document)
            feedback = "Copied the equity research report as rich text with a Markdown fallback."
        } catch {
            feedback = "Copy failed: \(error.localizedDescription)"
        }
    }

    func copyReportMarkdown() {
        guard let document = currentExportDocument() else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(document.combinedMarkdown, forType: .string)
        feedback = "Copied the equity research report as Markdown."
    }

    func shareReport() async {
        guard !isExporting, let document = currentExportDocument() else {
            feedback = "There is no completed equity research report to share yet."
            return
        }
        isExporting = true
        defer { isExporting = false }
        feedback = "Preparing the equity research report to share…"
        do {
            let url = try await ReportExporter.sharePDFURL(for: document)
            guard let view = NSApp.keyWindow?.contentView
                ?? NSApp.windows.first(where: { $0.isVisible })?.contentView else {
                feedback = ReportExportError.noWindow.localizedDescription
                return
            }
            let picker = NSSharingServicePicker(items: [url])
            sharePicker = picker
            let anchor = NSRect(
                x: view.bounds.midX,
                y: view.bounds.maxY - 48,
                width: 1,
                height: 1
            )
            picker.show(relativeTo: anchor, of: view, preferredEdge: .minY)
            feedback = "Share sheet opened for \(url.lastPathComponent)."
        } catch {
            feedback = "Share failed: \(error.localizedDescription)"
        }
    }
}
