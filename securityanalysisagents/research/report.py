"""Render the finance-00-workflow equity research memo as Markdown."""

from __future__ import annotations

from typing import Any

from .schemas import ResearchAssessment

REPORT_METRICS = (
    "revenue_cagr",
    "revenue_growth_latest",
    "gross_margin_latest",
    "operating_margin_latest",
    "net_margin_latest",
    "fcf_latest",
    "fcf_conversion_latest",
    "cfo_to_net_income_latest",
    "sbc_pct_revenue_latest",
    "accrual_ratio_latest",
    "roic_latest",
    "net_debt_latest",
    "net_debt_to_ebitda_latest",
    "interest_coverage_latest",
    "diluted_share_count_cagr",
    "pe_latest",
    "ev_ebitda_latest",
    "fcf_yield_latest",
)

_METRIC_LABELS = {
    "revenue_cagr": "Revenue CAGR",
    "revenue_growth_latest": "Latest revenue growth",
    "gross_margin_latest": "Gross margin",
    "operating_margin_latest": "Operating margin",
    "net_margin_latest": "Net margin",
    "fcf_latest": "Free cash flow",
    "fcf_conversion_latest": "FCF conversion",
    "cfo_to_net_income_latest": "CFO / net income",
    "sbc_pct_revenue_latest": "Stock-based comp / revenue",
    "accrual_ratio_latest": "Accrual ratio",
    "roic_latest": "ROIC",
    "net_debt_latest": "Net debt",
    "net_debt_to_ebitda_latest": "Net debt / EBITDA",
    "interest_coverage_latest": "Interest coverage",
    "diluted_share_count_cagr": "Diluted share count CAGR",
    "market_cap": "Market cap",
    "enterprise_value": "Enterprise value",
    "pe_latest": "P/E",
    "ev_ebitda_latest": "EV / EBITDA",
    "fcf_yield_latest": "FCF yield",
}


def _cell(value: Any) -> str:
    return " ".join(str(value if value is not None else "").split()).replace("|", "\\|")


def _text(value: Any) -> str:
    """Prose block: keep paragraph breaks, do not collapse to a table cell."""
    text = str(value if value is not None else "").strip()
    while "\n\n\n" in text:
        text = text.replace("\n\n\n", "\n\n")
    return text


def _metric_value(entry: dict[str, Any] | None) -> str:
    if not entry:
        return "N/A"
    value = entry.get("value")
    if value is None:
        return "N/A"
    unit = str(entry.get("unit") or "")
    try:
        number = float(value)
    except (TypeError, ValueError):
        return str(value)
    if unit == "ratio":
        return f"{number * 100:.2f}%"
    if unit == "shares":
        return f"{number:,.0f}"
    if abs(number) >= 1_000_000_000:
        return f"{number / 1_000_000_000:,.2f}B {unit}".strip()
    if abs(number) >= 1_000_000:
        return f"{number / 1_000_000:,.1f}M {unit}".strip()
    return f"{number:,.2f} {unit}".strip()


def _metric_reason(entry: dict[str, Any] | None) -> str:
    if not entry:
        return "not supplied"
    return str(entry.get("reason") or entry.get("formula") or "")


def render_review_metrics(metrics: dict[str, Any]) -> str:
    """Return the Markdown metric table body used by the research memo."""
    lines = [
        "| Metric | Value | Period | Formula / definition |",
        "|---|---:|---|---|",
    ]
    values = metrics.get("metrics") or {}
    for name in REPORT_METRICS:
        entry = values.get(name)
        if entry is None:
            continue
        lines.append(
            f"| {_cell(_METRIC_LABELS.get(name, name))} | {_cell(_metric_value(entry))} | "
            f"{_cell(entry.get('period') or '')} | {_cell(entry.get('formula') or _metric_reason(entry))} |"
        )
    if len(lines) == 2:
        lines.append("| No metrics | N/A | — | the calculator returned no usable metrics |")
    return "\n".join(lines)


def render_research_report(
    result: dict[str, Any],
    assessment: ResearchAssessment,
    metrics: dict[str, Any],
) -> str:
    """Render the finance-00-workflow full report template for the app."""
    currency = result.get("currency") or result.get("reporting_currency") or "currency"
    verdict = result.get("verdict") or "NO THESIS"
    gates = result.get("gates") or []
    valuation = result.get("valuation") or {}
    lines: list[str] = [
        f"# {result.get('company') or result.get('ticker')} ({result.get('ticker')}) — Equity research",
        "",
        f"**Research verdict: {verdict}**",
        f"As of: {result.get('price_date') or result.get('as_of')}; evidence cut-off: "
        f"{result.get('evidence_cutoff')}; horizon: {result.get('horizon_years')} years; currency: {currency}",
        "",
        "> Educational research, not personalized financial advice. Current price and financial "
        "figures may be delayed or restated. CANDIDATE/WATCH/PASS/NO THESIS are research "
        "conclusions, not orders or price targets.",
        "",
        "## 1. Decision question and what must be true",
        "",
        _cell(assessment.decision_question),
        "",
    ]
    for index, assumption in enumerate(result.get("assumptions") or [], start=1):
        lines.append(f"- Assumption {index}: {_cell(assumption)}")
    lines += [
        "",
        "## 2. Evidence and data quality",
        "",
        "Statements and the quote are vendor data from Yahoo Finance via yfinance. Statements are "
        "Grade C (secondary, not audited); the quote is Grade B. No Grade A filing locator was "
        "retrieved. The evidence register below is the S# record.",
        "",
        "| ID | Evidence | Period | Value | Grade | Type |",
        "|---|---|---|---|---|---|",
    ]
    for row in result.get("evidence", []):
        lines.append(
            f"| {_cell(row.get('id'))} | {_cell(row.get('claim'))} | {_cell(row.get('period'))} | "
            f"{_cell(str(row.get('value') or '') + ' ' + str(row.get('unit') or ''))} | "
            f"{_cell(row.get('grade'))} | {_cell(row.get('kind'))} |"
        )
    lines += [
        "",
        "## 3. The business and its economics",
        "",
        _text(assessment.business_summary) or "No business summary was supplied.",
        "",
        "## 4. Quality gates",
        "",
        "| Gate | Status | Evidence for | Evidence against / falsifier |",
        "|---|---|---|---|",
    ]
    for gate in gates:
        lines.append(
            f"| {_cell(gate.get('id'))} {_cell(gate.get('title'))} | {_cell(gate.get('status'))} | "
            f"{_cell(gate.get('evidence_for'))} | {_cell(gate.get('evidence_against'))} "
            f"**Falsifier:** {_cell(gate.get('falsifier'))} |"
        )
    lines += [
        "",
        f"**Gate interpretation:** {_text(assessment.gate_interpretation)}",
        "",
        "## 5. Financial quality and computed evidence",
        "",
        "All values below come from the vendored finance_calc.py metrics command; its input and output "
        "JSON are saved with the result. `null` stays N/A; it is never zero.",
        "",
        render_review_metrics(metrics),
        "",
        "## 6. Valuation",
        "",
        "### Method and assumptions",
        "",
        _text(assessment.valuation_rationale or valuation.get("rationale") or "Not supplied."),
        "",
        f"Method: {_cell(valuation.get('method') or 'not applicable')}. "
        f"Base assumptions: discount rate {assessment.discount_rate:.2%}, terminal growth "
        f"{assessment.terminal_growth:.2%}, horizon {assessment.years} years. "
        f"Starting FCFF is the calculator's latest reported FCF.",
        "",
    ]
    scenarios = valuation.get("scenarios") or []
    if valuation.get("applicable") and scenarios:
        lines += [
            "### Scenarios",
            "",
            "| Scenario | FCFF assumption | Value per share | What must happen |",
            "|---|---:|---:|---|",
        ]
        for scenario in scenarios:
            value = scenario.get("value_per_share")
            value_text = f"{float(value):,.2f} {currency}" if value is not None else "N/A"
            lines.append(
                f"| {_cell(scenario.get('name'))} | FCFF grows {float(scenario.get('growth', 0)):.1%} "
                f"for {scenario.get('years')} years | {value_text} | That FCFF path plus the stated "
                f"terminal-growth assumption must hold. |"
            )
        lines += [
            "",
            "### Sensitivity or reverse DCF",
            "",
            f"Base sensitivity (WACC ±1.0 pp, terminal growth ±0.5 pp) conservative end: "
            f"{float(valuation.get('conservative_value_per_share') or 0):,.2f} {currency}/share. "
            f"Base value: {float(valuation.get('base_value_per_share') or 0):,.2f} {currency}/share.",
            "",
        ]
        growth = valuation.get("implied_growth")
        if growth is not None:
            lines.append(
                f"Reverse DCF: the current price of {float(valuation.get('current_price') or 0):,.2f} "
                f"{currency} implies uniform FCFF growth of {float(growth):.1%} for {assessment.years} "
                "years within the default search bounds. That is an implied growth rate, not a forecast."
            )
        elif valuation.get("implied_growth_status"):
            lines.append(
                f"Reverse DCF status: {_cell(valuation.get('implied_growth_status'))}; no implied growth "
                "was solved inside the default bounds."
            )
        lines += [
            "",
            "### Margin of safety",
            "",
        ]
        g4 = next((gate for gate in gates if gate.get("id") == "G4"), None)
        if g4 is not None:
            lines.append(
                f"**G4 {g4.get('status')}.** {_cell(g4.get('evidence_for'))} {_cell(g4.get('evidence_against'))}"
            )
    else:
        lines += [
            "Valuation was not computed. " + _cell(valuation.get("summary") or "Valuation inputs were not supported."),
            "",
        ]
    lines += [
        "",
        "## 7. Strongest countercase and pre-mortem",
        "",
        f"**Steel-man bear case:** {_text(assessment.bear_case)}",
        "",
        f"**Response:** {_text(assessment.bear_response)}",
        "",
        "| Failure path | Early signal |",
        "|---|---|",
    ]
    for failure in assessment.premortem:
        lines.append(f"| {_cell(failure.path)} | {_cell(failure.early_signal)} |")
    lines += [
        "",
        "### Four thinking lenses (no voting)",
        "",
        "| Lens | Case in one sentence | Depends on | Resolved by |",
        "|---|---|---|---|",
    ]
    for lens in assessment.lenses:
        lines.append(
            f"| {_cell(lens.lens)} | {_cell(lens.case_in_one_sentence)} | {_cell(lens.depends_on)} | "
            f"{_cell(lens.resolved_by)} |"
        )
    lines += [
        "",
        f"**Bias check:** {_text(assessment.bias_check)}",
        "",
        "## 8. What would change the verdict",
        "",
        f"- Upgrade trigger: {_text(assessment.upgrade_trigger)}",
        f"- Downgrade trigger: {_text(assessment.downgrade_trigger)}",
        f"- Data to obtain next: {_text(assessment.next_data)}",
        "",
        "## 9. Sources and gaps",
        "",
        "Primary sources for the numbers: [Yahoo Finance](https://finance.yahoo.com) annual statements "
        "and price history accessed through yfinance. These are vendor data, not audited filings.",
        "",
        "**Data gaps:**",
        "",
    ]
    gaps = result.get("data_gaps") or []
    if gaps:
        lines += [f"- {_cell(gap)}" for gap in gaps]
    else:
        lines.append("- none recorded")
    warnings = result.get("warnings") or []
    if warnings:
        lines += ["", "**Calculator warnings:**", ""]
        lines += [f"- {_cell(warning)}" for warning in warnings]
    lines += [
        "",
        "---",
        "",
        "*This is an educational research memo, not investment, legal, tax, or accounting advice. "
        "It does not account for the reader's full circumstances.*",
        "",
    ]
    return "\n".join(lines)
