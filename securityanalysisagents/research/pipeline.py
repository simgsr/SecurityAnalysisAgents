"""The finance-00-workflow MVP research pipeline.

Stages: evidence pack -> deterministic metrics -> one structured assessment
LLM call -> deterministic FCFF DCF (Bear/Base/Bull) + reverse DCF -> G4 and
verdict rules -> template memo.  Numbers come from the calculator; the model
only interprets and challenges them.
"""

from __future__ import annotations

import json
import math
from collections.abc import Callable
from typing import Any

from .calculator import (
    FinanceCalculationError,
    run_dcf,
    run_metrics,
    run_reverse_dcf,
)
from .evidence import build_evidence_pack
from .report import render_research_report, render_review_metrics
from .schemas import (
    GateAssessment,
    GateStatus,
    ResearchAssessment,
    ResearchVerdict,
)

Emit = Callable[[str, str], None]


class ResearchError(RuntimeError):
    """An honest stop: no report is returned rather than a fabricated one."""


_GATE_META = (
    ("G1", "Understandability"),
    ("G2", "Durable advantage"),
    ("G3", "Stewardship and accounts"),
    ("G4", "Price and margin of safety"),
)

_VALUATION_METRICS = (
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
    "market_cap",
    "enterprise_value",
    "pe_latest",
    "ev_ebitda_latest",
    "fcf_yield_latest",
)


def _emit(callback: Emit | None, stage: str, detail: str = "") -> None:
    if callback is not None:
        callback(stage, detail)


def _dump(value: Any) -> str:
    return json.dumps(value, indent=2, ensure_ascii=False, default=str)


def _is_number(value: Any) -> bool:
    return isinstance(value, (int, float)) and not isinstance(value, bool) and math.isfinite(value)


def _gate_dict(gate_id: str, title: str, gate: GateAssessment) -> dict[str, Any]:
    return {
        "id": gate_id,
        "title": title,
        "status": gate.status.value,
        "evidence_for": gate.evidence_for,
        "evidence_against": gate.evidence_against,
        "falsifier": gate.falsifier,
    }


def _cap_gate_without_primary_filing(gate: GateAssessment) -> tuple[GateAssessment, bool]:
    """Vendor-only statements cannot prove stewardship: MET -> CONDITIONAL."""
    if gate.status is GateStatus.MET:
        capped = gate.model_copy(
            update={
                "status": GateStatus.CONDITIONAL,
                "evidence_against": (
                    gate.evidence_against
                    + " No primary filing evidence was supplied; vendor-only statements cannot "
                    "verify stewardship. G3 was capped from MET to CONDITIONAL."
                ).strip(),
            }
        )
        return capped, True
    return gate, False


def _decide_verdict(gates: list[dict[str, Any]]) -> str:
    """Apply finance-00-workflow verdict rules without letting the model choose."""
    by_id = {gate["id"]: gate["status"] for gate in gates}
    g1, g2, g3, g4 = by_id["G1"], by_id["G2"], by_id["G3"], by_id["G4"]
    if g1 in {GateStatus.NOT_MET.value, GateStatus.UNRESOLVED.value}:
        return ResearchVerdict.NO_THESIS.value
    if GateStatus.NOT_MET.value in {g2, g3}:
        return ResearchVerdict.PASS.value
    if GateStatus.UNRESOLVED.value in {g1, g2, g3, g4}:
        return ResearchVerdict.WATCH.value
    if all(status == GateStatus.MET.value for status in (g1, g2, g3, g4)):
        return ResearchVerdict.CANDIDATE.value
    # CONDITIONAL gates or G4 NOT MET / any other non-MET state is WATCH.
    return ResearchVerdict.WATCH.value


def _assessment_prompt(
    pack: dict[str, Any],
    metrics: dict[str, Any],
) -> str:
    company = pack["company"]
    ticker = pack["ticker"]
    as_of = pack["as_of"]
    horizon = pack["horizon_years"]
    currency = pack["quote_currency"] or pack["reporting_currency"] or "UNKNOWN"
    price = pack.get("price")
    price_date = pack.get("price_date") or "UNKNOWN"
    evidence_rows = "\n".join(
        f'{row["id"]} | {row["claim"]} | {row["period"]} | {row["value"]} {row["unit"]} | '
        f'grade {row["grade"]} | {row["source"]}'
        for row in pack.get("evidence", [])
    )
    gaps = "\n".join(f"- {gap}" for gap in pack.get("data_gaps", []))
    metric_rows = "\n".join(
        f"- {name}: {json.dumps(metrics.get('metrics', {}).get(name), ensure_ascii=False)}"
        for name in _VALUATION_METRICS
    )
    warnings = "\n".join(f"- {warning}" for warning in metrics.get("warnings", [])) or "- none"

    return f"""You are the lead analyst for a long-horizon, evidence-first equity research review that follows the finance-00-workflow discipline. You are working inside an app; there are no external tools in this call. Use only the evidence and arithmetic supplied below.

TASK
Decide whether the evidence, business quality, stewardship, and price support owning {company} ({ticker}) for a {horizon}-year period at the current price and evidence cutoff. This is a research assessment, not personalized financial advice, not a trade instruction, and not a price target.

NON-NEGOTIABLE RULES
- No memory for numbers. Every number must come from the evidence pack or calculator output below. If something is missing, say UNKNOWN/UNRESOLVED — never fill it with 0 or a plausible story.
- Do not do arithmetic. The calculator output is authoritative; quote its definitions and period when you use a metric. Distinguish fact, management claim, estimate, model output, and judgment.
- The gates do not compensate. Never average or score them. G1 understandability asks whether the mechanism and 2-3 key drivers are explainable. G2 durable advantage requires both a concrete benefit AND a barrier to imitation plus unit economics. G3 stewardship and accounts covers reliability of the accounts and management incentives. Say what evidence against the gate is present.
- The evidence is vendor Grade C (yfinance statements) / B (quote), not an audited filing. No primary filing was supplied. Therefore G3 CANNOT be MET; use UNRESOLVED when the needed filing/ownership evidence is absent or CONDITIONAL for a specific checkable issue. Do not claim you read a filing.
- G4 (price and margin of safety) and the final verdict CANDIDATE / WATCH / PASS / NO THESIS will be computed by code after your assessment from the DCF and gate statuses. Do not decide them; do not output a verdict field.
- Valuation: this MVP supports FCFF DCF for non-financial listed operating companies with positive FCF and matching quote/reporting currencies. If the business is a bank, insurer, REIT, ETF/fund, has negative FCF, currency mismatch or missing inputs, set valuation_applicable=false and explain; do not force a DCF. Otherwise give explicit decimals for discount_rate (WACC-like), terminal_growth (below discount_rate), years (3-10), and Bear/Base/Bull annual FCFF growth. These are model-conditional assumptions, not a target price.
- Challenge the thesis: write the strongest steel-man bear case as a well-prepared skeptic would (not a straw man), then respond using evidence — say "not rebutted" where that is the truth. Give exactly three ranked pre-mortem causal chains, apply the four lenses independently (Compounder, Deep value, Innovation / growth, Skeptical accountant) without voting, and state the bias check and correction.
- Cite S# evidence IDs where useful. Keep the supplied period/unit/currency intact.

EVIDENCE PACK
- Company: {company}
- Ticker: {ticker}
- Evidence cut-off: {as_of}
- Horizon: {horizon} years
- Quote currency: {currency}
- Reporting currency: {pack.get('reporting_currency') or 'UNKNOWN'}
- Sector / industry: {pack.get('sector') or 'UNKNOWN'} / {pack.get('industry') or 'UNKNOWN'}
- Vendor security type: {pack.get('quote_type') or 'UNKNOWN'}
- Price: {price if price is not None else 'UNKNOWN'} as of {price_date}
- Valuation supported before your judgment: {pack.get('valuation_supported')} — {pack.get('valuation_unsupported_reason') or 'no mechanical limitation'}

EVIDENCE REGISTER (S# IDs)
{evidence_rows or '(no evidence rows)'}

CALCULATOR METRICS (decimals are ratios; null means the input was insufficient)
{metric_rows}

CALCULATOR WARNINGS
{warnings}

DATA GAPS AND LIMITS
{gaps or '- none listed'}

Return one ResearchAssessment object. Keep prose concise but specific; use the evidence IDs and numbers. No extra commentary outside the object."""


def _assess(llm: Any, prompt: str) -> ResearchAssessment:
    try:
        structured = llm.with_structured_output(ResearchAssessment)
    except Exception as exc:  # noqa: BLE001 — surface provider limitation as research error
        raise ResearchError(
            "The selected model/provider does not support the structured output this research "
            f"review needs: {exc}"
        ) from exc
    if structured is None:
        raise ResearchError("The selected model/provider does not support structured output.")
    try:
        result = structured.invoke(prompt)
    except Exception as exc:  # noqa: BLE001
        raise ResearchError(f"The research assessment call failed: {exc}") from exc
    if isinstance(result, ResearchAssessment):
        return result
    if isinstance(result, dict):
        return ResearchAssessment.model_validate(result)
    raise ResearchError("The research assessment returned no parsed structured result.")


def _valuation(
    pack: dict[str, Any],
    metrics: dict[str, Any],
    assessment: ResearchAssessment,
) -> tuple[dict[str, Any], GateAssessment, list[str]]:
    warnings: list[str] = []
    unsupported = pack.get("valuation_unsupported_reason")
    base_fcf_entry = metrics.get("metrics", {}).get("fcf_latest") or {}
    base_fcf = base_fcf_entry.get("value")

    def unresolved(reason: str, *, method: str | None = None) -> tuple[dict[str, Any], GateAssessment, list[str]]:
        gate = GateAssessment(
            status=GateStatus.UNRESOLVED,
            evidence_for=assessment.valuation_rationale or "No usable valuation could be computed.",
            evidence_against=reason,
            falsifier=(
                "Supply the missing valuation inputs and a business-appropriate method, then "
                "re-run the price gate."
            ),
        )
        valuation = {
            "method": method or assessment.valuation_method or "not applicable",
            "applicable": False,
            "rationale": assessment.valuation_rationale,
            "current_price": pack.get("price"),
            "price_date": pack.get("price_date"),
            "conservative_value_per_share": None,
            "base_value_per_share": None,
            "scenarios": [],
            "implied_growth": None,
            "implied_growth_status": None,
            "summary": f"Valuation not computed: {reason}",
        }
        return valuation, gate, warnings

    if not assessment.valuation_applicable:
        return unresolved(
            "the assessment marked valuation not applicable: " + (assessment.valuation_rationale or "no reason supplied"),
            method=assessment.valuation_method,
        )
    if unsupported:
        return unresolved(unsupported)
    if not _is_number(base_fcf) or base_fcf <= 0:
        return unresolved("latest free cash flow (CFO - capex) is not positive; a Gordon DCF needs positive base FCFF")
    market = pack.get("market")
    if not isinstance(market, dict):
        return unresolved("the market bridge inputs (price, shares, cash, debt) are incomplete")

    discount_rate = float(assessment.discount_rate)
    terminal_growth = float(assessment.terminal_growth)
    years = int(assessment.years)
    if not (0.03 <= discount_rate <= 0.40):
        return unresolved("discount_rate is outside the defensible 3%-40% range")
    if not (0.0 <= terminal_growth <= 0.05) or terminal_growth >= discount_rate - 0.005:
        return unresolved("terminal_growth must be 0-5% and materially below discount_rate")
    if not (3 <= years <= 10):
        return unresolved("the FCFF forecast horizon must be 3-10 years")
    growths = sorted([float(assessment.bear_fcff_growth), float(assessment.base_fcff_growth), float(assessment.bull_fcff_growth)])
    if any(not math.isfinite(g) or g < -0.5 or g > 0.6 for g in growths):
        return unresolved("a scenario FCFF growth rate is outside the defensible range")
    if growths != [float(assessment.bear_fcff_growth), float(assessment.base_fcff_growth), float(assessment.bull_fcff_growth)]:
        warnings.append("Scenario growth rates were re-ordered low→high for Bear/Base/Bull.")

    price = float(market["price"])
    shares = float(market["diluted_shares"])
    net_debt = (
        float(market["debt"])
        + float(market["minority_interest"])
        + float(market["preferred_stock"])
        - float(market["cash_and_investments"])
    )
    currency = pack.get("reporting_currency") or pack.get("quote_currency") or "currency"
    scenarios: list[dict[str, Any]] = []
    base_result: dict[str, Any] = {}
    scenario_warnings: list[str] = []
    for name, growth in zip(("Bear", "Base", "Bull"), growths, strict=True):
        forecast = [base_fcf * ((1.0 + growth) ** year) for year in range(1, years + 1)]
        payload: dict[str, Any] = {
            "entity": pack["company"],
            "as_of": pack["as_of"],
            "currency": currency,
            "valuation": {
                "fcff_forecast": forecast,
                "discount_rate": discount_rate,
                "terminal_growth": terminal_growth,
                "terminal_method": "gordon",
                "net_debt": net_debt,
                "diluted_shares": shares,
                "current_price": price,
                "midyear": True,
            },
        }
        if name == "Base":
            payload["valuation"]["sensitivity"] = {
                "discount_rate_deltas": [-0.01, -0.005, 0.0, 0.005, 0.01],
                "terminal_growth_deltas": [-0.005, 0.0, 0.005],
            }
        try:
            result = run_dcf(payload)
        except FinanceCalculationError as exc:
            return unresolved(f"the calculator rejected the {name} DCF input: {exc}")
        if name == "Base":
            base_result = result
        value = (result.get("result") or {}).get("value_per_share")
        scenarios.append(
            {
                "name": name,
                "growth": growth,
                "value_per_share": value,
                "years": years,
                "discount_rate": discount_rate,
                "terminal_growth": terminal_growth,
                "warnings": result.get("warnings") or [],
            }
        )
        for warning in result.get("warnings") or []:
            if warning not in scenario_warnings:
                scenario_warnings.append(warning)
    base_value = (base_result.get("result") or {}).get("value_per_share")
    if base_value is None:
        return unresolved("the base DCF produced no per-share value")
    sensitivity = (base_result.get("result") or {}).get("sensitivity") or []
    sensitivity_values = [
        float(cell["value_per_share"])
        for cell in sensitivity
        if isinstance(cell, dict) and _is_number(cell.get("value_per_share"))
    ]
    conservative = min(sensitivity_values) if sensitivity_values else float(base_value)
    bear_value = scenarios[0]["value_per_share"]
    bull_value = scenarios[2]["value_per_share"]

    reverse_payload = {
        "entity": pack["company"],
        "as_of": pack["as_of"],
        "currency": currency,
        "valuation": {
            "base_fcff": base_fcf,
            "years": years,
            "discount_rate": discount_rate,
            "terminal_growth": terminal_growth,
            "net_debt": net_debt,
            "diluted_shares": shares,
            "current_price": price,
            "midyear": True,
        },
    }
    try:
        reverse = run_reverse_dcf(reverse_payload)
        reverse_result = reverse.get("result") or {}
        implied_growth = reverse_result.get("implied_fcff_growth")
        implied_status = reverse_result.get("status")
    except FinanceCalculationError:
        implied_growth, implied_status = None, "error"

    if price <= conservative:
        status = GateStatus.MET
        verdict_line = "the current price is at or below the conservative end of the base DCF range"
    elif price <= float(base_value):
        status = GateStatus.CONDITIONAL
        verdict_line = "the current price is below the base DCF value but not the conservative end"
    else:
        status = GateStatus.NOT_MET
        verdict_line = "the current price is above the base DCF value"
    evidence_for = (
        f"At the {pack.get('price_date') or pack.get('as_of')} price of {price:.2f} {currency}/share, "
        f"the base FCFF DCF is {float(base_value):.2f}, the conservative sensitivity end is "
        f"{conservative:.2f}, and the Bear/Bull scenario values are "
        f"{f'{float(bear_value):.2f}' if bear_value is not None else 'N/A'} / "
        f"{f'{float(bull_value):.2f}' if bull_value is not None else 'N/A'}."
    )
    evidence_against = (
        f"G4 is {status.value}: {verdict_line}. {assessment.valuation_rationale}"
    ).strip()
    if implied_growth is not None:
        evidence_against += (
            f" The current price implies uniform FCFF growth of {implied_growth:.1%} for {years} years."
        )
    elif implied_status and implied_status != "solved":
        evidence_against += f" The reverse DCF did not solve within its search bounds ({implied_status})."
    falsifier = (
        f"A durable change in FCFF growth versus the implied {implied_growth:.1%} path, a change in "
        f"WACC/terminal assumptions ({discount_rate:.1%}/{terminal_growth:.1%}), or a price change would change G4."
        if implied_growth is not None
        else "A sourced reassessment of FCFF growth, WACC or terminal assumptions would change G4."
    )
    gate = GateAssessment(
        status=status,
        evidence_for=evidence_for,
        evidence_against=evidence_against,
        falsifier=falsifier,
    )
    summary = (
        f"Base {currency} {float(base_value):.2f}/share; conservative {conservative:.2f}; "
        f"price {price:.2f}; G4 {status.value}."
    )
    valuation = {
        "method": assessment.valuation_method or "FCFF DCF (Gordon terminal value)",
        "applicable": True,
        "rationale": assessment.valuation_rationale,
        "current_price": price,
        "price_date": pack.get("price_date"),
        "conservative_value_per_share": conservative,
        "base_value_per_share": float(base_value),
        "scenarios": scenarios,
        "implied_growth": implied_growth,
        "implied_growth_status": implied_status,
        "summary": summary,
    }
    warnings.extend(scenario_warnings)
    if implied_status and implied_status != "solved":
        warnings.append(f"Reverse DCF did not solve inside the default bounds ({implied_status}).")
    return valuation, gate, warnings


def run_research(
    ticker: str,
    analysis_date: str,
    horizon_years: int,
    llm: Any,
    *,
    emit: Emit | None = None,
) -> dict[str, Any]:
    """Run the single-company Equity Research MVP and return its result dict."""
    _emit(emit, "evidence", "Fetching annual statements, quote and market inputs")
    pack = build_evidence_pack(ticker, analysis_date, horizon_years)
    if not pack.get("periods"):
        raise ResearchError(
            f"No usable annual financial statements were returned for {pack.get('ticker', ticker)}. "
            "finance-00-workflow needs a listed operating company; the report was not produced."
        )
    if not _is_number(pack.get("price")):
        # Quality analysis can still run; the report will carry G4 UNRESOLVED.
        pass

    _emit(emit, "metrics", "Running the deterministic metric calculator")
    try:
        metrics = run_metrics(pack["metrics_input"])
    except FinanceCalculationError as exc:
        raise ResearchError(f"The deterministic metric calculation failed: {exc}") from exc

    _emit(emit, "assessment", "The model is evaluating the evidence and challenging the thesis")
    prompt = _assessment_prompt(pack, metrics)
    assessment = _assess(llm, prompt)

    _emit(emit, "valuation", "Running FCFF DCF scenarios and reverse DCF")
    valuation, g4, valuation_warnings = _valuation(pack, metrics, assessment)

    g3, g3_capped = _cap_gate_without_primary_filing(assessment.g3)
    gates = [
        _gate_dict("G1", "Understandability", assessment.g1),
        _gate_dict("G2", "Durable advantage", assessment.g2),
        _gate_dict("G3", "Stewardship and accounts", g3),
        _gate_dict("G4", "Price and margin of safety", g4),
    ]
    verdict = _decide_verdict(gates)
    data_gaps = list(pack.get("data_gaps", []))
    if g3_capped:
        data_gaps.append(
            "G3 was capped from MET to CONDITIONAL because only vendor statements (Grade C) were supplied, "
            "not primary filings."
        )
    warnings = list(pack.get("warnings", [])) + list(metrics.get("warnings", [])) + valuation_warnings

    _emit(emit, "report", "Writing the research memo")
    result: dict[str, Any] = {
        "schema_version": 1,
        "ticker": pack["ticker"],
        "company": pack["company"],
        "as_of": pack["as_of"],
        "evidence_cutoff": pack["as_of"],
        "price_date": pack.get("price_date"),
        "horizon_years": horizon_years,
        "currency": pack.get("quote_currency") or pack.get("reporting_currency") or "",
        "quote_currency": pack.get("quote_currency") or "",
        "reporting_currency": pack.get("reporting_currency") or "",
        "verdict": verdict,
        "decision_question": assessment.decision_question,
        "assumptions": list(assessment.assumptions),
        "gates": gates,
        "valuation": valuation,
        "data_gaps": data_gaps,
        "warnings": warnings,
        "evidence_count": len(pack.get("evidence", [])),
        "evidence": pack.get("evidence", []),
        "metrics": metrics,
        "assessment": assessment.model_dump(mode="json"),
        "report_markdown": "",
    }
    result["report_markdown"] = render_research_report(result, assessment, metrics)
    return result


__all__ = ["ResearchError", "run_research", "render_review_metrics"]
