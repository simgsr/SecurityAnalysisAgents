"""Financial Report Writer: turns the whole research package into one readable memo.

The analysts and researchers produce dense, evidence-heavy working papers.
Those are the right shape for auditability but the wrong shape for a decision
maker.  This node is the final editor: it does not research, call tools, or add
facts.  It rewrites the existing evidence as a short institutional-grade
investment memo with a title, subtitle, executive summary, key takeaways,
readable paragraphs, a compact metrics table, and (only when the numbers are
traceable) a native ``chart`` block the macOS client renders with Swift Charts.

The memo lives in ``final_report``; the original section reports remain intact
for anyone who wants to inspect the evidence behind it.
"""

from __future__ import annotations

import logging
from typing import Any

from langchain_core.messages import AIMessage

from securityanalysisagents.agents.utils.agent_utils import (
    get_instrument_context_from_state,
    get_language_instruction,
)

logger = logging.getLogger(__name__)

# Every original research-team output, in the order the reader should meet it.
_SOURCE_SECTIONS = (
    ("Market Analyst", "market_report"),
    ("Sentiment Analyst", "sentiment_report"),
    ("News Analyst", "news_report"),
    ("Fundamentals Analyst", "fundamentals_report"),
    ("Bull Researcher", "investment_debate_state.bull_history"),
    ("Bear Researcher", "investment_debate_state.bear_history"),
    ("Research Manager", "investment_plan"),
    ("Trader", "trader_investment_plan"),
    ("Aggressive Analyst", "risk_debate_state.aggressive_history"),
    ("Conservative Analyst", "risk_debate_state.conservative_history"),
    ("Neutral Analyst", "risk_debate_state.neutral_history"),
    ("Portfolio Manager", "final_trade_decision"),
)

# Direct state values and their legacy/nested fallbacks.  Checked runs may be
# read from an older state log whose Trader key predates the canonical name.
_SOURCE_FALLBACKS = {
    "investment_plan": ("investment_debate_state.judge_decision",),
    "trader_investment_plan": ("trader_investment_decision",),
    "final_trade_decision": ("risk_debate_state.judge_decision",),
}

_CHART_EXAMPLE = (
    '```chart\n'
    '{"type":"bar","title":"Valuation multiples","subtitle":"TTM and forward",'
    '"unit":"x","labels":["P/E TTM","Forward P/E","P/B"],'
    '"values":[9.72,6.99,1.74],"caption":"Source: Fundamentals report, 2026-12-30"}\n'
    '```'
)


def _message_text(content: Any) -> str:
    """Return plain text from a provider's string-or-blocks message content."""
    if isinstance(content, str):
        return content
    if isinstance(content, list):
        parts: list[str] = []
        for item in content:
            if isinstance(item, str):
                parts.append(item)
            elif isinstance(item, dict) and item.get("type") == "text":
                parts.append(str(item.get("text") or ""))
            else:
                text = getattr(item, "text", None)
                if text:
                    parts.append(str(text))
        return "\n".join(part for part in parts if part)
    return "" if content is None else str(content)


def _clean(value: Any) -> str:
    return str(value or "").strip()


def _lookup(state: dict, path: str) -> str:
    value: Any = state
    for part in path.split("."):
        if not isinstance(value, dict):
            return ""
        value = value.get(part)
    return _clean(value)


def _source_value(state: dict, path: str) -> str:
    for candidate in (path, *_SOURCE_FALLBACKS.get(path, ())):
        value = _lookup(state, candidate)
        if value:
            return value
    return ""


def fallback_investment_report(state: dict) -> str:
    """Deterministic readable memo used if the writer model fails or is empty.

    A completed multi-agent run must not be lost because the final editing call
    failed.  This keeps the title, rating and portfolio decision, so the user
    still gets a usable document in the report viewer.
    """
    ticker = _clean(state.get("company_of_interest")) or "Security"
    trade_date = _clean(state.get("trade_date"))
    decision = _clean(state.get("final_trade_decision"))
    heading = f"# {ticker} — Investment Committee Brief"
    subtitle = f"*{trade_date}*" if trade_date else ""
    parts = [heading]
    if subtitle:
        parts.append(subtitle)
    parts.append("## Portfolio Decision")
    parts.append(decision or "The portfolio decision was not included in this run.")
    parts.append(
        "## Source Notes\n\n"
        "The Report Writer could not produce a condensed memo for this run. "
        "The complete analyst, research and risk reports below remain available."
    )
    return "\n\n".join(parts)


def create_report_writer(llm):
    """Create the final editing node that produces ``final_report``."""

    def report_writer_node(state) -> dict:
        company = _clean(state.get("company_of_interest")) or "the company"
        ticker = _clean(state.get("company_of_interest")) or "Security"
        # The state's company_of_interest is the ticker for most runs. Avoid a
        # redundant "2802.HK (2802.HK)" title when no fuller company name exists.
        title_subject = (
            company
            if company.casefold() == ticker.casefold()
            else f"{company} ({ticker})"
        )
        trade_date = _clean(state.get("trade_date"))
        instrument_context = get_instrument_context_from_state(state)
        final_decision = _clean(state.get("final_trade_decision"))

        sections: list[str] = []
        for label, key in _SOURCE_SECTIONS:
            content = _source_value(state, key)
            if content:
                sections.append(f"### {label}\n{content}")
        if not sections:
            sections.append("(No analyst reports were produced in this run.)")
        source_block = "\n\n".join(sections)

        prompt = f"""You are the Financial Report Writer and an expert financial editor. You are the last step of an institutional research pipeline. Turn the working papers below into ONE concise, polished investment memo that a busy portfolio manager can read in three minutes.

{instrument_context}

Company: {company}
Ticker: {ticker}
Analysis date: {trade_date}

PORTFOLIO MANAGER'S FINAL DECISION (authoritative for the rating and action — do not contradict it):
{final_decision}

=== SOURCE MATERIAL — USE ONLY THESE FACTS ===
{source_block}

=== REQUIRED OUTPUT ===
Write GitHub-flavoured Markdown in this order. A heading must be alone on its line with a blank line before and after it.

# {title_subject} — Investment Committee Brief

*Analysis date · Rating: <exact rating from the final decision> · <one-line stance>*

## Executive Summary
Two to three short paragraphs (2–4 sentences each) answering: what is the call, why now, and what would change it.

## Key Takeaways
Three to five bullets, one sentence each, each built around the single most decision-relevant fact.

## Investment Case
Two to four short paragraphs that explain the reasoning, with the strongest supporting numbers. Use `###` sub-headings only if they genuinely help the reader.

## Valuation and Key Metrics
One compact table of three to seven rows with a header row: Metric | Value | Read-through.
Use exact values and units from the source material. Do not add rows you cannot support.

## Risks and Data Gaps
Three to six bullets. Separate business/market risks from evidence gaps (for example: stale data, missing feeds, unresolved unit inconsistencies).

## What Would Change Our View
Three to five bullets describing observable upgrades and downgrades.

## Action Plan
A short numbered list (2–5 steps) stating what to do now, including levels, sizing, or conditions only when the source material states them.

## Source Notes
One paragraph naming which reports were synthesised, the analysis date, the latest verified price date if the sources give one, and any important data gaps.

=== EDITING RULES ===
- Never invent a fact, number, date, price, or rating. If the sources disagree, say so in one sentence and do not silently pick a number.
- Use the Portfolio Manager's rating verbatim. Never upgrade or soften it.
- Write full sentences and real paragraphs, not a wall of bullets. Avoid repeating the same point in two sections.
- Keep the whole memo to roughly 600–1100 words. The detailed reports remain available underneath.
- Preserve units and currency exactly as the sources give them. Use plain ISO dates.
- Do not mention internal state keys, tool names, agent prompt names, file paths, or raw citation markers such as [S1].
- No HTML, no images, no horizontal-rule spam. Tables must use GFM pipes and a separator row.
- The opening `#` title, the italic subtitle, and the order of the `##` sections above are required.

=== CHART CONTRACT ===
Include exactly one chart block when — and only when — at least two trustworthy numbers from the source material share the same unit and a comparison genuinely helps the reader. Otherwise omit it and say why in Source Notes.

The chart block is a fenced code block with the language `chart` and one line of valid JSON. Shape:

{_CHART_EXAMPLE}

Rules for the JSON:
- `type`: "bar" or "line". `title` and `subtitle` are strings; `subtitle` may carry the unit and period. `unit` is optional.
- `labels`: 2–7 short strings. `values`: the same number of plain numbers (no `%`, `$`, commas or strings).
- `caption`: name the source report and the date or period the numbers come from. Never chart a number you cannot trace to a source.
- Put the chart block after the metrics table in "Valuation and Key Metrics".
- Keep JSON keys in English even if the memo is written in another language.
- Validate the JSON yourself: no trailing commas, no comments, no NaN or null values.

{get_language_instruction()}"""

        report = ""
        try:
            result = llm.invoke(prompt)
            report = _message_text(getattr(result, "content", result)).strip()
        except Exception:  # noqa: BLE001 - a failed editor must not lose the run
            logger.exception("Report Writer failed; using the deterministic fallback memo")

        if not report:
            report = fallback_investment_report(state)

        return {
            "final_report": report,
            "messages": [AIMessage(content=report)],
            "sender": "Financial Report Writer",
        }

    return report_writer_node
