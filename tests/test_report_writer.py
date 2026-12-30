"""Tests for the Financial Report Writer — the final reader-facing memo."""

from __future__ import annotations

from langchain_core.messages import AIMessage

from securityanalysisagents.agents.managers.report_writer import (
    create_report_writer,
    fallback_investment_report,
)


def _state(**overrides):
    state = {
        "company_of_interest": "AAPL",
        "trade_date": "2026-12-30",
        "instrument_context": "Company: Apple Inc. (AAPL)",
        "market_report": "MARKET EVIDENCE: close 230.10.",
        "sentiment_report": "SENTIMENT EVIDENCE",
        "news_report": "NEWS EVIDENCE",
        "fundamentals_report": "FUNDAMENTALS EVIDENCE: P/E 30.2x.",
        "investment_debate_state": {
            "bull_history": "BULL EVIDENCE: accumulation.",
            "bear_history": "BEAR EVIDENCE: margin risk.",
            "judge_decision": "RESEARCH PLAN: Hold.",
        },
        "investment_plan": "RESEARCH PLAN: Hold.",
        "trader_investment_plan": "TRADER PLAN: Hold 100 shares.",
        "risk_debate_state": {
            "aggressive_history": "AGGRESSIVE EVIDENCE: add.",
            "conservative_history": "CONSERVATIVE EVIDENCE: trim.",
            "neutral_history": "NEUTRAL EVIDENCE: wait.",
            "judge_decision": "PM DECISION: Hold.",
        },
        "final_trade_decision": "**Rating**: Hold\n**Executive Summary**: Maintain position.",
    }
    state.update(overrides)
    return state


class _FakeLLM:
    def __init__(self, content="", exc: Exception | None = None):
        self.content = content
        self.exc = exc
        self.prompt = ""

    def invoke(self, prompt):
        self.prompt = prompt
        if self.exc:
            raise self.exc
        return AIMessage(content=self.content)


def test_report_writer_returns_final_report_and_stream_message():
    memo = "# AAPL — Investment Committee Brief\n\n## Executive Summary\n\nHold."
    llm = _FakeLLM(content=memo)
    result = create_report_writer(llm)(_state())

    assert result["final_report"] == memo
    assert result["sender"] == "Financial Report Writer"
    assert result["messages"][0].content == memo


def test_writer_prompt_carries_every_source_and_the_layout_contract():
    llm = _FakeLLM(content="# AAPL — Investment Committee Brief")
    node = create_report_writer(llm)
    node(_state())

    prompt = llm.prompt
    for fragment in (
        "MARKET EVIDENCE",
        "SENTIMENT EVIDENCE",
        "NEWS EVIDENCE",
        "FUNDAMENTALS EVIDENCE",
        "RESEARCH PLAN",
        "TRADER PLAN",
        "BULL EVIDENCE",
        "BEAR EVIDENCE",
        "AGGRESSIVE EVIDENCE",
        "CONSERVATIVE EVIDENCE",
        "NEUTRAL EVIDENCE",
        "Portfolio Manager",
        "## Executive Summary",
        "## Key Takeaways",
        "## Risks and Data Gaps",
        "## Action Plan",
        "## Source Notes",
        "```chart",
        "Never invent a fact",
        "Use the Portfolio Manager's rating verbatim",
    ):
        assert fragment in prompt
    # The chart example must be valid JSON inside the chart fence.
    import json

    block = prompt.split("```chart\n", 1)[1].split("\n```", 1)[0]
    spec = json.loads(block)
    assert len(spec["labels"]) == len(spec["values"])
    assert {"type", "title", "labels", "values", "caption"} <= set(spec)


def test_writer_title_does_not_repeat_the_ticker():
    llm = _FakeLLM(content="# AAPL — Investment Committee Brief")
    create_report_writer(llm)(_state())
    assert "# AAPL — Investment Committee Brief" in llm.prompt
    assert "AAPL (AAPL)" not in llm.prompt


def test_writer_uses_legacy_trader_and_nested_manager_fallbacks():
    state = _state()
    state["trader_investment_decision"] = state.pop("trader_investment_plan")
    state.pop("investment_plan")
    state.pop("final_trade_decision")
    llm = _FakeLLM(content="# AAPL — Investment Committee Brief")

    create_report_writer(llm)(state)

    assert "TRADER PLAN: Hold 100 shares." in llm.prompt
    assert "RESEARCH PLAN: Hold." in llm.prompt
    assert "PM DECISION: Hold." in llm.prompt


def test_writer_falls_back_when_the_model_raises():
    llm = _FakeLLM(exc=RuntimeError("provider offline"))
    result = create_report_writer(llm)(_state())

    report = result["final_report"]
    assert report.startswith("# AAPL — Investment Committee Brief")
    assert "## Portfolio Decision" in report
    assert "Maintain position." in report
    assert result["messages"][0].content == report


def test_writer_falls_back_when_the_model_returns_nothing():
    result = create_report_writer(_FakeLLM(content="   "))(_state())
    assert "## Portfolio Decision" in result["final_report"]


def test_fallback_memo_has_title_subtitle_and_body():
    report = fallback_investment_report(_state(final_trade_decision="**Rating**: Sell"))
    lines = report.splitlines()
    assert lines[0] == "# AAPL — Investment Committee Brief"
    assert lines[1] == ""
    assert lines[2] == "*2026-12-30*"
    assert "**Rating**: Sell" in report
