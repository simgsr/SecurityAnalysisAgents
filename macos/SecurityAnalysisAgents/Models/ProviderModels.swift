import Foundation

struct ProviderCatalog: Codable, Equatable {
    let schemaVersion: Int
    let providers: [ProviderInfo]
    let defaults: CatalogDefaults
    let languages: [String]
    let analysts: [AnalystOption]
    let depthOptions: [DepthOption]

    func provider(id: String?) -> ProviderInfo? {
        guard let id else { return nil }
        return providers.first { $0.id == id }
    }

    var sortedAnalystIDs: [String] {
        analysts.map(\.id)
    }
}

struct CatalogDefaults: Codable, Equatable {
    let provider: String
    let quickModel: String
    let deepModel: String
    let researchDepth: Int
    let outputLanguage: String
    let checkpoint: Bool
}

struct AnalystOption: Codable, Equatable, Identifiable {
    let id: String
    let name: String
}

struct DepthOption: Codable, Equatable, Identifiable {
    let label: String
    let value: Int

    var id: Int { value }
}

struct ProviderInfo: Codable, Equatable, Identifiable {
    let id: String
    let name: String
    let vendor: String
    let kind: String
    let summary: String
    let requiresKey: Bool
    let keyOptional: Bool
    let keyEnv: String?
    let keyURL: String?
    let keyLabel: String
    let keyHint: String
    let keyAvailable: Bool
    let defaultBaseURL: String?
    let baseURLEnv: String?
    let requiresBaseURL: Bool
    let supportsCustomModel: Bool
    let models: ModelLists
    let defaultQuickModel: String
    let defaultDeepModel: String
    let fields: [ProviderField]

    var isLocal: Bool { kind == "local" }
    var isCompatible: Bool { kind == "compatible" }
    var kindTitle: String {
        switch kind {
        case "local": return "Local"
        case "cloud": return "Cloud"
        default: return "Custom"
        }
    }

    var keyURLValue: URL? {
        guard let keyURL, let url = URL(string: keyURL) else { return nil }
        return url
    }

    var baseURLField: ProviderField? {
        fields.first { $0.id == "base_url" }
    }

    func modelOptions(for mode: String) -> [ModelOption] {
        mode == "deep" ? models.deep : models.quick
    }
}

struct ModelLists: Codable, Equatable {
    let quick: [ModelOption]
    let deep: [ModelOption]
}

struct ModelOption: Codable, Equatable, Identifiable, Hashable {
    let label: String
    let value: String

    var id: String { value }
}

struct ProviderField: Codable, Equatable, Identifiable {
    let id: String
    let label: String
    let placeholder: String
    let required: Bool
    let kind: String
    let target: String
    let env: String?
    let defaultValue: String?

    enum CodingKeys: String, CodingKey {
        case id, label, placeholder, required, kind, target, env
        case defaultValue = "default"
    }

    var isRequestField: Bool { target == "request" }
    var isURL: Bool { kind == "url" }
}

/// A user's per-provider settings, persisted in UserDefaults (never secrets).
struct ProviderPreference: Codable, Equatable {
    var quickModel: String
    var deepModel: String
    var backendURL: String?
    var fieldValues: [String: String]

    init(quickModel: String = "", deepModel: String = "", backendURL: String? = nil, fieldValues: [String: String] = [:]) {
        self.quickModel = quickModel
        self.deepModel = deepModel
        self.backendURL = backendURL
        self.fieldValues = fieldValues
    }
}
