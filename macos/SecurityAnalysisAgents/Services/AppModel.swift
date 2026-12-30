import AppKit
import Combine
import Foundation
import Security

enum Destination: String, CaseIterable, Identifiable, Hashable {
    case analysis = "Analyze"
    case research = "Research"
    case providers = "Providers"
    case run = "Run"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .analysis: return "chart.line.uptrend.xyaxis"
        case .research: return "building.columns"
        case .providers: return "key.horizontal"
        case .run: return "waveform.path.ecg"
        }
    }
}

enum RunPhase: Equatable {
    case idle
    case running
    case cancelling
    case completed
    case cancelled
    case failed

    var isActive: Bool { self == .running || self == .cancelling }
}

enum ConfirmationAction: Identifiable {
    case clearCheckpoints
    case resetSettings

    var id: String {
        switch self {
        case .clearCheckpoints: return "clearCheckpoints"
        case .resetSettings: return "resetSettings"
        }
    }
}

struct RunMessage: Identifiable, Equatable {
    let id = UUID()
    let role: String
    let content: String
    let createdAt = Date()
}

struct RunToolCall: Identifiable, Equatable {
    let id = UUID()
    let name: String
    let args: String
}

@MainActor
final class AppModel: ObservableObject {
    static weak var shared: AppModel?

    private static let settingsKey = "com.simgsr.SecurityAnalysisAgents.settings.v1"
    private static let fallbackAnnouncement = "For more information, please visit https://github.com/TauricResearch"

    // MARK: Navigation and engine

    @Published var destination: Destination = .analysis
    @Published var catalog: ProviderCatalog?
    @Published var engineRoot: URL?
    @Published var engineError: String?
    @Published var catalogError: String?
    @Published var isBootstrapping = true
    @Published var engineSlowHint = false
    @Published var enginePath: String = "" {
        didSet { persist() }
    }

    // MARK: Analysis draft

    @Published var ticker: String = "SPY" {
        didSet {
            if isCryptoTicker && selectedAnalysts.contains("fundamentals") {
                selectedAnalysts.remove("fundamentals")
            }
            persist()
        }
    }
    @Published var analysisDate: Date = Calendar.current.startOfDay(for: Date())
    @Published var outputLanguage: String = "English" {
        didSet { persist() }
    }
    @Published var customLanguage: String = "" {
        didSet { persist() }
    }
    @Published var selectedAnalysts: Set<String> = ["market", "social", "news", "fundamentals"] {
        didSet { persist() }
    }
    @Published var researchDepth: Int = 1 {
        didSet { persist() }
    }
    @Published var checkpointEnabled: Bool = false {
        didSet { persist() }
    }
    @Published var googleThinkingLevel: String = "high" {
        didSet { persist() }
    }
    @Published var openaiReasoningEffort: String = "medium" {
        didSet { persist() }
    }
    @Published var anthropicEffort: String = "high" {
        didSet { persist() }
    }

    // MARK: Providers and keys

    @Published var providerID: String = "ollama" {
        didSet { persist() }
    }
    @Published var providerPreferences: [String: ProviderPreference] = [:] {
        didSet { persist() }
    }
    @Published var savedKeys: [String: Bool] = [:]
    @Published var keyFeedback: [String: String] = [:]
    @Published var localOllamaOnline: Bool?
    @Published var localOllamaModels: [String] = []
    @Published var localModelMessage: String?
    @Published var isRefreshingLocalModels = false
    @Published var ollamaCloudModels: [ModelOption] = []
    @Published var ollamaCloudMessage: String?
    @Published var isRefreshingOllamaCloud = false
    @Published var openRouterModels: [ModelOption] = []
    @Published var openRouterMessage: String?
    @Published var isRefreshingOpenRouter = false
    @Published var statusMessage: String?
    @Published var confirmation: ConfirmationAction?

    // MARK: Run state

    @Published var runPhase: RunPhase = .idle
    @Published var runTicker: String = ""
    @Published var runDate: String = ""
    @Published var runProviderName: String = ""
    @Published var runMessages: [RunMessage] = []
    @Published var runToolCalls: [RunToolCall] = []
    @Published var runReports: [String: String] = [:]
    @Published var runSections: [String] = []
    @Published var runStats: BridgeStats = .zero
    @Published var runElapsed: Double = 0
    @Published var runError: String?
    @Published var runFinalState: FinalState?
    @Published var runDecision: String?
    @Published var runDirectory: String?
    @Published var runFinishedAt: Date?
    @Published var runLoadedFromDisk = false
    @Published var isLoadingSavedReport = false
    @Published var saveFeedback: String?
    @Published var isSavingReport = false
    @Published var isExporting = false

    // MARK: Announcements

    @Published var announcements: [String] = []
    @Published var announcementsNeedAttention = false
    @Published var announcementAcknowledged = true

    private var runProcess: Process?
    private var runTask: Task<Void, Never>?
    private var sharePicker: NSSharingServicePicker?
    private var hasBootstrapped = false
    private var suppressPersist = false

    init() {
        Self.shared = self
        loadSettings()
    }

    // MARK: Persistence

    private struct PersistedSettings: Codable {
        var ticker: String
        var outputLanguage: String
        var customLanguage: String
        var selectedAnalysts: [String]
        var researchDepth: Int
        var checkpointEnabled: Bool
        var providerID: String
        var providerPreferences: [String: ProviderPreference]
        var googleThinkingLevel: String
        var openaiReasoningEffort: String
        var anthropicEffort: String
        var enginePath: String
    }

    private func loadSettings() {
        guard let data = UserDefaults.standard.data(forKey: Self.settingsKey),
              let saved = try? JSONDecoder().decode(PersistedSettings.self, from: data) else {
            return
        }
        suppressPersist = true
        ticker = saved.ticker
        outputLanguage = saved.outputLanguage
        customLanguage = saved.customLanguage
        selectedAnalysts = Set(saved.selectedAnalysts)
        researchDepth = saved.researchDepth
        checkpointEnabled = saved.checkpointEnabled
        providerID = saved.providerID
        providerPreferences = saved.providerPreferences
        googleThinkingLevel = saved.googleThinkingLevel
        openaiReasoningEffort = saved.openaiReasoningEffort
        anthropicEffort = saved.anthropicEffort
        enginePath = saved.enginePath
        suppressPersist = false
    }

    private func persist() {
        guard !suppressPersist else { return }
        let saved = PersistedSettings(
            ticker: ticker,
            outputLanguage: outputLanguage,
            customLanguage: customLanguage,
            selectedAnalysts: selectedAnalysts.sorted(),
            researchDepth: researchDepth,
            checkpointEnabled: checkpointEnabled,
            providerID: providerID,
            providerPreferences: providerPreferences,
            googleThinkingLevel: googleThinkingLevel,
            openaiReasoningEffort: openaiReasoningEffort,
            anthropicEffort: anthropicEffort,
            enginePath: enginePath
        )
        if let data = try? JSONEncoder().encode(saved) {
            UserDefaults.standard.set(data, forKey: Self.settingsKey)
        }
    }

    var effectiveLanguage: String {
        if outputLanguage == "Custom…" {
            let value = customLanguage.trimmingCharacters(in: .whitespacesAndNewlines)
            return value.isEmpty ? "English" : value
        }
        return outputLanguage
    }

    // MARK: Bootstrap

    func bootstrap() async {
        guard !hasBootstrapped else { return }
        hasBootstrapped = true
        isBootstrapping = true
        async let announce: Void = loadAnnouncements()
        await refreshEngineAndCatalog()
        await announce
        isBootstrapping = false
    }

    func refreshEngineAndCatalog() async {
        isBootstrapping = true
        engineSlowHint = false
        let slowHint = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            guard !Task.isCancelled else { return }
            self?.engineSlowHint = true
        }
        defer {
            slowHint.cancel()
            engineSlowHint = false
            isBootstrapping = false
        }
        engineError = nil
        catalogError = nil
        engineRoot = EngineLocator.locate(savedPath: enginePath.isEmpty ? nil : enginePath)
        guard let root = engineRoot else {
            catalog = nil
            engineError = "Could not find the SecurityAnalysisAgents checkout. Choose the project folder, or run `make install` in the checkout and try again."
            return
        }
        guard EngineLocator.pythonURL(in: root) != nil else {
            catalog = nil
            engineError = "Found the project at \(root.path), but its Python environment is missing. Run `make install` in that folder, then Refresh."
            return
        }
        do {
            let data = try await BridgeClient.runCommand(engineRoot: root, command: "providers")
            let decoded = try JSONDecoder().decode(ProviderCatalog.self, from: data)
            catalog = decoded
            applyCatalogDefaults(decoded)
            loadSavedKeyPresence()
            Task { await self.refreshDynamicModelsIfNeeded() }
        } catch {
            catalog = nil
            catalogError = error.localizedDescription
        }
    }

    private func applyCatalogDefaults(_ decoded: ProviderCatalog) {
        if decoded.provider(id: providerID) == nil {
            providerID = decoded.provider(id: decoded.defaults.provider)?.id
                ?? decoded.providers.first?.id
                ?? "ollama"
        }
        let validAnalysts = Set(decoded.sortedAnalystIDs)
        selectedAnalysts = selectedAnalysts.intersection(validAnalysts)
        if selectedAnalysts.isEmpty {
            selectedAnalysts = validAnalysts
        }
        if !decoded.depthOptions.contains(where: { $0.value == researchDepth }) {
            researchDepth = decoded.defaults.researchDepth
        }
        if !decoded.languages.contains(outputLanguage) && outputLanguage != "Custom…" {
            outputLanguage = decoded.languages.contains(decoded.defaults.outputLanguage)
                ? decoded.defaults.outputLanguage
                : "English"
        }
    }

    private func loadSavedKeyPresence() {
        guard let catalog else { return }
        var presence: [String: Bool] = [:]
        for env in Set(catalog.providers.compactMap(\.keyEnv)) {
            let value = KeychainStore.read(account: env)?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            presence[env] = !value.isEmpty
        }
        savedKeys = presence
    }

    private func loadAnnouncements() async {
        guard let url = URL(string: "https://api.tauric.ai/v1/announcements") else { return }
        var request = URLRequest(url: url)
        request.timeoutInterval = 1.0
        struct Response: Decodable {
            let announcements: [String]?
            let require_attention: Bool?
        }
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                throw URLError(.badServerResponse)
            }
            let decoded = try JSONDecoder().decode(Response.self, from: data)
            announcements = (decoded.announcements ?? [Self.fallbackAnnouncement])
                .map(Self.nativeAnnouncement)
            announcementsNeedAttention = decoded.require_attention ?? false
        } catch {
            announcements = [Self.fallbackAnnouncement]
            announcementsNeedAttention = false
        }
        announcementAcknowledged = !announcementsNeedAttention
    }

    func chooseEngineFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.prompt = "Choose Project Folder"
        panel.message = "Choose the SecurityAnalysisAgents checkout that contains pyproject.toml and .venv."
        if panel.runModal() == .OK, let url = panel.url {
            enginePath = url.path
            Task { await refreshEngineAndCatalog() }
        }
    }

    func autoDetectEngine() {
        enginePath = ""
        Task { await refreshEngineAndCatalog() }
    }

    // MARK: Provider helpers

    var selectedProvider: ProviderInfo? {
        catalog?.provider(id: providerID)
    }

    func providerPreference(for provider: ProviderInfo) -> ProviderPreference {
        if let saved = providerPreferences[provider.id] {
            return saved
        }
        var defaultFields: [String: String] = [:]
        for field in provider.fields {
            if let value = field.defaultValue, !value.isEmpty {
                defaultFields[field.id] = value
            }
        }
        let defaultBackend: String?
        if provider.baseURLField != nil {
            defaultBackend = provider.defaultBaseURL ?? ""
        } else {
            defaultBackend = nil
        }
        return ProviderPreference(
            quickModel: provider.defaultQuickModel,
            deepModel: provider.defaultDeepModel,
            backendURL: defaultBackend,
            fieldValues: defaultFields
        )
    }

    func updateProviderPreference(for provider: ProviderInfo, _ change: (inout ProviderPreference) -> Void) {
        var preference = providerPreference(for: provider)
        change(&preference)
        providerPreferences[provider.id] = preference
    }

    func apiKeyAvailable(for provider: ProviderInfo) -> Bool {
        guard let env = provider.keyEnv else { return true }
        return savedKeys[env] == true || provider.keyAvailable
    }

    func keyFromEnvironmentOnly(for provider: ProviderInfo) -> Bool {
        guard let env = provider.keyEnv else { return false }
        return savedKeys[env] != true && provider.keyAvailable
    }

    func saveKey(env: String, value: String) -> Bool {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            keyFeedback[env] = "Enter a key before saving."
            return false
        }
        let status = KeychainStore.saveResult(trimmed, account: env)
        guard status == errSecSuccess else {
            keyFeedback[env] = KeychainStore.errorMessage(for: status)
            return false
        }
        savedKeys[env] = true
        keyFeedback[env] = "Saved to Keychain."
        return true
    }

    func removeKey(env: String) {
        KeychainStore.delete(account: env)
        savedKeys[env] = false
        keyFeedback[env] = "Removed from Keychain."
    }

    func environmentForRun(provider: ProviderInfo) -> [String: String] {
        var environment: [String: String] = [:]
        if let env = provider.keyEnv,
           let key = KeychainStore.read(account: env)?.trimmingCharacters(in: .whitespacesAndNewlines),
           !key.isEmpty {
            environment[env] = key
        }
        let preference = providerPreference(for: provider)
        for field in provider.fields where field.target == "env" {
            guard let env = field.env,
                  let value = preference.fieldValues[field.id]?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !value.isEmpty else { continue }
            environment[env] = value
        }
        return environment
    }

    // MARK: Ticker and validation

    var effectiveTicker: String {
        let trimmed = ticker.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        return trimmed.isEmpty ? "SPY" : trimmed
    }

    var tickerValidationError: String? {
        let value = ticker.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.isEmpty { return nil }
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "._-^="))
        if value.count > 32 || !value.unicodeScalars.allSatisfy({ allowed.contains($0) }) {
            return "Enter a valid ticker, for example SPY, 0700.HK, BTC-USD, or GC=F."
        }
        return nil
    }

    var isCryptoTicker: Bool {
        let value = effectiveTicker
        return ["-USD", "-USDT", "-USDC", "-BTC", "-ETH"].contains { value.hasSuffix($0) }
    }

    var assetType: String { isCryptoTicker ? "Crypto" : "Stock" }

    var orderedSelectedAnalysts: [String] {
        (catalog?.sortedAnalystIDs ?? []).filter { id in
            selectedAnalysts.contains(id) && !(isCryptoTicker && id == "fundamentals")
        }
    }

    var validationMessages: [String] {
        var issues: [String] = []
        if catalog == nil {
            issues.append("The provider catalog is not loaded. Check the Python engine above.")
        }
        if let tickerValidationError {
            issues.append(tickerValidationError)
        }
        if orderedSelectedAnalysts.isEmpty {
            issues.append("Select at least one analyst.")
        }
        guard let provider = selectedProvider else {
            issues.append("Select an LLM provider.")
            return issues
        }
        let preference = providerPreference(for: provider)
        if preference.quickModel.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            issues.append("Enter a quick-thinking model for \(provider.name).")
        }
        if preference.deepModel.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            issues.append("Enter a deep-thinking model for \(provider.name).")
        }
        if provider.requiresKey,
           let env = provider.keyEnv,
           !apiKeyAvailable(for: provider) {
            issues.append("\(provider.name) needs \(env). Add it under Providers.")
        }
        for field in provider.fields where field.required {
            if field.isRequestField {
                let value = preference.backendURL?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                if value.isEmpty {
                    issues.append("\(field.label) is required for \(provider.name).")
                } else if field.isURL && !Self.isHTTPURL(value) {
                    issues.append("\(field.label) must start with http:// or https://.")
                }
            } else {
                let value = preference.fieldValues[field.id]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                if value.isEmpty {
                    issues.append("\(field.label) is required for \(provider.name).")
                } else if field.isURL && !Self.isHTTPURL(value) {
                    issues.append("\(field.label) must start with http:// or https://.")
                }
            }
        }
        if provider.id == "openai_compatible",
           let value = preference.backendURL?.trimmingCharacters(in: .whitespacesAndNewlines),
           !value.isEmpty, !Self.isHTTPURL(value) {
            issues.append("Base URL must start with http:// or https://.")
        }
        if engineRoot == nil || EngineLocator.pythonURL(in: engineRoot ?? URL(fileURLWithPath: "/")) == nil {
            issues.append("The Python analysis engine is not ready. Run `make install` in the project folder and refresh.")
        }
        return issues
    }

    var canStartAnalysis: Bool {
        validationMessages.isEmpty && !runPhase.isActive
    }

    private static func isHTTPURL(_ value: String) -> Bool {
        guard let url = URL(string: value),
              let scheme = url.scheme?.lowercased(),
              (scheme == "http" || scheme == "https"),
              url.host != nil else { return false }
        return true
    }

    // MARK: Request / run

    func buildRequest() -> AnalysisRequest? {
        guard let provider = selectedProvider else { return nil }
        let preference = providerPreference(for: provider)
        let backend = preference.backendURL?.trimmingCharacters(in: .whitespacesAndNewlines)
        return AnalysisRequest(
            ticker: effectiveTicker,
            analysisDate: Self.dateString(analysisDate),
            outputLanguage: effectiveLanguage,
            analysts: orderedSelectedAnalysts,
            researchDepth: researchDepth,
            llmProvider: provider.id,
            backendURL: (backend?.isEmpty ?? true) ? nil : backend,
            quickThinkLLM: preference.quickModel.trimmingCharacters(in: .whitespacesAndNewlines),
            deepThinkLLM: preference.deepModel.trimmingCharacters(in: .whitespacesAndNewlines),
            checkpoint: checkpointEnabled,
            googleThinkingLevel: provider.id == "google" ? googleThinkingLevel : nil,
            openaiReasoningEffort: provider.id == "openai" ? openaiReasoningEffort : nil,
            anthropicEffort: provider.id == "anthropic" ? anthropicEffort : nil
        )
    }

    func startAnalysis() {
        guard !runPhase.isActive else { return }
        let issues = validationMessages
        guard issues.isEmpty,
              let root = engineRoot,
              EngineLocator.pythonURL(in: root) != nil,
              let provider = selectedProvider,
              let request = buildRequest(),
              let data = try? JSONEncoder().encode(request) else {
            runPhase = .failed
            runError = issues.isEmpty ? "Could not prepare the analysis request." : issues.joined(separator: "\n")
            destination = .run
            return
        }
        resetRunState()
        runTicker = request.ticker
        runDate = request.analysisDate
        runProviderName = provider.name
        runPhase = .running
        destination = .run
        let environment = environmentForRun(provider: provider)
        runTask?.cancel()
        runTask = Task { [weak self] in
            await self?.executeRun(engineRoot: root, requestData: data, environment: environment)
        }
    }

    private func executeRun(engineRoot: URL, requestData: Data, environment: [String: String]) async {
        do {
            let result = try await BridgeClient.stream(
                engineRoot: engineRoot,
                requestData: requestData,
                extraEnvironment: environment,
                onProcessStarted: { [weak self] process in
                    self?.runProcess = process
                },
                onEvent: { [weak self] event in
                    self?.handle(event)
                }
            )
            runProcess = nil
            if runPhase == .running {
                if result.status == 0 {
                    runPhase = .completed
                } else {
                    runPhase = .failed
                    let detail = result.stderr.trimmingCharacters(in: .whitespacesAndNewlines)
                    runError = detail.isEmpty
                        ? "The analysis engine exited with code \(result.status)."
                        : detail
                }
            } else if runPhase == .cancelling {
                runPhase = .cancelled
                runError = runError ?? "Analysis cancelled."
            }
        } catch {
            runProcess = nil
            if runPhase == .cancelling {
                runPhase = .cancelled
            } else {
                runPhase = .failed
                runError = error.localizedDescription
            }
        }
    }

    private func handle(_ event: BridgeEvent) {
        switch event.type {
        case "started":
            if let ticker = event.ticker { runTicker = ticker }
            if let date = event.analysisDate { runDate = date }
            if let provider = event.provider {
                runProviderName = catalog?.provider(id: provider)?.name ?? provider
            }
            runPhase = .running
        case "checkpoint":
            if let resuming = event.resuming, resuming, let step = event.step {
                runMessages.append(RunMessage(role: "System", content: "Resuming from checkpoint step \(step)."))
            } else {
                runMessages.append(RunMessage(role: "System", content: "Starting fresh analysis."))
            }
        case "message":
            if let content = event.content, !content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                runMessages.append(RunMessage(role: event.role ?? "message", content: content))
                if runMessages.count > 240 {
                    runMessages.removeFirst(runMessages.count - 240)
                }
            }
        case "tool_call":
            runToolCalls.append(
                RunToolCall(name: event.name ?? "tool", args: event.args?.prettyText ?? "")
            )
            if runToolCalls.count > 240 {
                runToolCalls.removeFirst(runToolCalls.count - 240)
            }
        case "report":
            if let section = event.section, let content = event.content {
                if runReports[section] != content {
                    runReports[section] = content
                }
                if !runSections.contains(section) {
                    runSections.append(section)
                }
            }
        case "progress":
            if let stats = event.stats, stats != runStats { runStats = stats }
            if let elapsed = event.elapsed, elapsed != runElapsed { runElapsed = elapsed }
            if let sections = event.sections, sections != runSections { runSections = sections }
        case "complete":
            runFinalState = event.finalState
            runDecision = event.decision
            if let stats = event.stats { runStats = stats }
            if let elapsed = event.elapsed { runElapsed = elapsed }
            runDirectory = event.runDirectory
            if let final = event.finalState {
                for (section, content) in final.reportValues {
                    runReports[section.rawValue] = content
                    if !runSections.contains(section.rawValue) {
                        runSections.append(section.rawValue)
                    }
                }
            }
            runPhase = .completed
            runFinishedAt = Date()
        case "cancelled":
            runPhase = .cancelled
            runError = event.message ?? "Analysis cancelled."
            runFinishedAt = Date()
        case "error":
            runPhase = .failed
            runError = event.message ?? "Analysis failed."
            runFinishedAt = Date()
        default:
            break
        }
    }

    func stopAnalysis() {
        guard runPhase.isActive, let process = runProcess else { return }
        if runPhase == .running {
            runPhase = .cancelling
        }
        process.interrupt()
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
            if process.isRunning {
                process.terminate()
            }
        }
    }

    func retryAnalysis() {
        guard !runPhase.isActive else { return }
        startAnalysis()
    }

    private func resetRunState() {
        runMessages = []
        runToolCalls = []
        runReports = [:]
        runSections = []
        runStats = .zero
        runElapsed = 0
        runError = nil
        runFinalState = nil
        runDecision = nil
        runDirectory = nil
        runFinishedAt = nil
        runLoadedFromDisk = false
        saveFeedback = nil
    }

    var isRunning: Bool { runPhase.isActive }

    /// Bring the most recent state log back into the Run screen. The engine
    /// writes every completed run to disk; a relaunch should not make a
    /// finished report unreachable.
    func loadLatestReport() async {
        guard let root = engineRoot, EngineLocator.pythonURL(in: root) != nil else {
            saveFeedback = "The Python engine is not ready."
            return
        }
        isLoadingSavedReport = true
        defer { isLoadingSavedReport = false }
        do {
            let data = try await BridgeClient.runCommand(
                engineRoot: root,
                command: "latest-report"
            )
            let response = try JSONDecoder().decode(LatestReportResponse.self, from: data)
            guard response.ok, let final = response.finalState else {
                saveFeedback = response.message ?? "No saved report was found yet."
                return
            }
            resetRunState()
            runFinalState = final
            runTicker = response.ticker ?? final.companyOfInterest ?? "Report"
            runDate = response.analysisDate ?? final.tradeDate ?? ""
            runDecision = response.decision
            runDirectory = response.runDirectory
            runPhase = .completed
            runLoadedFromDisk = true
            for (section, content) in final.reportValues {
                runReports[section.rawValue] = content
                if !runSections.contains(section.rawValue) {
                    runSections.append(section.rawValue)
                }
            }
            destination = .run
            saveFeedback = "Opened the most recent saved report from disk."
        } catch {
            saveFeedback = "Could not open the saved report: \(error.localizedDescription)"
        }
    }

    // MARK: Export, copy, share

    var hasExportableReport: Bool {
        runFinalState != nil || !runReports.isEmpty
    }

    func currentExportDocument() -> ReportExportDocument? {
        let sections = ReportSection.allCases.compactMap { section -> ReportExportSection? in
            guard let content = runReports[section.rawValue],
                  !content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
            return ReportExportSection(id: section.rawValue, title: section.title, markdown: content)
        }
        guard !sections.isEmpty else { return nil }
        return ReportExportDocument(
            ticker: runTicker.isEmpty ? "Report" : runTicker,
            analysisDate: runDate,
            provider: runProviderName,
            signal: runDecision,
            generatedAt: runFinishedAt ?? Date(),
            sections: sections
        )
    }

    func exportReport(_ format: ReportExportFormat) async {
        guard !isExporting, let document = currentExportDocument() else {
            saveFeedback = "There is no completed report to export yet."
            return
        }
        isExporting = true
        defer { isExporting = false }
        saveFeedback = "Preparing \(format.fileExtension.uppercased()) export…"
        do {
            if let url = try await ReportExporter.export(document: document, format: format) {
                saveFeedback = "Exported \(format.fileExtension.uppercased()) to \(url.path)"
            } else {
                saveFeedback = nil
            }
        } catch {
            saveFeedback = "Export failed: \(error.localizedDescription)"
        }
    }

    func copyReport() {
        guard let document = currentExportDocument() else {
            saveFeedback = "There is no completed report to copy yet."
            return
        }
        do {
            try ReportExporter.copy(document: document)
            saveFeedback = "Copied the report as rich text (headings, tables and emphasis) with a Markdown fallback."
        } catch {
            saveFeedback = "Copy failed: \(error.localizedDescription)"
        }
    }

    func copyReportMarkdown() {
        guard let document = currentExportDocument() else {
            saveFeedback = "There is no completed report to copy yet."
            return
        }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(document.combinedMarkdown, forType: .string)
        saveFeedback = "Copied the full report as Markdown."
    }

    func shareReport() async {
        guard !isExporting, let document = currentExportDocument() else {
            saveFeedback = "There is no completed report to share yet."
            return
        }
        isExporting = true
        defer { isExporting = false }
        saveFeedback = "Preparing the report to share…"
        do {
            let url = try await ReportExporter.sharePDFURL(for: document)
            guard let view = NSApp.keyWindow?.contentView ?? NSApp.windows.first(where: { $0.isVisible })?.contentView else {
                saveFeedback = ReportExportError.noWindow.localizedDescription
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
            saveFeedback = "Share sheet opened for \(url.lastPathComponent)."
        } catch {
            saveFeedback = "Share failed: \(error.localizedDescription)"
        }
    }

    // MARK: Save report

    func saveReport() async {
        guard let finalState = runFinalState, !runTicker.isEmpty, !isSavingReport else {
            saveFeedback = "No completed report is available to save."
            return
        }
        guard let root = engineRoot, EngineLocator.pythonURL(in: root) != nil else {
            saveFeedback = "The Python engine is not ready."
            return
        }
        let panel = NSSavePanel()
        panel.title = "Save Analysis Report"
        panel.prompt = "Save Report"
        panel.message = "Choose a folder name for the saved report tree."
        panel.nameFieldLabel = "Report folder:"
        let stamp = Self.timestampString(Date())
        panel.nameFieldStringValue = "\(runTicker)_\(stamp)"
        panel.canCreateDirectories = true
        let defaultRoot = root.appendingPathComponent("reports", isDirectory: true)
        try? FileManager.default.createDirectory(at: defaultRoot, withIntermediateDirectories: true)
        panel.directoryURL = defaultRoot
        guard panel.runModal() == .OK, let destination = panel.url else { return }

        isSavingReport = true
        defer { isSavingReport = false }
        do {
            let request = SaveReportRequest(
                finalState: finalState,
                ticker: runTicker,
                savePath: destination.path
            )
            let data = try JSONEncoder().encode(request)
            let output = try await BridgeClient.runCommand(
                engineRoot: root,
                command: "save-report",
                stdinData: data
            )
            let response = try JSONDecoder().decode(SaveReportResponse.self, from: output)
            if response.ok {
                saveFeedback = "Saved report to \(response.path ?? destination.path)"
            } else {
                saveFeedback = response.message ?? "Could not save the report."
            }
        } catch {
            saveFeedback = error.localizedDescription
        }
    }

    // MARK: Action helpers

    func requestClearCheckpoints() {
        confirmation = .clearCheckpoints
    }

    func requestResetSettings() {
        confirmation = .resetSettings
    }

    func perform(_ action: ConfirmationAction) async {
        confirmation = nil
        switch action {
        case .clearCheckpoints:
            await clearCheckpoints()
        case .resetSettings:
            resetAllSettings()
        }
    }

    func clearCheckpoints() async {
        guard let root = engineRoot else {
            statusMessage = "The Python engine is not ready."
            return
        }
        do {
            let output = try await BridgeClient.runCommand(engineRoot: root, command: "clear-checkpoints")
            let response = try JSONDecoder().decode(ClearCheckpointsResponse.self, from: output)
            statusMessage = "Cleared \(response.cleared) checkpoint(s)."
        } catch {
            statusMessage = error.localizedDescription
        }
    }

    func refreshLocalOllama() async {
        guard let root = engineRoot, let provider = catalog?.provider(id: "ollama") else { return }
        let base = providerPreference(for: provider).backendURL?.trimmingCharacters(in: .whitespacesAndNewlines)
        let url = (base?.isEmpty ?? true) ? (provider.defaultBaseURL ?? "http://localhost:11434/v1") : base!
        isRefreshingLocalModels = true
        defer { isRefreshingLocalModels = false }
        do {
            let output = try await BridgeClient.runCommand(
                engineRoot: root,
                command: "local-models",
                extraArguments: ["--base-url", url]
            )
            let response = try JSONDecoder().decode(LocalModelsResponse.self, from: output)
            localOllamaOnline = response.online
            localOllamaModels = response.models
            localModelMessage = response.message
            applyLocalOllamaDefaults(response.models)
        } catch {
            localOllamaOnline = false
            localOllamaModels = []
            localModelMessage = error.localizedDescription
        }
    }

    func startLocalOllama() async {
        guard let root = engineRoot, let provider = catalog?.provider(id: "ollama") else { return }
        let base = providerPreference(for: provider).backendURL?.trimmingCharacters(in: .whitespacesAndNewlines)
        let url = (base?.isEmpty ?? true) ? (provider.defaultBaseURL ?? "http://localhost:11434/v1") : base!
        isRefreshingLocalModels = true
        defer { isRefreshingLocalModels = false }
        do {
            let output = try await BridgeClient.runCommand(
                engineRoot: root,
                command: "start-ollama",
                extraArguments: ["--base-url", url]
            )
            let response = try JSONDecoder().decode(LocalModelsResponse.self, from: output)
            localOllamaOnline = response.online
            localOllamaModels = response.models
            localModelMessage = response.message
            applyLocalOllamaDefaults(response.models)
        } catch {
            localOllamaOnline = false
            localModelMessage = error.localizedDescription
        }
    }

    func pullLocalModel(_ model: String) async {
        guard let root = engineRoot, let provider = catalog?.provider(id: "ollama") else { return }
        let base = providerPreference(for: provider).backendURL?.trimmingCharacters(in: .whitespacesAndNewlines)
        let url = (base?.isEmpty ?? true) ? (provider.defaultBaseURL ?? "http://localhost:11434/v1") : base!
        isRefreshingLocalModels = true
        defer { isRefreshingLocalModels = false }
        do {
            let output = try await BridgeClient.runCommand(
                engineRoot: root,
                command: "pull-model",
                extraArguments: ["--model", model, "--base-url", url]
            )
            let response = try JSONDecoder().decode(PullModelResponse.self, from: output)
            localModelMessage = response.message ?? (response.ok ? "Model ready." : "Could not pull model.")
            await refreshLocalOllama()
        } catch {
            localModelMessage = error.localizedDescription
        }
    }

    func refreshOpenRouterModels() async {
        guard let root = engineRoot else { return }
        isRefreshingOpenRouter = true
        defer { isRefreshingOpenRouter = false }
        do {
            let output = try await BridgeClient.runCommand(engineRoot: root, command: "openrouter-models")
            let response = try JSONDecoder().decode(ModelsResponse.self, from: output)
            openRouterModels = response.models
            openRouterMessage = response.message ?? (response.models.isEmpty ? "No models returned." : nil)
        } catch {
            openRouterMessage = error.localizedDescription
        }
    }

    private func applyLocalOllamaDefaults(_ models: [String]) {
        guard let provider = catalog?.provider(id: "ollama"), !models.isEmpty else { return }
        var preference = providerPreference(for: provider)
        var changed = false
        let quick = preference.quickModel.trimmingCharacters(in: .whitespacesAndNewlines)
        if quick.isEmpty || quick.localizedCaseInsensitiveContains("cloud") {
            preference.quickModel = models[0]
            changed = true
        }
        let deep = preference.deepModel.trimmingCharacters(in: .whitespacesAndNewlines)
        if deep.isEmpty || deep.localizedCaseInsensitiveContains("cloud") {
            preference.deepModel = models.count > 1 ? models[1] : models[0]
            changed = true
        }
        if changed {
            providerPreferences[provider.id] = preference
        }
    }

    func refreshOllamaCloudModels() async {
        guard let root = engineRoot else { return }
        isRefreshingOllamaCloud = true
        defer { isRefreshingOllamaCloud = false }
        do {
            let output = try await BridgeClient.runCommand(
                engineRoot: root,
                command: "ollama-cloud-models"
            )
            let response = try JSONDecoder().decode(ModelsResponse.self, from: output)
            ollamaCloudModels = response.models
            ollamaCloudMessage = response.message
                ?? (response.models.isEmpty ? "No suitable cloud models returned." : nil)
        } catch {
            ollamaCloudMessage = error.localizedDescription
        }
    }

    func refreshDynamicModelsIfNeeded() async {
        switch selectedProvider?.id {
        case "ollama": await refreshLocalOllama()
        case "ollama_cloud": await refreshOllamaCloudModels()
        case "openrouter": await refreshOpenRouterModels()
        default: break
        }
    }

    // MARK: Draft actions

    func newAnalysis() {
        suppressPersist = true
        ticker = "SPY"
        analysisDate = Calendar.current.startOfDay(for: Date())
        outputLanguage = catalog?.defaults.outputLanguage ?? "English"
        customLanguage = ""
        selectedAnalysts = Set(catalog?.sortedAnalystIDs ?? ["market", "social", "news", "fundamentals"])
        researchDepth = catalog?.defaults.researchDepth ?? 1
        checkpointEnabled = catalog?.defaults.checkpoint ?? false
        suppressPersist = false
        persist()
        destination = .analysis
    }

    func resetAllSettings() {
        suppressPersist = true
        providerPreferences = [:]
        providerID = catalog?.defaults.provider ?? "ollama"
        googleThinkingLevel = "high"
        openaiReasoningEffort = "medium"
        anthropicEffort = "high"
        ticker = "SPY"
        analysisDate = Calendar.current.startOfDay(for: Date())
        selectedAnalysts = Set(catalog?.sortedAnalystIDs ?? ["market", "social", "news", "fundamentals"])
        researchDepth = catalog?.defaults.researchDepth ?? 1
        checkpointEnabled = catalog?.defaults.checkpoint ?? false
        outputLanguage = catalog?.defaults.outputLanguage ?? "English"
        customLanguage = ""
        suppressPersist = false
        persist()
        statusMessage = "Settings reset to defaults. API keys were kept."
    }

    // MARK: Lifecycle

    func shutdown() {
        if let process = runProcess, process.isRunning {
            process.terminate()
        }
        runTask?.cancel()
        runProcess = nil
    }

    // MARK: Formatting

    private static let isoDayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = .current
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()

    private static let timestampFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyyMMdd_HHmmss"
        return formatter
    }()

    static func dateString(_ date: Date) -> String {
        isoDayFormatter.string(from: date)
    }

    static func timestampString(_ date: Date) -> String {
        timestampFormatter.string(from: date)
    }

    /// The announcements service returns Rich-console markup; native Text
    /// should never show literal `[bold]` / `[link=…]` tags.
    private static func nativeAnnouncement(_ raw: String) -> String {
        var text = raw.replacingOccurrences(
            of: "\\[link=[^\\]]+\\](.*?)\\[/link\\]",
            with: "$1",
            options: .regularExpression
        )
        text = text.replacingOccurrences(
            of: "\\[/?[A-Za-z][^\\]]*\\]",
            with: "",
            options: .regularExpression
        )
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

struct PullModelResponse: Decodable {
    let ok: Bool
    let message: String?
}
