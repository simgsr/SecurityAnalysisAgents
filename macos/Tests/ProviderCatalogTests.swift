import XCTest
@testable import SecurityAnalysisAgents

final class ProviderCatalogTests: XCTestCase {
    private let catalogJSON = """
    {
      "schemaVersion": 1,
      "providers": [
        {
          "id": "ollama",
          "name": "Ollama · Local",
          "vendor": "Ollama",
          "kind": "local",
          "summary": "Local models",
          "requiresKey": false,
          "keyOptional": true,
          "keyEnv": null,
          "keyURL": null,
          "keyLabel": "API key",
          "keyHint": "",
          "keyAvailable": true,
          "defaultBaseURL": "http://localhost:11434/v1",
          "baseURLEnv": "OLLAMA_BASE_URL",
          "requiresBaseURL": false,
          "supportsCustomModel": true,
          "models": {
            "quick": [{"label": "Quick model", "value": "qwen3:8b"}],
            "deep": [{"label": "Deep model", "value": "deepseek-r1:14b"}]
          },
          "defaultQuickModel": "qwen3:8b",
          "defaultDeepModel": "deepseek-r1:14b",
          "fields": [
            {
              "id": "base_url",
              "label": "Base URL",
              "placeholder": "http://localhost:11434/v1",
              "required": false,
              "kind": "url",
              "target": "request",
              "env": null,
              "default": null
            }
          ]
        },
        {
          "id": "google",
          "name": "Google Gemini",
          "vendor": "Google",
          "kind": "cloud",
          "summary": "Gemini models",
          "requiresKey": true,
          "keyOptional": false,
          "keyEnv": "GOOGLE_API_KEY",
          "keyURL": "https://aistudio.google.com/app/apikey",
          "keyLabel": "Google API key",
          "keyHint": "from Google AI Studio",
          "keyAvailable": false,
          "defaultBaseURL": null,
          "baseURLEnv": null,
          "requiresBaseURL": false,
          "supportsCustomModel": true,
          "models": {
            "quick": [{"label": "Gemini 3.5 Flash", "value": "gemini-3.5-flash"}],
            "deep": [{"label": "Gemini 3.1 Pro", "value": "gemini-3.1-pro-preview"}]
          },
          "defaultQuickModel": "gemini-3.5-flash",
          "defaultDeepModel": "gemini-3.1-pro-preview",
          "fields": []
        }
      ],
      "defaults": {
        "provider": "ollama",
        "quickModel": "qwen3:8b",
        "deepModel": "deepseek-r1:14b",
        "researchDepth": 1,
        "outputLanguage": "English",
        "checkpoint": false
      },
      "languages": ["English", "Chinese"],
      "analysts": [
        {"id": "market", "name": "Market Analyst"},
        {"id": "fundamentals", "name": "Fundamentals Analyst"}
      ],
      "depthOptions": [
        {"label": "Shallow", "value": 1},
        {"label": "Deep", "value": 5}
      ]
    }
    """

    func testCatalogDecodesProviderAndKeyMetadata() throws {
        let catalog = try JSONDecoder().decode(ProviderCatalog.self, from: Data(catalogJSON.utf8))

        XCTAssertEqual(catalog.providers.count, 2)
        let google = try XCTUnwrap(catalog.provider(id: "google"))
        XCTAssertEqual(google.name, "Google Gemini")
        XCTAssertEqual(google.keyEnv, "GOOGLE_API_KEY")
        XCTAssertEqual(google.keyURLValue?.absoluteString, "https://aistudio.google.com/app/apikey")
        XCTAssertTrue(google.requiresKey)
        XCTAssertEqual(google.models.quick.first?.value, "gemini-3.5-flash")

        let ollama = try XCTUnwrap(catalog.provider(id: "ollama"))
        XCTAssertFalse(ollama.requiresKey)
        XCTAssertEqual(ollama.defaultBaseURL, "http://localhost:11434/v1")
        XCTAssertEqual(ollama.baseURLField?.target, "request")
        XCTAssertFalse(ollama.baseURLField?.required ?? true)
        XCTAssertEqual(catalog.defaults.provider, "ollama")
        XCTAssertEqual(catalog.depthOptions.map(\.value), [1, 5])
    }

    func testUnknownProviderLookupReturnsNil() throws {
        let catalog = try JSONDecoder().decode(ProviderCatalog.self, from: Data(catalogJSON.utf8))
        XCTAssertNil(catalog.provider(id: "not-a-provider"))
        XCTAssertNil(catalog.provider(id: nil))
    }
}

final class RequestEncodingTests: XCTestCase {
    func testAnalysisRequestUsesBridgeSnakeCaseKeys() throws {
        let request = AnalysisRequest(
            ticker: "AAPL",
            analysisDate: "2026-12-29",
            outputLanguage: "English",
            analysts: ["market", "news"],
            researchDepth: 3,
            llmProvider: "google",
            backendURL: nil,
            quickThinkLLM: "gemini-3.5-flash",
            deepThinkLLM: "gemini-3.1-pro-preview",
            checkpoint: true,
            googleThinkingLevel: "high",
            openaiReasoningEffort: nil,
            anthropicEffort: nil
        )
        let data = try JSONEncoder().encode(request)
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertEqual(object["analysis_date"] as? String, "2026-12-29")
        XCTAssertEqual(object["llm_provider"] as? String, "google")
        XCTAssertEqual(object["research_depth"] as? Int, 3)
        XCTAssertEqual(object["quick_think_llm"] as? String, "gemini-3.5-flash")
        XCTAssertEqual(object["google_thinking_level"] as? String, "high")
        XCTAssertEqual(object["analysts"] as? [String], ["market", "news"])
        XCTAssertNil(object["openai_reasoning_effort"])
        XCTAssertFalse(data.contains(Data("api_key".utf8)))
    }

    func testFinalStateReportOrderingAndRoundTrip() throws {
        let json = """
        {
          "final_report": "memo",
          "market_report": "market",
          "sentiment_report": "sentiment",
          "news_report": "news",
          "fundamentals_report": "fundamentals",
          "investment_plan": "plan",
          "trader_investment_plan": "trade",
          "final_trade_decision": "final",
          "investment_debate_state": {
            "bull_history": "bull",
            "bear_history": "bear",
            "judge_decision": "judge"
          },
          "risk_debate_state": {
            "aggressive_history": "agg",
            "conservative_history": "cons",
            "neutral_history": "neutral",
            "judge_decision": "risk judge"
          }
        }
        """
        let state = try JSONDecoder().decode(FinalState.self, from: Data(json.utf8))
        // Every original agent paper appears exactly once, alongside the
        // Financial Report Writer's memo at the top.
        XCTAssertEqual(state.reportValues.map(\.section), ReportSection.allCases)
        XCTAssertEqual(state.value(for: .bullResearcher), "bull")
        XCTAssertEqual(state.value(for: .bearResearcher), "bear")
        XCTAssertEqual(state.value(for: .aggressiveRisk), "agg")
        XCTAssertEqual(state.value(for: .conservativeRisk), "cons")
        XCTAssertEqual(state.value(for: .neutralRisk), "neutral")
        XCTAssertEqual(state.value(for: .investmentPlan), "plan")
        XCTAssertEqual(state.value(for: .final), "final")
        let encoded = try JSONEncoder().encode(state)
        let decoded = try JSONDecoder().decode(FinalState.self, from: encoded)
        XCTAssertEqual(decoded, state)
        XCTAssertEqual(decoded.investmentDebateState?.bullHistory, "bull")
        XCTAssertEqual(decoded.riskDebateState?.judgeDecision, "risk judge")
    }

    func testFinalStateFallsBackToDebateDecisionsWithoutDuplicatingThem() throws {
        let json = """
        {
          "investment_debate_state": {"judge_decision": "research judgment"},
          "risk_debate_state": {"judge_decision": "portfolio judgment"}
        }
        """
        let state = try JSONDecoder().decode(FinalState.self, from: Data(json.utf8))

        XCTAssertEqual(state.reportValues.map(\.section), [.final, .investmentPlan])
        XCTAssertEqual(state.value(for: .investmentPlan), "research judgment")
        XCTAssertEqual(state.value(for: .final), "portfolio judgment")
    }
}

final class BridgeEventTests: XCTestCase {
    func testStartedAndProgressEventsDecode() throws {
        let started = try JSONDecoder().decode(
            BridgeEvent.self,
            from: Data("""
            {"type":"started","schemaVersion":1,"ticker":"SPY","analysisDate":"2026-12-29","provider":"ollama","quickModel":"q","deepModel":"d","analysts":["market"],"researchDepth":1,"checkpoint":false,"outputLanguage":"English"}
            """.utf8)
        )
        XCTAssertEqual(started.ticker, "SPY")
        XCTAssertEqual(started.provider, "ollama")
        XCTAssertEqual(started.analysts, ["market"])

        let progress = try JSONDecoder().decode(
            BridgeEvent.self,
            from: Data("""
            {"type":"progress","elapsed":12.5,"stats":{"llm_calls":3,"tool_calls":5,"tokens_in":100,"tokens_out":50},"sections":["market_report"]}
            """.utf8)
        )
        XCTAssertEqual(progress.stats?.llmCalls, 3)
        XCTAssertEqual(progress.stats?.tokensOut, 50)
        XCTAssertEqual(progress.elapsed, 12.5)
        XCTAssertEqual(progress.sections, ["market_report"])
    }

    func testReportToolCallAndErrorEventsDecode() throws {
        let report = try JSONDecoder().decode(
            BridgeEvent.self,
            from: Data(#"{"type":"report","section":"market_report","content":"hello"}"#.utf8)
        )
        XCTAssertEqual(report.section, "market_report")
        XCTAssertEqual(report.content, "hello")

        let tool = try JSONDecoder().decode(
            BridgeEvent.self,
            from: Data(#"{"type":"tool_call","name":"get_stock_data","args":{"ticker":"SPY","limit":5}}"#.utf8)
        )
        XCTAssertEqual(tool.name, "get_stock_data")
        XCTAssertEqual(tool.args?.prettyText.contains("SPY"), true)

        let error = try JSONDecoder().decode(
            BridgeEvent.self,
            from: Data(#"{"type":"error","message":"missing key"}"#.utf8)
        )
        XCTAssertEqual(error.type, "error")
        XCTAssertEqual(error.message, "missing key")
    }
}
