"""Offline tests for the finance-00-workflow equity research MVP."""

from __future__ import annotations

import pandas as pd
import pytest

from securityanalysisagents.research import evidence
from securityanalysisagents.research.calculator import (
    FinanceCalculationError,
    run_dcf,
    run_metrics,
    run_reverse_dcf,
)
from securityanalysisagents.research.evidence import build_evidence_pack
from securityanalysisagents.research.pipeline import (
    _decide_verdict,
    run_research,
)
from securityanalysisagents.research.schemas import (
    FailurePath,
    GateAssessment,
    GateStatus,
    LensFinding,
    ResearchAssessment,
)


def metrics_payload() -> dict:
    return {
        "entity": "Example Inc.",
        "as_of": "2026-12-30",
        "currency": "USD",
        "market": {
            "price": 50.0,
            "diluted_shares": 100.0,
            "cash_and_investments": 100.0,
            "debt": 300.0,
            "minority_interest": 0.0,
            "preferred_stock": 0.0,
        },
        "periods": [
            {
                "period": "FY2024",
                "revenue": 800.0,
                "gross_profit": 400.0,
                "operating_income": 160.0,
                "net_income": 100.0,
                "cfo": 160.0,
                "capex": 40.0,
                "sbc": 10.0,
                "da": 20.0,
                "interest_expense": 8.0,
                "tax_expense": 24.0,
                "pretax_income": 124.0,
                "total_assets": 900.0,
                "equity": 400.0,
                "total_debt": 300.0,
                "cash": 90.0,
                "diluted_shares": 100.0,
            },
            {
                "period": "FY2025",
                "revenue": 1000.0,
                "gross_profit": 520.0,
                "operating_income": 220.0,
                "net_income": 150.0,
                "cfo": 230.0,
                "capex": 50.0,
                "sbc": 15.0,
                "da": 25.0,
                "interest_expense": 9.0,
                "tax_expense": 35.0,
                "pretax_income": 140.0,
                "total_assets": 1100.0,
                "equity": 480.0,
                "total_debt": 300.0,
                "cash": 100.0,
                "diluted_shares": 100.0,
            },
        ],
    }


def test_metrics_calculator_returns_definitions_and_nulls():
    result = run_metrics(metrics_payload())
    assert result["metrics"]["revenue_cagr"]["value"] == pytest.approx(0.25)
    assert result["metrics"]["fcf_latest"]["value"] == pytest.approx(180.0)
    assert result["metrics"]["pe_latest"]["value"] == pytest.approx(33.333, abs=0.01)

    without_market = metrics_payload()
    without_market.pop("market")
    missing = run_metrics(without_market)
    assert "pe_latest" not in missing["metrics"]
    assert missing["metrics"]["revenue_cagr"]["value"] == pytest.approx(0.25)


def test_metrics_calculator_rejects_duplicate_periods():
    payload = metrics_payload()
    payload["periods"][1]["period"] = payload["periods"][0]["period"]
    with pytest.raises(FinanceCalculationError):
        run_metrics(payload)


def test_dcf_and_reverse_dcf_are_deterministic():
    dcf = run_dcf(
        {
            "entity": "Example Inc.",
            "as_of": "2026-12-30",
            "currency": "USD",
            "valuation": {
                "fcff_forecast": [180, 198, 218, 240, 264],
                "discount_rate": 0.09,
                "terminal_growth": 0.025,
                "terminal_method": "gordon",
                "net_debt": 80,
                "diluted_shares": 100,
                "current_price": 50,
                "midyear": True,
                "sensitivity": {
                    "discount_rate_deltas": [-0.01, 0, 0.01],
                    "terminal_growth_deltas": [-0.005, 0, 0.005],
                },
            },
        }
    )
    assert dcf["result"]["value_per_share"] > 0
    assert len(dcf["result"]["sensitivity"]) == 9

    reverse = run_reverse_dcf(
        {
            "entity": "Example Inc.",
            "as_of": "2026-12-30",
            "currency": "USD",
            "valuation": {
                "base_fcff": 180,
                "years": 5,
                "discount_rate": 0.09,
                "terminal_growth": 0.025,
                "net_debt": 80,
                "diluted_shares": 100,
                "current_price": 50,
                "midyear": True,
            },
        }
    )
    assert reverse["result"]["status"] in {"solved", "below_bounds", "above_bounds"}
    assert "implied_fcff_growth" in reverse["result"]


class FakeTicker:
    def __init__(self, *, price: float = 50.0, currency: str = "USD", quote_type: str = "EQUITY"):
        self.price = price
        self.info = {
            "longName": "Example Inc.",
            "sector": "Technology",
            "industry": "Software",
            "quoteType": quote_type,
            "currency": currency,
            "financialCurrency": "USD",
            "sharesOutstanding": 100,
        }
        columns = [pd.Timestamp("2024-09-30"), pd.Timestamp("2025-09-30"), pd.Timestamp("2027-09-30")]
        self.income_stmt = pd.DataFrame(
            {
                columns[0]: [800.0, 400.0, 160.0, 100.0, 8.0, 24.0, 124.0],
                columns[1]: [1000.0, 520.0, 220.0, 150.0, 9.0, 35.0, 140.0],
                columns[2]: [1100.0, 600.0, 250.0, 170.0, 9.0, 38.0, 150.0],
            },
            index=[
                "Operating Revenue",
                "Gross Profit",
                "Operating Income",
                "Net Income Common Stockholders",
                "Interest Expense",
                "Tax Provision",
                "Pretax Income",
            ],
        )
        self.balance_sheet = pd.DataFrame(
            {
                columns[0]: [900.0, 400.0, 300.0, 90.0, 100.0],
                columns[1]: [1100.0, 480.0, 300.0, 100.0, 100.0],
                columns[2]: [1200.0, 500.0, 310.0, 120.0, 100.0],
            },
            index=[
                "Total Assets",
                "Stockholders Equity",
                "Total Debt",
                "Cash Cash Equivalents And Short Term Investments",
                "Ordinary Shares Number",
            ],
        )
        self.cashflow = pd.DataFrame(
            {
                columns[0]: [160.0, -40.0, 10.0, 20.0],
                columns[1]: [230.0, -50.0, 15.0, 25.0],
                columns[2]: [250.0, -55.0, 16.0, 27.0],
            },
            index=[
                "Operating Cash Flow",
                "Capital Expenditure",
                "Stock Based Compensation",
                "Depreciation And Amortization",
            ],
        )
        self._price = price

    def history(self, start=None, end=None, auto_adjust=False):
        return pd.DataFrame(
            {"Close": [self._price]},
            index=pd.DatetimeIndex([pd.Timestamp("2025-12-29")]),
        )


def test_evidence_pack_maps_vendor_statements_and_never_claims_grade_a(monkeypatch):
    monkeypatch.setattr(evidence.yf, "Ticker", lambda symbol: FakeTicker())
    pack = build_evidence_pack("TEST", "2026-12-30", 5)

    assert pack["ticker"] == "TEST"
    assert pack["company"] == "Example Inc."
    assert len(pack["periods"]) == 2
    assert pack["periods"][-1]["period"] == "FY2025-09-30"
    assert pack["periods"][-1]["capex"] == 50.0  # positive spend, not yfinance's negative outflow
    assert pack["market"]["price"] == 50.0
    assert all(row["grade"] != "A" for row in pack["evidence"])
    assert any("Only 2 complete" in gap for gap in pack["data_gaps"])
    assert any("minority interest" in gap for gap in pack["data_gaps"])
    assert any("Grade C" in gap for gap in pack["data_gaps"])
    assert pack["valuation_supported"] is True


def test_evidence_pack_excludes_periods_after_cutoff(monkeypatch):
    monkeypatch.setattr(evidence.yf, "Ticker", lambda symbol: FakeTicker())
    pack = build_evidence_pack("TEST", "2025-12-30", 5)
    # The 2027 fiscal year column must not leak into a 2025 review.
    assert pack["periods"][-1]["period"].startswith("FY2025")
    assert all("FY2027" not in period["period"] for period in pack["periods"])


def test_currency_mismatch_withholds_market_and_valuation(monkeypatch):
    monkeypatch.setattr(evidence.yf, "Ticker", lambda symbol: FakeTicker(currency="HKD"))
    pack = build_evidence_pack("TEST", "2026-12-30", 5)
    assert pack["market"] is None
    assert pack["valuation_supported"] is False
    assert any("differs from quote currency" in gap for gap in pack["data_gaps"])


def test_non_equity_security_is_not_forced_through_dcf(monkeypatch):
    monkeypatch.setattr(evidence.yf, "Ticker", lambda symbol: FakeTicker(quote_type="ETF"))
    pack = build_evidence_pack("TEST", "2026-12-30", 5)
    assert pack["valuation_supported"] is False
    assert "listed operating companies" in pack["valuation_unsupported_reason"]


def _assessment(**overrides) -> ResearchAssessment:
    def gate(status: str) -> GateAssessment:
        return GateAssessment(
            status=GateStatus(status),
            evidence_for="evidence for",
            evidence_against="evidence against",
            falsifier="observable falsifier",
        )

    data = {
        "decision_question": "Does the evidence support owning Example Inc. for five years at 50 USD on 2026-12-30?",
        "assumptions": ["The business keeps its cash conversion", "Margins stay above 15%", "The price implies achievable growth"],
        "business_summary": "Example Inc. sells software subscriptions and earns a gross margin near 52%.",
        "g1": gate("MET"),
        "g2": gate("MET"),
        "g3": gate("MET"),
        "valuation_applicable": True,
        "valuation_method": "FCFF DCF (Gordon terminal value)",
        "valuation_rationale": "The company is a non-financial operating company with positive FCF.",
        "discount_rate": 0.10,
        "terminal_growth": 0.02,
        "years": 5,
        "bear_fcff_growth": 0.0,
        "base_fcff_growth": 0.05,
        "bull_fcff_growth": 0.10,
        "gate_interpretation": "G1 and G2 are based on the evidence; G3 needs filings.",
        "bear_case": "A recession cuts new subscriptions.",
        "bear_response": "Cash conversion is still 153% of net income.",
        "premortem": [
            FailurePath(path="Customers leave -> revenue falls", early_signal="churn rises"),
            FailurePath(path="Margins compress -> FCF falls", early_signal="gross margin falls"),
            FailurePath(path="Dilution -> per-share value falls", early_signal="share count rises"),
        ],
        "lenses": [
            LensFinding(lens="Compounder", case_in_one_sentence="a, b", depends_on="a", resolved_by="b"),
            LensFinding(lens="Deep value", case_in_one_sentence="a, b", depends_on="a", resolved_by="b"),
            LensFinding(lens="Innovation / growth", case_in_one_sentence="a, b", depends_on="a", resolved_by="b"),
            LensFinding(lens="Skeptical accountant", case_in_one_sentence="a, b", depends_on="a", resolved_by="b"),
        ],
        "bias_check": "No recency anchor; checked the bear case.",
        "upgrade_trigger": "Audited filings confirm the cash conversion.",
        "downgrade_trigger": "Gross margin falls below 45%.",
        "next_data": "The latest audited 10-K.",
    }
    data.update(overrides)
    return ResearchAssessment(**data)


class FakeLLM:
    def __init__(self, result: ResearchAssessment):
        self.result = result
        self.prompt = ""

    def with_structured_output(self, schema):
        outer = self

        class Structured:
            def invoke(self, prompt):
                outer.prompt = prompt
                return outer.result

        return Structured()


def _patched(monkeypatch):
    monkeypatch.setattr(evidence.yf, "Ticker", lambda symbol: FakeTicker())


def test_pipeline_returns_gates_report_and_research_verdict(monkeypatch):
    _patched(monkeypatch)
    result = run_research("TEST", "2026-12-30", 5, FakeLLM(_assessment()))

    assert result["verdict"] == "WATCH"  # G3 is capped to CONDITIONAL without primary filings
    assert len(result["gates"]) == 4
    assert result["gates"][2]["status"] == "CONDITIONAL"
    assert any("capped from MET" in gap for gap in result["data_gaps"])
    assert result["valuation"]["applicable"] is True
    assert "## 4. Quality gates" in result["report_markdown"]
    assert "## 6. Valuation" in result["report_markdown"]
    assert "Research verdict: WATCH" in result["report_markdown"]
    assert "S1" in result["report_markdown"]
    assert result["evidence_count"] > 0


def test_pipeline_keeps_not_met_gates_and_verdict_rules(monkeypatch):
    _patched(monkeypatch)
    assessment = _assessment(g1=GateAssessment(status=GateStatus.NOT_MET, evidence_for="", evidence_against="", falsifier=""))
    result = run_research("TEST", "2026-12-30", 5, FakeLLM(assessment))
    assert result["verdict"] == "NO THESIS"


def test_verdict_rules_do_not_average_gates():
    def status(g1, g2, g3, g4):
        return [
            {"id": "G1", "status": g1},
            {"id": "G2", "status": g2},
            {"id": "G3", "status": g3},
            {"id": "G4", "status": g4},
        ]
    assert _decide_verdict(status("NOT MET", "MET", "MET", "MET")) == "NO THESIS"
    assert _decide_verdict(status("MET", "NOT MET", "MET", "MET")) == "PASS"
    assert _decide_verdict(status("MET", "MET", "NOT MET", "MET")) == "PASS"
    assert _decide_verdict(status("MET", "MET", "MET", "NOT MET")) == "WATCH"
    assert _decide_verdict(status("MET", "MET", "MET", "CONDITIONAL")) == "WATCH"
    assert _decide_verdict(status("MET", "MET", "MET", "MET")) == "CANDIDATE"
    assert _decide_verdict(status("UNRESOLVED", "MET", "MET", "MET")) == "NO THESIS"


def test_pipeline_reports_missing_valuation_instead_of_fabricating(monkeypatch):
    monkeypatch.setattr(evidence.yf, "Ticker", lambda symbol: FakeTicker(currency="HKD"))
    assessment = _assessment()
    result = run_research("TEST", "2026-12-30", 5, FakeLLM(assessment))
    assert result["gates"][3]["status"] == "UNRESOLVED"
    assert result["valuation"]["applicable"] is False
    assert "Valuation not computed" in result["report_markdown"]
    assert result["verdict"] == "WATCH"
