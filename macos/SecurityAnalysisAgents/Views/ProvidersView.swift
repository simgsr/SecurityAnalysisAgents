import SwiftUI

struct ProvidersView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        Group {
            if let catalog = model.catalog {
                HSplitView {
                    providerList(catalog)
                        .frame(minWidth: 190, idealWidth: 240, maxWidth: 290)
                    detail
                        .frame(minWidth: 360, maxWidth: .infinity, maxHeight: .infinity)
                }
            } else if let message = model.engineError {
                EngineProblemView(message: message)
            } else if let message = model.catalogError {
                EngineProblemView(message: message)
            } else {
                ProgressView("Loading providers…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .navigationTitle("Providers & Keys")
    }

    private func providerList(_ catalog: ProviderCatalog) -> some View {
        List(selection: selection) {
            ForEach(["Local", "Cloud", "Custom"], id: \.self) { group in
                Section(group) {
                    ForEach(providers(in: group, catalog: catalog)) { provider in
                        ProviderListRow(provider: provider)
                            .tag(provider.id)
                    }
                }
            }
        }
        .listStyle(.sidebar)
        .safeAreaInset(edge: .bottom) {
            VStack(alignment: .leading, spacing: 8) {
                EngineStatusLine()
                HStack(spacing: 10) {
                    Button("Refresh") {
                        Task { await model.refreshEngineAndCatalog() }
                    }
                    Button("Choose Folder…") { model.chooseEngineFolder() }
                }
                .buttonStyle(.borderless)
                .font(.caption)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.bar)
        }
    }

    private func providers(in group: String, catalog: ProviderCatalog) -> [ProviderInfo] {
        catalog.providers.filter { $0.kindTitle == group }
    }

    private var selection: Binding<String?> {
        Binding(
            get: { Optional(model.providerID) },
            set: { newValue in
                if let newValue { model.providerID = newValue }
            }
        )
    }

    @ViewBuilder
    private var detail: some View {
        if let provider = model.selectedProvider {
            ProviderDetailView(provider: provider)
        } else {
            ContentUnavailableView(
                "Choose a provider",
                systemImage: "key.horizontal",
                description: Text("Select a provider from the list to configure its models and API key.")
            )
        }
    }
}

private struct ProviderListRow: View {
    @EnvironmentObject private var model: AppModel
    let provider: ProviderInfo

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .foregroundStyle(.secondary)
                .frame(width: 20)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(provider.name)
                    .lineLimit(1)
                Text(provider.vendor)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 4)
            if let env = provider.keyEnv {
                Image(systemName: model.savedKeys[env] == true ? "key.fill" : (provider.requiresKey && !model.apiKeyAvailable(for: provider) ? "exclamationmark.triangle.fill" : "key"))
                    .font(.caption)
                    .foregroundStyle(keyColor)
                    .accessibilityLabel(keyAccessibilityLabel)
            }
        }
        .padding(.vertical, 2)
    }

    private var icon: String {
        switch provider.id {
        case "ollama": return "desktopcomputer"
        case "ollama_cloud": return "cloud"
        case "google": return "sparkle"
        case "openai": return "circle.hexagongrid"
        case "anthropic": return "a.circle"
        case "azure": return "square.grid.2x2"
        case "bedrock": return "shippingbox"
        case "openai_compatible": return "point.3.connected.trianglepath.dotted"
        default: return "cloud"
        }
    }

    private var keyColor: Color {
        if provider.requiresKey && !model.apiKeyAvailable(for: provider) { return .orange }
        if let env = provider.keyEnv, model.savedKeys[env] == true { return .green }
        return .secondary
    }

    private var keyAccessibilityLabel: String {
        if let env = provider.keyEnv, model.savedKeys[env] == true { return "API key saved in Keychain" }
        if provider.requiresKey && !model.apiKeyAvailable(for: provider) { return "API key required" }
        return "API key available"
    }
}

struct ProviderDetailView: View {
    @EnvironmentObject private var model: AppModel
    let provider: ProviderInfo

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                header
                if provider.id == "ollama" {
                    localOllamaCard
                }
                if let env = provider.keyEnv {
                    KeyEntryView(provider: provider, env: env)
                }
                modelsCard
                if !provider.fields.isEmpty {
                    SettingsCard("Provider settings", icon: "slider.horizontal.3") {
                        ProviderFieldsEditor(provider: provider)
                    }
                }
                if ["google", "openai", "anthropic"].contains(provider.id) {
                    SettingsCard("Reasoning", icon: "brain") {
                        ReasoningControlsView(provider: provider)
                    }
                }
            }
            .padding(24)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .task(id: provider.id) {
            await model.refreshDynamicModelsIfNeeded()
        }
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: providerIcon)
                .font(.system(size: 30))
                .foregroundStyle(.tint)
                .frame(width: 42)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 5) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(provider.name)
                        .font(.title2.weight(.semibold))
                    StatusBadge(
                        text: provider.kindTitle,
                        color: provider.isLocal ? .green : (provider.isCompatible ? .purple : .blue)
                    )
                }
                Text(provider.vendor)
                    .foregroundStyle(.secondary)
                Text(provider.summary)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
    }

    private var providerIcon: String {
        switch provider.id {
        case "ollama": return "desktopcomputer"
        case "ollama_cloud": return "cloud"
        case "google": return "sparkle"
        case "openai": return "circle.hexagongrid"
        case "anthropic": return "a.circle"
        case "azure": return "square.grid.2x2"
        case "bedrock": return "shippingbox"
        case "openai_compatible": return "point.3.connected.trianglepath.dotted"
        default: return "cloud"
        }
    }

    private var quickModel: String {
        model.providerPreference(for: provider).quickModel
    }

    private var deepModel: String {
        model.providerPreference(for: provider).deepModel
    }

    private var modelsCard: some View {
        SettingsCard("Models", icon: "cube") {
            ModelFieldRow(title: "Quick-thinking model", provider: provider, mode: "quick")
            ModelFieldRow(title: "Deep-thinking model", provider: provider, mode: "deep")
            if provider.id == "ollama" {
                HStack(spacing: 10) {
                    Button("Pull Quick Model") {
                        Task { await model.pullLocalModel(quickModel) }
                    }
                    .disabled(!canPull(quickModel) || model.isRefreshingLocalModels)
                    Button("Pull Deep Model") {
                        Task { await model.pullLocalModel(deepModel) }
                    }
                    .disabled(!canPull(deepModel) || model.isRefreshingLocalModels)
                    Spacer()
                }
                .buttonStyle(.bordered)
                Text("Showing every local, tool-capable chat model from Ollama; cloud and embedding models are hidden.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            if provider.id == "ollama_cloud" {
                HStack(spacing: 10) {
                    Button("Refresh Ollama Cloud Models") {
                        Task { await model.refreshOllamaCloudModels() }
                    }
                    .disabled(model.isRefreshingOllamaCloud)
                    if model.isRefreshingOllamaCloud {
                        ProgressView().controlSize(.small)
                    }
                    Spacer()
                }
                .buttonStyle(.bordered)
                if let message = model.ollamaCloudMessage {
                    Text(message)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Text("Showing available Ollama Cloud models that support completion and tool calling.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            if provider.id == "openrouter" {
                HStack(spacing: 10) {
                    Button("Refresh OpenRouter Models") {
                        Task { await model.refreshOpenRouterModels() }
                    }
                    .disabled(model.isRefreshingOpenRouter)
                    if model.isRefreshingOpenRouter {
                        ProgressView().controlSize(.small)
                    }
                    Spacer()
                }
                .buttonStyle(.bordered)
                if let message = model.openRouterMessage {
                    Text(message)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private var localOllamaCard: some View {
        SettingsCard("Ollama on this Mac", icon: "desktopcomputer") {
            HStack(spacing: 8) {
                Circle()
                    .fill(localStatusColor)
                    .frame(width: 8, height: 8)
                    .accessibilityHidden(true)
                Text(localStatusText)
                    .foregroundStyle(.secondary)
                Spacer()
                if model.isRefreshingLocalModels {
                    ProgressView().controlSize(.small)
                }
            }
            HStack(spacing: 10) {
                Button("Refresh Models") {
                    Task { await model.refreshLocalOllama() }
                }
                .disabled(model.isRefreshingLocalModels)
                if model.localOllamaOnline == false {
                    Button("Start Ollama") {
                        Task { await model.startLocalOllama() }
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(model.isRefreshingLocalModels)
                }
                Button("Open Ollama") { Platform.openOllama() }
                Spacer()
            }
            .buttonStyle(.bordered)
            if let message = model.localModelMessage, !message.isEmpty {
                Text(message)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
            }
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
        case .some(true): return "Running · \(model.localOllamaModels.count) model(s) installed"
        case .some(false): return "Not answering at the configured endpoint"
        case .none: return "Checking local Ollama…"
        }
    }

    private func canPull(_ modelID: String) -> Bool {
        let value = modelID.trimmingCharacters(in: .whitespacesAndNewlines)
        return !value.isEmpty && !value.localizedCaseInsensitiveContains("cloud")
    }
}

struct KeyEntryView: View {
    @EnvironmentObject private var model: AppModel
    let provider: ProviderInfo
    let env: String

    @State private var draft = ""
    @State private var confirmRemove = false

    private var saved: Bool { model.savedKeys[env] == true }
    private var environmentOnly: Bool { model.keyFromEnvironmentOnly(for: provider) }
    private var available: Bool { saved || environmentOnly }

    var body: some View {
        SettingsCard(provider.keyLabel, icon: "key") {
            HStack(alignment: .firstTextBaseline) {
                Text(provider.keyHint.isEmpty ? env : provider.keyHint)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Text(statusText)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(statusColor)
            }
            if provider.keyOptional {
                Text("Optional: leave empty for a local/keyless endpoint.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            HStack(spacing: 8) {
                SecureField("API key", text: $draft)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(.body, design: .monospaced))
                    .autocorrectionDisabled()
                Button("Paste") {
                    if let pasted = Platform.pastedText?.trimmingCharacters(in: .whitespacesAndNewlines),
                       !pasted.isEmpty {
                        draft = pasted
                    }
                }
                .buttonStyle(.bordered)
                .accessibilityLabel("Paste \(provider.keyLabel)")
            }
            HStack(spacing: 10) {
                Button("Save Key") {
                    if model.saveKey(env: env, value: draft) {
                        draft = ""
                    }
                }
                .buttonStyle(.borderedProminent)
                .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                if let url = provider.keyURLValue {
                    Button("Get API Key") {
                        Platform.open(url)
                    }
                    .buttonStyle(.bordered)
                    .help("Open \(url.absoluteString)")
                }

                Spacer()
                if saved {
                    Button("Remove Key", role: .destructive) {
                        confirmRemove = true
                    }
                    .buttonStyle(.bordered)
                }
            }
            if let feedback = model.keyFeedback[env] {
                Text(feedback)
                    .font(.caption)
                    .foregroundStyle(feedbackColor(feedback))
                    .fixedSize(horizontal: false, vertical: true)
            }
            if environmentOnly {
                Text("Using a key from the environment or .env. A Keychain key takes precedence.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Text("Account: \(env)")
                .font(.caption2)
                .foregroundStyle(.tertiary)
                .textSelection(.enabled)
        }
        .alert("Remove saved \(provider.keyLabel)?", isPresented: $confirmRemove) {
            Button("Remove", role: .destructive) {
                model.removeKey(env: env)
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This removes the key from Keychain. A key in environment or .env is unaffected.")
        }
    }

    private var statusText: String {
        if saved { return "Saved in Keychain" }
        if environmentOnly { return "From environment / .env" }
        return provider.requiresKey ? "Required" : "Optional"
    }

    private var statusColor: Color {
        if available { return .green }
        return provider.requiresKey ? .orange : .secondary
    }

    private func feedbackColor(_ message: String) -> Color {
        if message.localizedCaseInsensitiveContains("saved") || message.localizedCaseInsensitiveContains("removed") {
            return .green
        }
        return .orange
    }
}
