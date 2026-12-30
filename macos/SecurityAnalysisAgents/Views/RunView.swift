import SwiftUI

struct RunView: View {
    @EnvironmentObject private var model: AppModel
    @State private var scrollTarget: String?

    var body: some View {
        Group {
            if model.runPhase == .idle && model.runFinalState == nil && model.runMessages.isEmpty {
                emptyState
            } else {
                runContent
            }
        }
        .navigationTitle("Run")
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                if model.isRunning {
                    Button("Stop") { model.stopAnalysis() }
                        .disabled(model.runPhase == .cancelling)
                } else {
                    Button("Run Again") { model.retryAnalysis() }
                        .disabled(!model.canStartAnalysis)
                }
                if !availableSections.isEmpty {
                    Menu {
                        ForEach(availableSections) { section in
                            Button(section.title) { scrollTarget = section.rawValue }
                        }
                    } label: {
                        Label("Sections", systemImage: "list.bullet")
                    }
                    .help("Jump to a report section")
                }
                Menu {
                    Button("Share Report…") { Task { await model.shareReport() } }
                    Button("Copy Report") { model.copyReport() }
                    Button("Copy Report as Markdown") { model.copyReportMarkdown() }
                    Divider()
                    Button("Export PDF…") { Task { await model.exportReport(.pdf) } }
                    Button("Export HTML…") { Task { await model.exportReport(.html) } }
                    Button("Export Markdown…") { Task { await model.exportReport(.markdown) } }
                    Divider()
                    Button("Save Full Report Tree…") { Task { await model.saveReport() } }
                } label: {
                    Label("Share & Export", systemImage: "square.and.arrow.up")
                }
                .disabled(!model.hasExportableReport || model.isSavingReport)
                .help("Share, copy or export the completed report")
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 0) {
            ContentUnavailableView {
                Label("No analysis yet", systemImage: "chart.line.uptrend.xyaxis")
            } description: {
                Text("Configure a ticker, provider and models, then press Run Analysis.")
            } actions: {
                HStack {
                    Button("Go to Analyze") { model.destination = .analysis }
                        .buttonStyle(.borderedProminent)
                    Button {
                        Task { await model.loadLatestReport() }
                    } label: {
                        HStack(spacing: 6) {
                            if model.isLoadingSavedReport {
                                ProgressView().controlSize(.small)
                            }
                            Text(model.isLoadingSavedReport ? "Opening…" : "Open Last Saved Report")
                        }
                    }
                    .disabled(model.isLoadingSavedReport)
                }
            }
            if let feedback = model.saveFeedback {
                feedbackBanner(feedback)
                    .frame(maxWidth: 520)
                    .padding(.horizontal, 24)
                    .padding(.bottom, 28)
            }
        }
    }

    private var availableSections: [ReportSection] {
        ReportSection.allCases.filter { section in
            guard let content = model.runReports[section.rawValue] else { return false }
            return !content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
    }

    /// While a run is in flight, show every possible section so the pending
    /// ones are visible. On a finished or loaded run, show only what exists —
    /// an older state log without the Report Writer should not claim a
    /// "pending" Investment Committee Brief forever.
    private var progressSections: [ReportSection] {
        if model.isRunning { return ReportSection.allCases }
        return ReportSection.allCases.filter { section in
            model.runSections.contains(section.rawValue)
                || !(model.runReports[section.rawValue] ?? "").isEmpty
        }
    }

    private var runContent: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 16) {
                    header
                    if let feedback = model.saveFeedback {
                        feedbackBanner(feedback)
                    }
                    if let error = model.runError {
                        errorBanner(error)
                    }
                    progressCard
                    if let decision = model.runDecision, model.runPhase == .completed {
                        decisionCard(decision)
                    }
                    reportsSection
                    activitySection
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 24)
                // Cap the reading measure on a wide Mac window so prose stays
                // near 90 characters per line rather than spanning 1100 pt.
                .frame(maxWidth: 700, alignment: .leading)
                .frame(maxWidth: .infinity, alignment: .center)
            }
            .onChange(of: scrollTarget) { _, target in
                guard let target else { return }
                withAnimation(.easeInOut(duration: 0.25)) {
                    proxy.scrollTo(target, anchor: .top)
                }
                scrollTarget = nil
            }
        }
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 14) {
            VStack(alignment: .leading, spacing: 5) {
                Text(title)
                    .font(.title2.weight(.semibold))
                HStack(spacing: 8) {
                    if !model.runProviderName.isEmpty {
                        Label(model.runProviderName, systemImage: "cpu")
                    }
                    if !model.runDate.isEmpty {
                        Label(model.runDate, systemImage: "calendar")
                    }
                }
                .font(.callout)
                .foregroundStyle(Color.readingSecondary)
            }
            Spacer()
            StatusBadge(text: statusText, color: statusColor)
        }
    }

    private var title: String {
        if model.runTicker.isEmpty { return "Analysis Run" }
        return model.runTicker
    }

    private var statusText: String {
        switch model.runPhase {
        case .idle: return "Idle"
        case .running: return "Running"
        case .cancelling: return "Stopping…"
        case .completed: return "Complete"
        case .cancelled: return "Cancelled"
        case .failed: return "Failed"
        }
    }

    private var statusColor: Color {
        switch model.runPhase {
        case .completed: return .green
        case .failed: return .red
        case .cancelled: return .orange
        case .running, .cancelling: return .blue
        case .idle: return .secondary
        }
    }

    private var progressCard: some View {
        SettingsCard(model.runLoadedFromDisk ? "Saved Run" : "Progress", icon: "gauge.with.dots.needle.67percent") {
            if model.runLoadedFromDisk {
                Label(
                    "Loaded from the most recent report on disk. Live statistics and elapsed time were not saved with it.",
                    systemImage: "internaldrive"
                )
                .font(.callout)
                .foregroundStyle(Color.readingSecondary)
                .fixedSize(horizontal: false, vertical: true)
            } else if model.runPhase.isActive {
                HStack(spacing: 10) {
                    ProgressView().controlSize(.small)
                    Text(model.runPhase == .cancelling ? "Stopping the analysis engine…" : "Analyzing — reports appear as agents finish.")
                        .foregroundStyle(Color.readingSecondary)
                }
            } else if let finished = model.runFinishedAt {
                Label(
                    "Finished at \(finished.formatted(date: .omitted, time: .shortened))",
                    systemImage: "clock"
                )
                .foregroundStyle(Color.readingSecondary)
            }
            if !model.runLoadedFromDisk {
                HStack(alignment: .top, spacing: 26) {
                    StatView(label: "LLM calls", value: model.runStats.llmCalls.formatted())
                    StatView(label: "Tool calls", value: model.runStats.toolCalls.formatted())
                    StatView(label: "Input tokens", value: model.runStats.tokensIn.formatted())
                    StatView(label: "Output tokens", value: model.runStats.tokensOut.formatted())
                    StatView(label: "Elapsed", value: formattedElapsed)
                    Spacer(minLength: 0)
                }
            }
            if !model.runSections.isEmpty {
                HStack(spacing: 8) {
                    ForEach(progressSections) { section in
                        let done = model.runSections.contains(section.rawValue)
                        Image(systemName: done ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(done ? Color.green : Color.secondary)
                            .help("\(section.title): \(done ? "ready" : "pending")")
                            .accessibilityLabel("\(section.title) \(done ? "ready" : "pending")")
                    }
                    Spacer()
                    if let directory = model.runDirectory {
                        Button("Open Run Folder") { Platform.openFolder(directory) }
                            .buttonStyle(.link)
                    }
                }
                .font(.callout)
            }
            if model.isRunning {
                HStack {
                    Spacer()
                    Button("Stop Analysis") { model.stopAnalysis() }
                        .buttonStyle(.bordered)
                        .disabled(model.runPhase == .cancelling)
                }
            }
        }
    }

    private var formattedElapsed: String {
        let total = max(0, Int(model.runElapsed))
        return String(format: "%02d:%02d", total / 60, total % 60)
    }

    private var reportsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            if !model.runReports.isEmpty {
                Text("Reports")
                    .font(.title3.weight(.semibold))
            }
            if model.runReports.isEmpty {
                Text(model.isRunning ? "Reports will appear here as agents finish." : "No report sections were produced.")
                    .foregroundStyle(Color.readingSecondary)
            } else {
                ForEach(ReportSection.allCases) { section in
                    if let content = model.runReports[section.rawValue], !content.isEmpty {
                        ReportPaper(section: section, content: content)
                            .id(section.rawValue)
                    }
                }
            }
        }
    }

    private var activitySection: some View {
        SettingsCard("Activity", icon: "list.bullet.rectangle") {
            if model.runMessages.isEmpty && model.runToolCalls.isEmpty {
                Text(model.isRunning ? "Waiting for agent messages…" : "No activity recorded.")
                    .foregroundStyle(Color.readingSecondary)
            }
            if !model.runMessages.isEmpty {
                DisclosureGroup("Messages (\(model.runMessages.count))") {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(model.runMessages.suffix(30)) { message in
                            VStack(alignment: .leading, spacing: 2) {
                                Text(message.role.capitalized)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(Color.readingSecondary)
                                Text(message.content)
                                    .font(.callout)
                                    .lineLimit(6)
                                    .textSelection(.enabled)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                    .padding(.top, 6)
                }
            }
            if !model.runToolCalls.isEmpty {
                DisclosureGroup("Tool Calls (\(model.runToolCalls.count))") {
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(model.runToolCalls.suffix(30)) { call in
                            HStack(alignment: .top, spacing: 8) {
                                Image(systemName: "wrench.and.screwdriver")
                                    .foregroundStyle(Color.readingSecondary)
                                    .accessibilityHidden(true)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(call.name)
                                        .font(.callout.weight(.medium))
                                    if !call.args.isEmpty {
                                        Text(call.args)
                                            .font(.caption.monospaced())
                                            .foregroundStyle(Color.readingSecondary)
                                            .lineLimit(4)
                                    }
                                }
                            }
                        }
                    }
                    .padding(.top, 6)
                }
            }
        }
    }

    private func decisionCard(_ decision: String) -> some View {
        SettingsCard("Signal", icon: "checkmark.seal") {
            Text(decision)
                .font(.title3.weight(.semibold))
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func errorBanner(_ message: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.red)
                .accessibilityHidden(true)
            Text(message)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(12)
        .background(Color.red.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
    }

    private func feedbackBanner(_ message: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "info.circle.fill")
                .foregroundStyle(.blue)
                .accessibilityHidden(true)
            Text(message)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(12)
        .background(Color.blue.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
    }
}
