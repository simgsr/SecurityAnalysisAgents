"""Structured evidence-first equity research models (finance-00-workflow MVP).

These are the app-facing subset of the workflow: one long-horizon research
verdict per ticker, with explicit gates, valuation assumptions, a pre-mortem
and a memo. The trading graph's ``Buy / Hold / Sell`` ratings are deliberately
a separate vocabulary — see docs/PLAN-finance-research.md.
"""

from __future__ import annotations

from enum import Enum
from typing import Literal

from pydantic import BaseModel, Field


class GateStatus(str, Enum):
    MET = "MET"
    CONDITIONAL = "CONDITIONAL"
    NOT_MET = "NOT MET"
    UNRESOLVED = "UNRESOLVED"


class ResearchVerdict(str, Enum):
    CANDIDATE = "CANDIDATE"
    WATCH = "WATCH"
    PASS = "PASS"
    NO_THESIS = "NO THESIS"


class GateAssessment(BaseModel):
    """One quality gate. A failed gate is never offset by a strong neighbour."""

    status: GateStatus = Field(
        description=(
            "One of MET, CONDITIONAL, NOT MET, UNRESOLVED. Use NOT MET only "
            "when the supplied evidence shows the gate fails; UNRESOLVED when "
            "the evidence needed to decide was not supplied."
        )
    )
    evidence_for: str = Field(
        description="Specific evidence for this gate, with S# evidence IDs where possible."
    )
    evidence_against: str = Field(
        description="Specific evidence against this gate, or why the evidence is missing."
    )
    falsifier: str = Field(
        description="One observable development or data point that would change this gate."
    )


class FailurePath(BaseModel):
    path: str = Field(description="Causal chain, not a one-word label.")
    early_signal: str = Field(description="Earliest observable signal that this path is starting.")


class LensFinding(BaseModel):
    lens: Literal["Compounder", "Deep value", "Innovation / growth", "Skeptical accountant"]
    case_in_one_sentence: str
    depends_on: str = Field(description="The assumption this lens's case rests on.")
    resolved_by: str = Field(description="The evidence or event that would resolve the disagreement.")


class ResearchAssessment(BaseModel):
    """The one structured LLM call in the research pipeline.

    Everything numeric is supplied by the deterministic evidence pack and the
    calculator; the model frames, interprets, assigns G1–G3 and challenges the
    thesis. G4 and the final verdict are computed from the numbers by code.
    """

    decision_question: str = Field(
        description=(
            "One sentence naming the company, the action being considered, the "
            "current price and date, and the holding horizon."
        )
    )
    assumptions: list[str] = Field(
        description="Exactly three testable assumptions that must be true for the thesis."
    )
    business_summary: str = Field(
        description=(
            "Two to four paragraphs on how the company makes money, its segments, "
            "unit economics and industry structure, using only the supplied evidence."
        )
    )

    g1: GateAssessment = Field(description="G1 — Understandability of the business mechanism.")
    g2: GateAssessment = Field(description="G2 — Durable advantage (benefit AND barrier).")
    g3: GateAssessment = Field(description="G3 — Stewardship and accounts.")

    valuation_applicable: bool = Field(
        description=(
            "True only if an FCFF DCF can be meaningfully supported by the "
            "supplied evidence and the company is an operating non-financial "
            "company with positive FCF and matching quote/reporting currencies. "
            "Banks, insurers, REITs and non-operating companies must be false."
        )
    )
    valuation_method: str = Field(
        description="Short description of the valuation method; e.g. 'FCFF DCF (Gordon terminal value)'."
    )
    valuation_rationale: str = Field(
        description="Why this method fits, what the main assumptions are, and what could invalidate them."
    )
    discount_rate: float = Field(description="WACC/WACC-like discount rate as a decimal, e.g. 0.09.")
    terminal_growth: float = Field(description="Gordon terminal growth as a decimal, e.g. 0.025.")
    years: int = Field(description="Explicit FCFF forecast horizon in years, 3 to 10.")
    bear_fcff_growth: float = Field(description="Annual FCFF growth for the bear case as a decimal.")
    base_fcff_growth: float = Field(description="Annual FCFF growth for the base case as a decimal.")
    bull_fcff_growth: float = Field(description="Annual FCFF growth for the bull case as a decimal.")

    gate_interpretation: str = Field(
        description="Why each gate status follows. Never average the gates or score them."
    )
    bear_case: str = Field(description="Strongest steel-man bear case from a competent skeptic.")
    bear_response: str = Field(
        description="Evidence-based response; say 'not rebutted' where that is the truth."
    )
    premortem: list[FailurePath] = Field(
        description="Exactly three most plausible failure paths, ranked by plausibility."
    )
    lenses: list[LensFinding] = Field(
        description="The four thinking lenses applied to the same evidence (no voting)."
    )
    bias_check: str = Field(
        description="A specific confirmation/anchoring/recency/authority check and any correction it caused."
    )
    upgrade_trigger: str = Field(description="Specific observable development that would upgrade the verdict.")
    downgrade_trigger: str = Field(description="Specific observable development that would downgrade the verdict.")
    next_data: str = Field(description="The next highest-value missing piece of evidence and why it matters.")
