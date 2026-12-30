import Foundation

/// Request for the separate, long-horizon Equity Research workflow.
/// The trading `AnalysisRequest` stays untouched.
struct ResearchRequest: Encodable, Equatable {
    let ticker: String
    let analysisDate: String
    let horizonYears: Int
    let llmProvider: String
    let backendURL: String?
    let quickThinkLLM: String
    let deepThinkLLM: String
    let googleThinkingLevel: String?
    let openaiReasoningEffort: String?
    let anthropicEffort: String?

    enum CodingKeys: String, CodingKey {
        case ticker
        case analysisDate = "analysis_date"
        case horizonYears = "horizon_years"
        case llmProvider = "llm_provider"
        case backendURL = "backend_url"
        case quickThinkLLM = "quick_think_llm"
        case deepThinkLLM = "deep_think_llm"
        case googleThinkingLevel = "google_thinking_level"
        case openaiReasoningEffort = "openai_reasoning_effort"
        case anthropicEffort = "anthropic_effort"
    }
}

struct ResearchGate: Decodable, Equatable, Identifiable {
    let id: String
    let title: String
    let status: String
    let evidenceFor: String
    let evidenceAgainst: String
    let falsifier: String

    enum CodingKeys: String, CodingKey {
        case id, title, status, falsifier
        case evidenceFor = "evidence_for"
        case evidenceAgainst = "evidence_against"
    }

    var isMet: Bool { status == "MET" }
    var isConditional: Bool { status == "CONDITIONAL" }
    var isNotMet: Bool { status == "NOT MET" }
    var isUnresolved: Bool { status == "UNRESOLVED" }
}

struct ResearchScenario: Decodable, Equatable, Identifiable {
    var id: String { name }
    let name: String
    let growth: Double
    let valuePerShare: Double?
    let years: Int?
    let discountRate: Double?
    let terminalGrowth: Double?

    enum CodingKeys: String, CodingKey {
        case name, growth, years
        case valuePerShare = "value_per_share"
        case discountRate = "discount_rate"
        case terminalGrowth = "terminal_growth"
    }
}

struct ResearchValuation: Decodable, Equatable {
    let method: String
    let applicable: Bool
    let rationale: String?
    let currentPrice: Double?
    let priceDate: String?
    let conservativeValuePerShare: Double?
    let baseValuePerShare: Double?
    let scenarios: [ResearchScenario]
    let impliedGrowth: Double?
    let impliedGrowthStatus: String?
    let summary: String?

    enum CodingKeys: String, CodingKey {
        case method, applicable, rationale, scenarios, summary
        case currentPrice = "current_price"
        case priceDate = "price_date"
        case conservativeValuePerShare = "conservative_value_per_share"
        case baseValuePerShare = "base_value_per_share"
        case impliedGrowth = "implied_growth"
        case impliedGrowthStatus = "implied_growth_status"
    }
}

struct ResearchResult: Decodable, Equatable {
    let schemaVersion: Int?
    let ticker: String
    let company: String
    let asOf: String
    let evidenceCutoff: String?
    let priceDate: String?
    let horizonYears: Int
    let currency: String
    let verdict: String
    let decisionQuestion: String?
    let assumptions: [String]?
    let gates: [ResearchGate]
    let valuation: ResearchValuation
    let dataGaps: [String]
    let warnings: [String]?
    let evidenceCount: Int?
    let reportMarkdown: String
    let elapsed: Double?
    let generatedAt: String?

    enum CodingKeys: String, CodingKey {
        case schemaVersion = "schema_version"
        case ticker
        case company
        case asOf = "as_of"
        case evidenceCutoff = "evidence_cutoff"
        case priceDate = "price_date"
        case horizonYears = "horizon_years"
        case currency
        case verdict
        case decisionQuestion = "decision_question"
        case assumptions
        case gates
        case valuation
        case dataGaps = "data_gaps"
        case warnings
        case evidenceCount = "evidence_count"
        case reportMarkdown = "report_markdown"
        case elapsed
        case generatedAt = "generated_at"
    }

    var isCandidate: Bool { verdict == "CANDIDATE" }
    var isNoThesis: Bool { verdict == "NO THESIS" }
}

struct LatestResearchResponse: Decodable {
    let schemaVersion: Int?
    let ok: Bool
    let research: ResearchResult?
    let path: String?
    let message: String?
}
