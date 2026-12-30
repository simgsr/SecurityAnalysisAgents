import Foundation

/// Small JSON value used for tool-call arguments whose shape varies by tool.
enum JSONValue: Codable, Equatable {
    case string(String)
    case number(Double)
    case bool(Bool)
    case object([String: JSONValue])
    case array([JSONValue])
    case null

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            self = .null
        } else if let value = try? container.decode(Bool.self) {
            self = .bool(value)
        } else if let value = try? container.decode(Double.self) {
            self = .number(value)
        } else if let value = try? container.decode(String.self) {
            self = .string(value)
        } else if let value = try? container.decode([JSONValue].self) {
            self = .array(value)
        } else if let value = try? container.decode([String: JSONValue].self) {
            self = .object(value)
        } else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Unsupported JSON value")
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .string(let value): try container.encode(value)
        case .number(let value): try container.encode(value)
        case .bool(let value): try container.encode(value)
        case .object(let value): try container.encode(value)
        case .array(let value): try container.encode(value)
        case .null: try container.encodeNil()
        }
    }

    var prettyText: String {
        switch self {
        case .string(let value): return value
        case .number(let value): return value.formatted()
        case .bool(let value): return value ? "true" : "false"
        case .null: return "—"
        case .object, .array:
            if let data = try? JSONEncoder().encode(self),
               let text = String(data: data, encoding: .utf8) {
                return text
            }
            return "—"
        }
    }
}

struct BridgeEvent: Decodable, Equatable {
    let type: String
    let message: String?
    let role: String?
    let content: String?
    let section: String?
    let name: String?
    let args: JSONValue?
    let stats: BridgeStats?
    let elapsed: Double?
    let sections: [String]?
    let finalState: FinalState?
    let decision: String?
    let runDirectory: String?
    let resuming: Bool?
    let step: Int?
    let ticker: String?
    let analysisDate: String?
    let provider: String?
    let quickModel: String?
    let deepModel: String?
    let analysts: [String]?
    let researchDepth: Int?
    let checkpoint: Bool?
    let outputLanguage: String?
    let stage: String?
    let detail: String?
    let research: ResearchResult?
}

struct ModelsResponse: Decodable {
    let available: Bool?
    let models: [ModelOption]
    let message: String?
}

struct LocalModelsResponse: Decodable {
    let online: Bool
    let baseURL: String
    let models: [String]
    let message: String?
}

struct ClearCheckpointsResponse: Decodable {
    let cleared: Int
}

struct LatestReportResponse: Decodable {
    let schemaVersion: Int?
    let ok: Bool
    let ticker: String?
    let analysisDate: String?
    let finalState: FinalState?
    let decision: String?
    let runDirectory: String?
    let message: String?
    let modifiedAt: String?
}
