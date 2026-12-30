"""Report parity: the shared writer produces the report tree for the CLI and the
programmatic API alike (#1037)."""

from types import SimpleNamespace

import pytest

from securityanalysisagents.graph.trading_graph import SecurityAnalysisAgentsGraph
from securityanalysisagents.reporting import write_report_tree


def _state():
    return {
        "company_of_interest": "AAPL",
        "trade_date": "2026-12-30",
        "final_report": "# AAPL — Investment Committee Brief\n\n## Executive Summary\n\nHold.",
        "market_report": "MKT",
        "sentiment_report": "SENTIMENT",
        "news_report": "NEWS",
        "fundamentals_report": "FUNDAMENTALS",
        "investment_debate_state": {
            "bull_history": "BULL CASE",
            "bear_history": "BEAR CASE",
            "history": "BULL CASE\nBEAR CASE",
            "current_response": "BEAR CASE",
            "judge_decision": "RM PLAN",
        },
        "trader_investment_plan": "TRADE",
        "risk_debate_state": {
            "aggressive_history": "AGGRESSIVE CASE",
            "conservative_history": "CONSERVATIVE CASE",
            "neutral_history": "NEUTRAL CASE",
            "history": "AGGRESSIVE CASE\nCONSERVATIVE CASE\nNEUTRAL CASE",
            "judge_decision": "PM DECISION",
        },
        "investment_plan": "RM PLAN",
        "final_trade_decision": "PM DECISION",
    }


@pytest.mark.unit
def test_write_report_tree_creates_files(tmp_path):
    out = write_report_tree(_state(), "AAPL", tmp_path)
    assert out.name == "complete_report.md"
    assert (tmp_path / "1_analysts" / "market.md").read_text() == "MKT"
    assert (tmp_path / "1_analysts" / "news.md").read_text() == "NEWS"
    assert (tmp_path / "2_research" / "manager.md").read_text() == "RM PLAN"
    assert (tmp_path / "2_research" / "bull.md").read_text() == "BULL CASE"
    assert (tmp_path / "2_research" / "bear.md").read_text() == "BEAR CASE"
    assert (tmp_path / "3_trading" / "trader.md").read_text() == "TRADE"
    assert (tmp_path / "4_risk" / "aggressive.md").read_text() == "AGGRESSIVE CASE"
    assert (tmp_path / "4_risk" / "conservative.md").read_text() == "CONSERVATIVE CASE"
    assert (tmp_path / "4_risk" / "neutral.md").read_text() == "NEUTRAL CASE"
    assert (tmp_path / "5_portfolio" / "decision.md").read_text() == "PM DECISION"
    assert (tmp_path / "0_report" / "investment_report.md").read_text() == (
        "# AAPL — Investment Committee Brief\n\n## Executive Summary\n\nHold."
    )
    complete = out.read_text()
    assert "Trading Analysis Report: AAPL" in complete
    assert "MKT" in complete and "PM DECISION" in complete
    # The reader-facing memo appears before the detailed working papers.
    assert complete.index("Investment Committee Brief") < complete.index("## I. Analyst Team Reports")


@pytest.mark.unit
def test_write_report_tree_accepts_legacy_trader_key(tmp_path):
    state = _state()
    state["trader_investment_decision"] = state.pop("trader_investment_plan")

    write_report_tree(state, "AAPL", tmp_path)

    assert (tmp_path / "3_trading" / "trader.md").read_text() == "TRADE"
    assert "TRADE" in (tmp_path / "complete_report.md").read_text()


@pytest.mark.unit
def test_log_state_writes_canonical_and_legacy_trader_fields(tmp_path):
    from types import SimpleNamespace

    state = _state()
    graph = SimpleNamespace(config={"results_dir": str(tmp_path)}, log_states_dict={}, ticker="AAPL")

    SecurityAnalysisAgentsGraph._log_state(graph, "2026-12-30", state)

    log = tmp_path / "AAPL" / "SecurityAnalysisAgentsStrategy_logs" / "full_states_log_2026-12-30.json"
    import json

    saved = json.loads(log.read_text())
    assert saved["trader_investment_plan"] == "TRADE"
    assert saved["trader_investment_decision"] == "TRADE"
    assert saved["investment_debate_state"]["bull_history"] == "BULL CASE"
    assert saved["risk_debate_state"]["neutral_history"] == "NEUTRAL CASE"


@pytest.mark.unit
def test_save_reports_explicit_path(tmp_path):
    # Unbound: with an explicit save_path, the method doesn't touch self/config.
    out = SecurityAnalysisAgentsGraph.save_reports(None, _state(), "AAPL", save_path=tmp_path)
    assert (tmp_path / "complete_report.md").exists()
    assert out == tmp_path / "complete_report.md"


@pytest.mark.unit
def test_save_reports_defaults_under_results_dir(tmp_path):
    mock_self = SimpleNamespace(config={"results_dir": str(tmp_path)})
    out = SecurityAnalysisAgentsGraph.save_reports(mock_self, _state(), "AAPL")
    assert out.exists()
    assert out.parent.parent.name == "reports"  # results_dir/reports/AAPL_<stamp>/...
    assert out.parent.name.startswith("AAPL_")
