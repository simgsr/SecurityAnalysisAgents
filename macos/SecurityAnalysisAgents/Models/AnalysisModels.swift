import Foundation

struct AnalysisRequest: Encodable, Equatable {
    let ticker: String
    let analysisDate: String
    let outputLanguage: String
    let analysts: [String]
    let researchDepth: Int
    let llmProvider: String
    let backendURL: String?
    let quickThinkLLM: String
    let deepThinkLLM: String
    let checkpoint: Bool
    let googleThinkingLevel: String?
    let openaiReasoningEffort: String?
    let anthropicEffort: String?

    enum CodingKeys: String, CodingKey {
        case ticker, analysts, checkpoint
        case analysisDate = "analysis_date"
        case outputLanguage = "output_language"
        case researchDepth = "research_depth"
        case llmProvider = "llm_provider"
        case backendURL = "backend_url"
        case quickThinkLLM = "quick_think_llm"
        case deepThinkLLM = "deep_think_llm"
        case googleThinkingLevel = "google_thinking_level"
        case openaiReasoningEffort = "openai_reasoning_effort"
        case anthropicEffort = "anthropic_effort"
    }
}

struct SaveReportRequest: Encodable {
    let finalState: FinalState
    let ticker: String
    let savePath: String

    enum CodingKeys: String, CodingKey {
        case finalState = "final_state"
        case ticker
        case savePath = "save_path"
    }
}

struct SaveReportResponse: Decodable {
    let ok: Bool
    let path: String?
    let message: String?
}

struct BridgeStats: Codable, Equatable {
    let llmCalls: Int
    let toolCalls: Int
    let tokensIn: Int
    let tokensOut: Int

    enum CodingKeys: String, CodingKey {
        case llmCalls = "llm_calls"
        case toolCalls = "tool_calls"
        case tokensIn = "tokens_in"
        case tokensOut = "tokens_out"
    }

    static let zero = BridgeStats(llmCalls: 0, toolCalls: 0, tokensIn: 0, tokensOut: 0)
}

struct FinalState: Codable, Equatable {
    var marketReport: String?
    var sentimentReport: String?
    var newsReport: String?
    var fundamentalsReport: String?
    var investmentPlan: String?
    var traderInvestmentPlan: String?
    var finalTradeDecision: String?
    var investmentDebateState: DebateState?
    var riskDebateState: RiskState?
    var companyOfInterest: String?
    var tradeDate: String?
    var assetType: String?
    var instrumentContext: String?

    enum CodingKeys: String, CodingKey {
        case marketReport = "market_report"
        case sentimentReport = "sentiment_report"
        case newsReport = "news_report"
        case fundamentalsReport = "fundamentals_report"
        case investmentPlan = "investment_plan"
        case traderInvestmentPlan = "trader_investment_plan"
        case finalTradeDecision = "final_trade_decision"
        case investmentDebateState = "investment_debate_state"
        case riskDebateState = "risk_debate_state"
        case companyOfInterest = "company_of_interest"
        case tradeDate = "trade_date"
        case assetType = "asset_type"
        case instrumentContext = "instrument_context"
    }

    var reportValues: [(section: ReportSection, content: String)] {
        ReportSection.allCases.compactMap { section in
            guard let content = value(for: section), !content.isEmpty else { return nil }
            return (section, content)
        }
    }

    func value(for section: ReportSection) -> String? {
        switch section {
        case .market: return marketReport
        case .sentiment: return sentimentReport
        case .news: return newsReport
        case .fundamentals: return fundamentalsReport
        case .investmentPlan: return investmentPlan
        case .trader: return traderInvestmentPlan
        case .final: return finalTradeDecision
        }
    }

    mutating func setValue(_ value: String, for section: ReportSection) {
        switch section {
        case .market: marketReport = value
        case .sentiment: sentimentReport = value
        case .news: newsReport = value
        case .fundamentals: fundamentalsReport = value
        case .investmentPlan: investmentPlan = value
        case .trader: traderInvestmentPlan = value
        case .final: finalTradeDecision = value
        }
    }
}

struct DebateState: Codable, Equatable {
    var bullHistory: String?
    var bearHistory: String?
    var history: String?
    var currentResponse: String?
    var judgeDecision: String?
    var count: Int?

    enum CodingKeys: String, CodingKey {
        case bullHistory = "bull_history"
        case bearHistory = "bear_history"
        case history
        case currentResponse = "current_response"
        case judgeDecision = "judge_decision"
        case count
    }
}

struct RiskState: Codable, Equatable {
    var aggressiveHistory: String?
    var conservativeHistory: String?
    var neutralHistory: String?
    var history: String?
    var judgeDecision: String?

    enum CodingKeys: String, CodingKey {
        case aggressiveHistory = "aggressive_history"
        case conservativeHistory = "conservative_history"
        case neutralHistory = "neutral_history"
        case history
        case judgeDecision = "judge_decision"
    }
}

enum ReportSection: String, CaseIterable, Identifiable {
    case market = "market_report"
    case sentiment = "sentiment_report"
    case news = "news_report"
    case fundamentals = "fundamentals_report"
    case investmentPlan = "investment_plan"
    case trader = "trader_investment_plan"
    case final = "final_trade_decision"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .market: return "Market Analysis"
        case .sentiment: return "Sentiment Analysis"
        case .news: return "News Analysis"
        case .fundamentals: return "Fundamentals Analysis"
        case .investmentPlan: return "Research Team Plan"
        case .trader: return "Trader Plan"
        case .final: return "Portfolio Decision"
        }
    }

    var icon: String {
        switch self {
        case .market: return "chart.line.uptrend.xyaxis"
        case .sentiment: return "bubble.left.and.bubble.right"
        case .news: return "newspaper"
        case .fundamentals: return "building.columns"
        case .investmentPlan: return "person.2.wave.2"
        case .trader: return "arrow.left.arrow.right"
        case .final: return "checkmark.seal"
        }
    }
}
