import SwiftUI

struct AnalysisView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        Group {
            if let message = model.engineError {
                EngineProblemView(message: message)
            } else if let message = model.catalogError {
                EngineProblemView(message: message)
            } else if model.catalog == nil {
                ProgressView("Loading provider catalog…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                form
            }
        }
        .navigationTitle("New Analysis")
        .task(id: model.providerID) {
            await model.refreshDynamicModelsIfNeeded()
        }
    }

    private var form: some View {
        Form {
            if !model.announcements.isEmpty {
                Section {
                    AnnouncementBanner(announcements: model.announcements)
                }
            }

            Section("Security") {
                HStack(spacing: 12) {
                    Text("Ticker")
                        .frame(width: 170, alignment: .leading)
                    TextField("SPY, 0700.HK, BTC-USD, GC=F", text: $model.ticker)
                        .textFieldStyle(.roundedBorder)
                        .font(.system(.body, design: .monospaced))
                        .autocorrectionDisabled()
                }
                if let error = model.tickerValidationError {
                    Label(error, systemImage: "exclamationmark.triangle.fill")
                        .font(.callout)
                        .foregroundStyle(.orange)
                }
                HStack {
                    Text("Detected asset")
                    Spacer()
                    StatusBadge(
                        text: model.assetType,
                        color: model.isCryptoTicker ? .purple : .blue
                    )
                }
                DatePicker(
                    "Analysis date",
                    selection: $model.analysisDate,
                    in: ...Date(),
                    displayedComponents: .date
                )
                .datePickerStyle(.field)
                Text("Dates after today are not allowed.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if let catalog = model.catalog {
                Section("Coverage") {
                    ForEach(catalog.analysts) { analyst in
                        Toggle(
                            isOn: Binding(
                                get: { model.selectedAnalysts.contains(analyst.id) },
                                set: { isOn in
                                    if isOn {
                                        model.selectedAnalysts.insert(analyst.id)
                                    } else {
                                        model.selectedAnalysts.remove(analyst.id)
                                    }
                                }
                            )
                        ) {
                            HStack(spacing: 8) {
                                Text(analyst.name)
                                if model.isCryptoTicker && analyst.id == "fundamentals" {
                                    Text("not available for crypto")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                        .disabled(model.isCryptoTicker && analyst.id == "fundamentals")
                    }
                    if model.orderedSelectedAnalysts.isEmpty {
                        Text("Select at least one analyst.")
                            .font(.callout)
                            .foregroundStyle(.orange)
                    }
                    Picker("Research depth", selection: $model.researchDepth) {
                        ForEach(catalog.depthOptions) { option in
                            Text("\(option.label) · \(option.value) round\(option.value == 1 ? "" : "s")")
                                .tag(option.value)
                        }
                    }
                    Picker("Output language", selection: $model.outputLanguage) {
                        ForEach(catalog.languages, id: \.self) { language in
                            Text(language).tag(language)
                        }
                        Text("Custom…").tag("Custom…")
                    }
                    if model.outputLanguage == "Custom…" {
                        TextField("Custom language", text: $model.customLanguage)
                            .textFieldStyle(.roundedBorder)
                    }
                }

                Section("LLM provider") {
                    Picker("Provider", selection: $model.providerID) {
                        ForEach(catalog.providers) { provider in
                            Text(provider.name).tag(provider.id)
                        }
                    }
                    if let provider = model.selectedProvider {
                        ModelFieldRow(title: "Quick-thinking model", provider: provider, mode: "quick")
                        ModelFieldRow(title: "Deep-thinking model", provider: provider, mode: "deep")

                        if !provider.fields.isEmpty {
                            VStack(alignment: .leading, spacing: 9) {
                                Text("Provider settings")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.secondary)
                                ProviderFieldsEditor(provider: provider)
                            }
                        }

                        if provider.id == "ollama" {
                            localOllamaSummary
                        }

                        if let env = provider.keyEnv {
                            keySummary(provider: provider, env: env)
                        }

                        if ["google", "openai", "anthropic"].contains(provider.id) {
                            ReasoningControlsView(provider: provider)
                        }
                    }
                }

                Section("Persistence") {
                    Toggle("Enable checkpoint resume", isOn: $model.checkpointEnabled)
                    Text("Checkpoints let an interrupted run resume from its last successful step. They are cleared after a successful run.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    HStack {
                        Button("Clear Checkpoints…") { model.requestClearCheckpoints() }
                        Spacer()
                    }
                }
            }

            Section("Ready") {
                if model.validationMessages.isEmpty {
                    Label("Ready to run", systemImage: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                } else {
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(Array(model.validationMessages.enumerated()), id: \.offset) { _, message in
                            Label(message, systemImage: "exclamationmark.triangle.fill")
                                .font(.callout)
                                .foregroundStyle(.orange)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }
        }
        .formStyle(.grouped)
        .safeAreaInset(edge: .bottom) {
            HStack(spacing: 12) {
                if let firstIssue = model.validationMessages.first {
                    Label(
                        firstIssue,
                        systemImage: "exclamationmark.triangle.fill"
                    )
                    .foregroundStyle(.orange)
                    .lineLimit(1)
                }
                Spacer()
                Button("Reset Form") { model.newAnalysis() }
                    .buttonStyle(.bordered)
                Button {
                    model.startAnalysis()
                } label: {
                    Label("Run Analysis", systemImage: "play.fill")
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(!model.canStartAnalysis)
                .help(model.canStartAnalysis ? "Run the analysis" : "Complete the required fields first")
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 10)
            .background(.bar)
        }
    }

    @ViewBuilder
    private var localOllamaSummary: some View {
        HStack(spacing: 8) {
            Circle()
                .fill(localStatusColor)
                .frame(width: 8, height: 8)
                .accessibilityHidden(true)
            Text(localStatusText)
                .font(.callout)
                .foregroundStyle(.secondary)
            Spacer()
            Button("Refresh") {
                Task { await model.refreshLocalOllama() }
            }
            .disabled(model.isRefreshingLocalModels)
            Button("Open Ollama") { Platform.openOllama() }
                .buttonStyle(.link)
        }
    }

    private var localStatusColor: Color {
        switch model.localOllamaOnline {
        case .some(true): return .green
        case .some(false): return .orange
        case .none: return .secondary
        }
    }

    private var localStatusText: String {
        switch model.localOllamaOnline {
        case .some(true): return "Ollama is running · \(model.localOllamaModels.count) model(s)"
        case .some(false): return "Ollama is not answering at the configured endpoint"
        case .none: return "Checking Ollama…"
        }
    }

    @ViewBuilder
    private func keySummary(provider: ProviderInfo, env: String) -> some View {
        let saved = model.savedKeys[env] == true
        let environment = model.keyFromEnvironmentOnly(for: provider)
        let available = saved || environment
        let color: Color = available ? .green : (provider.requiresKey ? .orange : .secondary)
        let status: String = saved
            ? "Key saved in Keychain"
            : environment
                ? "Using key from environment or .env"
                : (provider.requiresKey ? "API key required" : "API key optional")
        HStack(spacing: 8) {
            Image(systemName: available ? "key.fill" : "key")
                .foregroundStyle(color)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(status)
                    .font(.callout)
                Text(env)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
            }
            Spacer()
            Button("Manage") { model.destination = .providers }
        }
    }

}
