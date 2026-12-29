import SwiftUI

struct RunView: View {
    @EnvironmentObject private var model: AppModel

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
                Button("Save Report…") {
                    Task { await model.saveReport() }
                }
                .disabled(model.runFinalState == nil || model.isSavingReport)
            }
        }
    }

    private var emptyState: some View {
        ContentUnavailableView {
            Label("No analysis yet", systemImage: "chart.line.uptrend.xyaxis")
        } description: {
            Text("Configure a ticker, provider and models, then press Run Analysis.")
        } actions: {
            Button("Go to Analyze") { model.destination = .analysis }
                .buttonStyle(.borderedProminent)
        }
    }

    private var runContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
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
            .padding(24)
            .frame(maxWidth: .infinity, alignment: .leading)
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
                .foregroundStyle(.secondary)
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
        SettingsCard("Progress", icon: "gauge.with.dots.needle.67percent") {
            if model.runPhase.isActive {
                HStack(spacing: 10) {
                    ProgressView().controlSize(.small)
                    Text(model.runPhase == .cancelling ? "Stopping the analysis engine…" : "Analyzing — reports appear as agents finish.")
                        .foregroundStyle(.secondary)
                }
            } else if let finished = model.runFinishedAt {
                Label(
                    "Finished at \(finished.formatted(date: .omitted, time: .shortened))",
                    systemImage: "clock"
                )
                .foregroundStyle(.secondary)
            }
            HStack(alignment: .top, spacing: 26) {
                StatView(label: "LLM calls", value: "\(model.runStats.llmCalls)")
                StatView(label: "Tool calls", value: "\(model.runStats.toolCalls)")
                StatView(label: "Tokens in", value: "\(model.runStats.tokensIn)")
                StatView(label: "Tokens out", value: "\(model.runStats.tokensOut)")
                StatView(label: "Elapsed", value: formattedElapsed)
                Spacer(minLength: 0)
            }
            if !model.runSections.isEmpty {
                HStack(spacing: 8) {
                    ForEach(ReportSection.allCases) { section in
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
                    .foregroundStyle(.secondary)
            } else {
                ForEach(ReportSection.allCases) { section in
                    if let content = model.runReports[section.rawValue], !content.isEmpty {
                        SettingsCard(section.title, icon: section.icon) {
                            MarkdownText(content: content)
                        }
                    }
                }
            }
        }
    }

    private var activitySection: some View {
        SettingsCard("Activity", icon: "list.bullet.rectangle") {
            if model.runMessages.isEmpty && model.runToolCalls.isEmpty {
                Text(model.isRunning ? "Waiting for agent messages…" : "No activity recorded.")
                    .foregroundStyle(.secondary)
            }
            if !model.runMessages.isEmpty {
                DisclosureGroup("Messages (\(model.runMessages.count))") {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(model.runMessages.suffix(30)) { message in
                            VStack(alignment: .leading, spacing: 2) {
                                Text(message.role.capitalized)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.secondary)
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
                                    .foregroundStyle(.secondary)
                                    .accessibilityHidden(true)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(call.name)
                                        .font(.callout.weight(.medium))
                                    if !call.args.isEmpty {
                                        Text(call.args)
                                            .font(.caption.monospaced())
                                            .foregroundStyle(.secondary)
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
