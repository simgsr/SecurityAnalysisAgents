import SwiftUI

struct ResearchView: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var research: ResearchModel
    @AppStorage("com.simgsr.SecurityAnalysisAgents.research.horizon") private var horizonYears = 5

    var body: some View {
        Group {
            if let message = model.engineError {
                EngineProblemView(message: message)
            } else if let message = model.catalogError {
                EngineProblemView(message: message)
            } else if model.catalog == nil {
                VStack(spacing: 16) {
                    ProgressView("Loading provider catalog…")
                    if model.engineSlowHint { EngineAccessHint() }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                content
            }
        }
        .navigationTitle("Equity Research")
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Menu {
                    Button("Share Report…") { Task { await research.shareReport() } }
                    Button("Copy Report") { research.copyReport() }
                    Button("Copy Report as Markdown") { research.copyReportMarkdown() }
                    Divider()
                    Button("Export PDF…") { Task { await research.export(.pdf) } }
                    Button("Export HTML…") { Task { await research.export(.html) } }
                    Button("Export Markdown…") { Task { await research.export(.markdown) } }
                } label: {
                    Label("Share & Export", systemImage: "square.and.arrow.up")
                }
                .disabled(research.result == nil || research.isExporting)
                .help("Share, copy or export the equity research report")
            }
        }
        .task(id: model.engineRoot) {
            if research.phase == .idle, let root = model.engineRoot {
                await research.loadLatest(engineRoot: root)
                syncFormToResult()
            }
        }
    }

    private var content: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 16) {
                intro
                inputCard
                if research.phase == .running {
                    runProgress
                }
                if let error = research.error {
                    messageBanner(error, tint: .red, systemImage: "exclamationmark.triangle.fill")
                }
                if let feedback = research.feedback {
                    messageBanner(feedback, tint: .blue, systemImage: "info.circle.fill")
                }
                if let result = research.result {
                    verdictCard(result)
                    gatesCard(result)
                    valuationCard(result)
                    gapsCard(result)
                    ResearchReportCard(result: result)
                } else if research.phase != .running {
                    emptyState
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 24)
            .frame(maxWidth: 700, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .center)
        }
        .safeAreaInset(edge: .bottom) {
            bottomBar
        }
    }

    private var intro: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Equity Research")
                .font(.title.weight(.semibold))
            Text("Evidence → compute → gate → challenge → decision memo. A separate long-horizon research verdict, not the trading signal.")
                .font(.callout)
                .foregroundStyle(Color.readingSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var inputCard: some View {
        SettingsCard("New research review", icon: "building.columns") {
            HStack(spacing: 12) {
                Text("Ticker")
                    .frame(width: 130, alignment: .leading)
                TextField("AAPL, 0700.HK, BTC-USD", text: $model.ticker)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(.body, design: .monospaced))
                    .autocorrectionDisabled()
            }
            if let error = model.tickerValidationError {
                InlineStatusLabel(
                    text: error,
                    systemImage: "exclamationmark.triangle.fill",
                    tint: .orange
                )
                .font(.callout)
            }
            DatePicker(
                "Evidence cut-off",
                selection: $model.analysisDate,
                in: ...Date(),
                displayedComponents: .date
            )
            .datePickerStyle(.field)
            Picker("Holding horizon", selection: $horizonYears) {
                Text("3 years").tag(3)
                Text("5 years").tag(5)
                Text("10 years").tag(10)
            }
            .pickerStyle(.menu)
            providerSummary
            Text("This MVP uses vendor statements (Grade C) and a quote (Grade B), not audited filings. Missing evidence stays visible; G3 cannot be MET without primary filings. It is research, not personalized advice or a price target.")
                .font(.caption)
                .foregroundStyle(Color.readingSecondary)
                .fixedSize(horizontal: false, vertical: true)
            if !validationMessages.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(Array(validationMessages.enumerated()), id: \.offset) { _, message in
                        InlineStatusLabel(
                            text: message,
                            systemImage: "exclamationmark.triangle.fill",
                            tint: .orange
                        )
                        .font(.callout)
                        .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var providerSummary: some View {
        if let provider = model.selectedProvider {
            let preference = model.providerPreference(for: provider)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 7) {
                    Image(systemName: "cpu")
                        .foregroundStyle(Color.readingSecondary)
                        .accessibilityHidden(true)
                    Text(provider.name)
                        .font(.callout.weight(.medium))
                    Spacer()
                    Button("Change") { model.destination = .analysis }
                        .buttonStyle(.link)
                        .help("Choose a provider and models under Analyze")
                }
                Text("Research model: \(preference.deepModel.isEmpty ? "not set" : preference.deepModel)")
                    .font(.caption)
                    .foregroundStyle(Color.readingSecondary)
                    .textSelection(.enabled)
            }
        }
    }

    private var runProgress: some View {
        SettingsCard("Research in progress", icon: "hourglass") {
            HStack(spacing: 10) {
                ProgressView().controlSize(.small)
                VStack(alignment: .leading, spacing: 2) {
                    Text(research.stageName.isEmpty ? "Working…" : research.stageName.capitalized)
                        .font(.callout.weight(.medium))
                    if !research.stageDetail.isEmpty {
                        Text(research.stageDetail)
                            .font(.caption)
                            .foregroundStyle(Color.readingSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer()
                if research.stageElapsed > 0 {
                    Text(String(format: "%.0fs", research.stageElapsed))
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(Color.readingSecondary)
                }
            }
            if research.phase == .running {
                Text("One structured assessment call plus deterministic metrics and DCF. Stop cancels the engine process.")
                    .font(.caption)
                    .foregroundStyle(Color.readingSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("No equity research yet", systemImage: "doc.text.magnifyingglass")
                .font(.title3.weight(.semibold))
            Text("Set a ticker, evidence cut-off and horizon, then press Run Equity Research. A completed review is also available after relaunch with Open Last Research.")
                .foregroundStyle(Color.readingSecondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Button("Open Last Research") {
                    Task { await openLast() }
                }
                .disabled(research.isLoadingLatest || model.engineRoot == nil)
                if research.isLoadingLatest {
                    ProgressView().controlSize(.small)
                }
            }
        }
        .padding(.vertical, 18)
    }

    private var bottomBar: some View {
        HStack(spacing: 12) {
            if research.isRunning {
                ProgressView().controlSize(.small)
                Text(research.stageName.isEmpty ? "Researching…" : research.stageName.capitalized)
                    .font(.callout)
                    .foregroundStyle(Color.readingSecondary)
                    .lineLimit(1)
                Spacer()
                Button("Stop Research") { research.stop() }
                    .buttonStyle(.bordered)
                    .help("Cancel the Equity Research run")
            } else {
                if let firstIssue = validationMessages.first {
                    InlineStatusLabel(
                        text: firstIssue,
                        systemImage: "exclamationmark.triangle.fill",
                        tint: .orange
                    )
                    .lineLimit(1)
                }
                Spacer()
                Button {
                    startResearch()
                } label: {
                    Label(research.result == nil ? "Run Equity Research" : "Run Again", systemImage: "play.fill")
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(!validationMessages.isEmpty || research.isLoadingLatest)
                .help(validationMessages.isEmpty ? "Run the evidence-first Equity Research review" : "Complete the required fields first")
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 10)
        .background(.bar)
    }

    // MARK: Result cards

    private func verdictCard(_ result: ResearchResult) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(result.company)
                        .font(.title2.weight(.semibold))
                    Text("\(result.ticker) · evidence cut-off \(result.evidenceCutoff ?? result.asOf)")
                        .font(.callout)
                        .foregroundStyle(Color.readingSecondary)
                }
                Spacer(minLength: 8)
                StatusBadge(text: result.verdict, color: verdictColor(result.verdict))
            }
            HStack(spacing: 18) {
                summaryStat("Price date", result.priceDate ?? "—")
                summaryStat("Horizon", "\(result.horizonYears) years")
                summaryStat("Currency", result.currency.isEmpty ? "—" : result.currency)
            }
            Text(verdictExplanation(result.verdict))
                .font(.callout)
                .foregroundStyle(Color.readingSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 14))
        .overlay(
            RoundedRectangle(cornerRadius: 14)
                .strokeBorder(verdictColor(result.verdict).opacity(0.45), lineWidth: 1)
        )
    }

    private func summaryStat(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(.callout.weight(.medium))
                .monospacedDigit()
            Text(label)
                .font(.caption)
                .foregroundStyle(Color.readingSecondary)
        }
    }

    private func gatesCard(_ result: ResearchResult) -> some View {
        SettingsCard("Quality gates — no averaging", icon: "checklist") {
            ForEach(Array(result.gates.enumerated()), id: \.element.id) { index, gate in
                VStack(alignment: .leading, spacing: 5) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text("\(gate.id) · \(gate.title)")
                            .font(.headline)
                        Spacer(minLength: 8)
                        StatusBadge(text: gate.status, color: gateColor(gate.status))
                    }
                    Text(gate.evidenceFor)
                        .font(.callout)
                        .foregroundStyle(Color.readingSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    if !gate.evidenceAgainst.isEmpty {
                        Text("Against: \(gate.evidenceAgainst)")
                            .font(.callout)
                            .foregroundStyle(Color.readingSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text("Falsifier: \(gate.falsifier)")
                        .font(.caption)
                        .foregroundStyle(Color.readingSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if index < result.gates.count - 1 { Divider() }
            }
        }
    }

    private func valuationCard(_ result: ResearchResult) -> some View {
        let valuation = result.valuation
        return SettingsCard("Valuation", icon: "chart.bar.xaxis") {
            if valuation.applicable {
                HStack(spacing: 24) {
                    summaryStat("Current price", priceText(valuation.currentPrice, result.currency))
                    summaryStat("Base DCF", priceText(valuation.baseValuePerShare, result.currency))
                    summaryStat("Conservative", priceText(valuation.conservativeValuePerShare, result.currency))
                }
                if !valuation.scenarios.isEmpty {
                    VStack(alignment: .leading, spacing: 5) {
                        ForEach(valuation.scenarios) { scenario in
                            HStack(spacing: 10) {
                                Text(scenario.name)
                                    .font(.callout.weight(.medium))
                                    .frame(width: 42, alignment: .leading)
                                Text("FCFF growth \(percentText(scenario.growth))")
                                    .font(.callout)
                                    .foregroundStyle(Color.readingSecondary)
                                Spacer(minLength: 8)
                                Text(priceText(scenario.valuePerShare, result.currency))
                                    .font(.callout.monospacedDigit())
                            }
                        }
                    }
                }
                if let implied = valuation.impliedGrowth {
                    Text("The current price implies uniform FCFF growth of \(percentText(implied)) for \(result.horizonYears) years — an implied rate, not a forecast.")
                        .font(.callout)
                        .foregroundStyle(Color.readingSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                } else if let status = valuation.impliedGrowthStatus, !status.isEmpty {
                    Text("Reverse DCF status: \(status).")
                        .font(.callout)
                        .foregroundStyle(Color.readingSecondary)
                }
                Text("Model-conditional range, not a price target. DCF uses the calculator's latest FCF; see the report for assumptions and limits.")
                    .font(.caption)
                    .foregroundStyle(Color.readingSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text(valuation.summary ?? "Valuation was not computed.")
                    .font(.callout)
                Text(valuation.rationale ?? "")
                    .font(.callout)
                    .foregroundStyle(Color.readingSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func gapsCard(_ result: ResearchResult) -> some View {
        SettingsCard("Data gaps and limits", icon: "exclamationmark.triangle") {
            if result.dataGaps.isEmpty {
                Text("No data gaps were recorded.")
                    .foregroundStyle(Color.readingSecondary)
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(Array(result.dataGaps.enumerated()), id: \.offset) { _, gap in
                        Text("• \(gap)")
                            .font(.callout)
                            .foregroundStyle(Color.readingSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            if let warnings = result.warnings, !warnings.isEmpty {
                Divider()
                VStack(alignment: .leading, spacing: 5) {
                    Text("Calculator warnings")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color.readingSecondary)
                    ForEach(Array(warnings.enumerated()), id: \.offset) { _, warning in
                        Text("• \(warning)")
                            .font(.caption)
                            .foregroundStyle(Color.readingSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }

    // MARK: Actions

    private var validationMessages: [String] {
        var issues: [String] = []
        if let error = model.tickerValidationError { issues.append(error) }
        guard let provider = model.selectedProvider else {
            issues.append("Select an LLM provider under Analyze.")
            return issues
        }
        let preference = model.providerPreference(for: provider)
        if preference.deepModel.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            issues.append("Enter a deep-thinking model for \(provider.name).")
        }
        if provider.requiresKey, let env = provider.keyEnv, !model.apiKeyAvailable(for: provider) {
            issues.append("\(provider.name) needs \(env). Add it under Providers.")
        }
        if model.engineRoot == nil
            || EngineLocator.pythonURL(in: model.engineRoot ?? URL(fileURLWithPath: "/")) == nil {
            issues.append("The Python analysis engine is not ready. Run `make install` and refresh.")
        }
        return issues
    }

    private func makeRequest() -> ResearchRequest? {
        guard let provider = model.selectedProvider else { return nil }
        let preference = model.providerPreference(for: provider)
        let backend = preference.backendURL?.trimmingCharacters(in: .whitespacesAndNewlines)
        return ResearchRequest(
            ticker: model.effectiveTicker,
            analysisDate: AppModel.dateString(model.analysisDate),
            horizonYears: horizonYears,
            llmProvider: provider.id,
            backendURL: (backend?.isEmpty ?? true) ? nil : backend,
            quickThinkLLM: preference.quickModel.trimmingCharacters(in: .whitespacesAndNewlines),
            deepThinkLLM: preference.deepModel.trimmingCharacters(in: .whitespacesAndNewlines),
            googleThinkingLevel: provider.id == "google" ? model.googleThinkingLevel : nil,
            openaiReasoningEffort: provider.id == "openai" ? model.openaiReasoningEffort : nil,
            anthropicEffort: provider.id == "anthropic" ? model.anthropicEffort : nil
        )
    }

    private func startResearch() {
        guard let root = model.engineRoot,
              let provider = model.selectedProvider,
              let request = makeRequest() else {
            research.feedback = "The provider, ticker or Python engine is not ready."
            return
        }
        research.start(
            request: request,
            engineRoot: root,
            environment: model.environmentForRun(provider: provider)
        )
    }

    private func openLast() async {
        guard let root = model.engineRoot else { return }
        await research.loadLatest(engineRoot: root)
        syncFormToResult()
    }

    /// A reopened review should not leave the form showing a different ticker
    /// from the result above it.
    private func syncFormToResult() {
        guard let result = research.result else { return }
        model.ticker = result.ticker
        if let date = Self.isoDay.date(from: result.evidenceCutoff ?? result.asOf) {
            model.analysisDate = date
        }
    }

    private static let isoDay: DateFormatter = {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()

    private func messageBanner(_ message: String, tint: Color, systemImage: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: systemImage)
                .foregroundStyle(tint)
                .accessibilityHidden(true)
            Text(message)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(12)
        .background(tint.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
    }

    // MARK: Presentation helpers

    private func gateColor(_ status: String) -> Color {
        switch status {
        case "MET": return .green
        case "CONDITIONAL": return .orange
        case "NOT MET": return .red
        default: return .secondary
        }
    }

    private func verdictColor(_ verdict: String) -> Color {
        switch verdict {
        case "CANDIDATE": return .green
        case "WATCH": return .orange
        case "PASS": return .red
        default: return .secondary
        }
    }

    private func verdictExplanation(_ verdict: String) -> String {
        switch verdict {
        case "CANDIDATE":
            return "The evidence passes G1–G4 at this price and date. This is a research conclusion, not a recommendation to buy."
        case "WATCH":
            return "Worth following, but price, a condition or a material unknown blocks a positive conclusion. Check the gates and data gaps."
        case "PASS":
            return "A durable advantage or trustworthy stewardship is not supported; cheapness does not repair that."
        default:
            return "The mechanism cannot be understood or the evidence is too incomplete to test the thesis."
        }
    }

    private func priceText(_ value: Double?, _ currency: String) -> String {
        guard let value else { return "N/A" }
        return String(format: "%.2f %@", value, currency)
    }

    private func percentText(_ value: Double) -> String {
        String(format: "%.1f%%", value * 100)
    }
}

/// The research memo is rendered by the same block Markdown engine and reading
/// measure as the trading report, so it never regresses to a wall of text.
private struct ResearchReportCard: View {
    let result: ResearchResult

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 7) {
                Image(systemName: "doc.text")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.readingSecondary)
                    .accessibilityHidden(true)
                Text("Equity Research Memo")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.readingSecondary)
                Spacer(minLength: 8)
                if let count = result.evidenceCount {
                    Text("\(count) evidence rows")
                        .font(.caption)
                        .foregroundStyle(Color.readingSecondary)
                }
            }
            ReportMarkdownView(content: result.reportMarkdown)
        }
        .padding(.horizontal, 26)
        .padding(.vertical, 22)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 14))
        .overlay(
            RoundedRectangle(cornerRadius: 14)
                .strokeBorder(Color(nsColor: .separatorColor).opacity(0.5), lineWidth: 1)
        )
        .accessibilityElement(children: .contain)
    }
}
