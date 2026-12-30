import XCTest
@testable import SecurityAnalysisAgents

final class ResearchModelsTests: XCTestCase {
    private let resultJSON = """
    {
      "schema_version": 1,
      "ticker": "TEST",
      "company": "Example Inc.",
      "as_of": "2026-12-30",
      "evidence_cutoff": "2026-12-30",
      "price_date": "2026-12-29",
      "horizon_years": 5,
      "currency": "USD",
      "verdict": "WATCH",
      "decision_question": "Does the evidence support owning it?",
      "assumptions": ["A", "B", "C"],
      "gates": [
        {"id": "G1", "title": "Understandability", "status": "MET", "evidence_for": "x", "evidence_against": "y", "falsifier": "z"},
        {"id": "G4", "title": "Price and margin of safety", "status": "NOT MET", "evidence_for": "x", "evidence_against": "y", "falsifier": "z"}
      ],
      "valuation": {
        "method": "FCFF DCF (Gordon terminal value)",
        "applicable": true,
        "rationale": "r",
        "current_price": 50.0,
        "price_date": "2026-12-29",
        "conservative_value_per_share": 10.0,
        "base_value_per_share": 20.0,
        "scenarios": [
          {"name": "Base", "growth": 0.05, "value_per_share": 20.0, "years": 5, "discount_rate": 0.1, "terminal_growth": 0.02}
        ],
        "implied_growth": 0.11,
        "implied_growth_status": "solved",
        "summary": "Base 20"
      },
      "data_gaps": ["Vendor data only"],
      "warnings": ["A warning"],
      "evidence_count": 63,
      "report_markdown": "# Example Inc. (TEST) — Equity research",
      "elapsed": 12.5,
      "generated_at": "2026-12-30T12:00:00"
    }
    """

    func testResearchResultDecodesThePipelineShape() throws {
        let result = try JSONDecoder().decode(ResearchResult.self, from: Data(resultJSON.utf8))
        XCTAssertEqual(result.ticker, "TEST")
        XCTAssertEqual(result.horizonYears, 5)
        XCTAssertEqual(result.verdict, "WATCH")
        XCTAssertEqual(result.gates.count, 2)
        XCTAssertEqual(result.gates[1].status, "NOT MET")
        XCTAssertTrue(result.gates[1].isNotMet)
        XCTAssertEqual(result.valuation.scenarios.first?.name, "Base")
        XCTAssertEqual(result.valuation.scenarios.first?.valuePerShare ?? 0, 20.0)
        XCTAssertEqual(result.valuation.impliedGrowth ?? 0, 0.11)
        XCTAssertEqual(result.evidenceCount, 63)
        XCTAssertEqual(result.dataGaps, ["Vendor data only"])
    }

    func testResearchRequestUsesBridgeSnakeCaseKeys() throws {
        let request = ResearchRequest(
            ticker: "TEST",
            analysisDate: "2026-12-30",
            horizonYears: 5,
            llmProvider: "ollama",
            backendURL: "http://localhost:11434/v1",
            quickThinkLLM: "q",
            deepThinkLLM: "d",
            googleThinkingLevel: nil,
            openaiReasoningEffort: nil,
            anthropicEffort: nil
        )
        let data = try JSONEncoder().encode(request)
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertEqual(object["horizon_years"] as? Int, 5)
        XCTAssertEqual(object["analysis_date"] as? String, "2026-12-30")
        XCTAssertEqual(object["deep_think_llm"] as? String, "d")
        XCTAssertEqual(object["llm_provider"] as? String, "ollama")
        XCTAssertEqual(object["backend_url"] as? String, "http://localhost:11434/v1")
    }

    func testLatestResearchEnvelopeDecodes() throws {
        let data = Data("""
        {"schemaVersion":1,"ok":true,"path":"/tmp/research_TEST.json","research":\(resultJSON)}
        """.utf8)
        let response = try JSONDecoder().decode(LatestResearchResponse.self, from: data)
        XCTAssertTrue(response.ok)
        XCTAssertEqual(response.research?.ticker, "TEST")
    }
}
