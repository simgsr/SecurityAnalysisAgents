"""Deterministic evidence pack for a single-company equity research review.

This is the fetch step of ``finance-00-workflow``: annual statements, a dated
quote and market-bridge inputs from the app's existing yfinance data path.  It
does not use model memory and it does not invent missing values.  The vendor
data is labelled Grade C (statements) / B (quote); no audited filing is claimed.

The resulting dict feeds both the calculator and the one structured LLM
assessment call.  It is deliberately plain JSON so it can be saved as the
calculation record beside the memo.
"""

from __future__ import annotations

import math
from datetime import date, datetime, timedelta
from typing import Any

import pandas as pd
import yfinance as yf

from securityanalysisagents.dataflows.symbol_utils import normalize_symbol

# The calculator's accepted period fields and the yfinance row names we read.
# Ordered oldest→newest later; the first non-missing alias wins.
_PERIOD_FIELDS: tuple[tuple[str, str, tuple[str, ...]], ...] = (
    ("revenue", "income", ("Operating Revenue", "Total Revenue")),
    ("gross_profit", "income", ("Gross Profit",)),
    ("operating_income", "income", ("Operating Income", "Total Operating Income As Reported")),
    ("net_income", "income", ("Net Income Common Stockholders", "Net Income", "Net Income Including Noncontrolling Interests")),
    ("interest_expense", "income", ("Interest Expense", "Interest Expense Non Operating")),
    ("tax_expense", "income", ("Tax Provision",)),
    ("pretax_income", "income", ("Pretax Income",)),
    ("total_assets", "balance", ("Total Assets",)),
    ("equity", "balance", ("Stockholders Equity", "Common Stock Equity")),
    ("total_debt", "balance", ("Total Debt",)),
    ("cash", "balance", ("Cash Cash Equivalents And Short Term Investments", "Cash And Cash Equivalents")),
    ("diluted_shares", "balance", ("Ordinary Shares Number", "Share Issued")),
    ("cfo", "cash", ("Operating Cash Flow",)),
    ("capex", "cash", ("Capital Expenditure",)),
    ("sbc", "cash", ("Stock Based Compensation",)),
    ("da", "cash", ("Depreciation And Amortization", "Depreciation Amortization Depletion")),
)

_LABELS = {
    "revenue": "Revenue",
    "gross_profit": "Gross profit",
    "operating_income": "Operating income",
    "net_income": "Net income",
    "interest_expense": "Interest expense",
    "tax_expense": "Tax expense",
    "pretax_income": "Pretax income",
    "total_assets": "Total assets",
    "equity": "Stockholders' equity",
    "total_debt": "Total debt",
    "cash": "Cash and short-term investments",
    "diluted_shares": "Shares outstanding",
    "cfo": "Operating cash flow",
    "capex": "Capital expenditure",
    "sbc": "Stock-based compensation",
    "da": "Depreciation and amortization",
}

_SPECIAL_FINANCIAL_INDUSTRY_WORDS = (
    "bank",
    "insurance",
    "insurer",
    "reit",
    "asset management",
    "capital markets",
)


def _clean(value: Any) -> Any:
    if value is None:
        return None
    try:
        if pd.isna(value):
            return None
    except (TypeError, ValueError):
        pass
    return value


def _number(value: Any) -> float | None:
    value = _clean(value)
    if value is None or isinstance(value, bool):
        return None
    try:
        number = float(value)
    except (TypeError, ValueError):
        return None
    return number if math.isfinite(number) else None


def _text(value: Any) -> str:
    value = _clean(value)
    return str(value).strip() if value is not None else ""


def _parse_iso_date(value: str) -> date:
    return datetime.strptime(value[:10], "%Y-%m-%d").date()


def _column_date(column: Any) -> date | None:
    if isinstance(column, pd.Timestamp):
        return column.date()
    if isinstance(column, datetime):
        return column.date()
    if isinstance(column, date):
        return column
    if isinstance(column, str):
        try:
            return _parse_iso_date(column)
        except ValueError:
            return None
    return None


def _value(df: pd.DataFrame | None, column: Any, names: tuple[str, ...]) -> float | None:
    if df is None or column not in getattr(df, "columns", []):
        return None
    for name in names:
        if name in df.index:
            value = _number(df.at[name, column])
            if value is not None:
                return value
    return None


def _fmt_number(value: float) -> str:
    if abs(value) >= 1_000_000:
        return f"{value:,.0f}"
    return f"{value:,.4g}"


class _MissingValue:
    """Marker used in data-gap strings so no missing value silently becomes 0."""


def _quote_history(ticker: Any, cutoff: date) -> tuple[float | None, str | None]:
    """Return the last close at or before the evidence cutoff, and its date."""
    start = (cutoff - timedelta(days=75)).isoformat()
    end = (cutoff + timedelta(days=1)).isoformat()
    try:
        history = ticker.history(start=start, end=end, auto_adjust=False)
    except Exception:
        return None, None
    if history is None or getattr(history, "empty", True):
        return None, None
    rows: list[tuple[date, float]] = []
    for index, row in history.iterrows():
        column_date = index.date() if hasattr(index, "date") else _column_date(index)
        if column_date is None or column_date > cutoff:
            continue
        close = _number(row.get("Close"))
        if close is not None:
            rows.append((column_date, close))
    if not rows:
        return None, None
    rows.sort(key=lambda item: item[0])
    last_date, last_close = rows[-1]
    return last_close, last_date.isoformat()


def _is_financial_company(sector: str, industry: str) -> bool:
    if "financial" in sector.lower():
        return True
    lowered = industry.lower()
    return any(word in lowered for word in _SPECIAL_FINANCIAL_INDUSTRY_WORDS)


def build_evidence_pack(ticker: str, analysis_date: str, horizon_years: int = 5) -> dict[str, Any]:
    """Fetch and normalise the evidence pack for one listing.

    Parameters
    ----------
    ticker:
        User spelling or canonical symbol (normalised by the existing
        ``normalize_symbol`` helper).
    analysis_date:
        Evidence cut-off in YYYY-MM-DD form. Statement periods after it and
        prices after it are excluded.
    horizon_years:
        The user's holding horizon, carried into the decision question.

    The function never raises for missing vendor fields: it records a data gap
    and returns the partial pack, which the pipeline turns into ``NO THESIS`` or
    ``WATCH`` rather than a fabricated result.
    """
    canonical = normalize_symbol(ticker)
    cutoff = _parse_iso_date(analysis_date)
    try:
        ticker_obj = yf.Ticker(canonical)
    except Exception as exc:  # noqa: BLE001 — vendor access must degrade loudly
        raise RuntimeError(f"Could not open the market data session for {canonical}: {exc}") from exc

    info: dict[str, Any] = {}
    try:
        raw_info = ticker_obj.info
        if isinstance(raw_info, dict):
            info = raw_info
    except Exception:
        info = {}

    def _frame(name: str) -> pd.DataFrame | None:
        try:
            frame = getattr(ticker_obj, name)
        except Exception:
            return None
        return frame if isinstance(frame, pd.DataFrame) else None

    income, balance, cashflow = _frame("income_stmt"), _frame("balance_sheet"), _frame("cashflow")
    frames = {"income": income, "balance": balance, "cash": cashflow}

    company = _text(info.get("longName")) or _text(info.get("shortName")) or canonical
    sector = _text(info.get("sector"))
    industry = _text(info.get("industry"))
    quote_type = _text(info.get("quoteType")).upper()
    quote_currency = _text(info.get("currency")).upper()
    reporting_currency = _text(info.get("financialCurrency")).upper()

    # Union of date columns up to the cutoff, oldest first.
    columns: dict[date, Any] = {}
    for frame in frames.values():
        if frame is None:
            continue
        for column in frame.columns:
            column_date = _column_date(column)
            if column_date is not None and column_date <= cutoff:
                columns[column_date] = column
    ordered_columns = [columns[key] for key in sorted(columns)]

    periods: list[dict[str, Any]] = []
    field_rows: list[tuple[date, dict[str, Any]]] = []
    excluded_periods: list[str] = []
    for column in ordered_columns:
        column_date = _column_date(column)
        if column_date is None:
            continue
        values: dict[str, float] = {}
        for field, frame_name, names in _PERIOD_FIELDS:
            value = _value(frames[frame_name], column, names)
            if value is not None:
                if field == "capex":
                    # yfinance reports capex as a negative cash outflow; the
                    # calculator's contract wants a positive spend.
                    value = abs(value)
                values[field] = value
        # A period with no revenue or no income/cash data is an empty vendor
        # column, not a usable fiscal year. Do not turn it into a row of zeros.
        if "revenue" not in values and "net_income" not in values and "total_assets" not in values:
            excluded_periods.append(column_date.isoformat())
            continue
        label = f"FY{column_date.isoformat()}"
        period = {"period": label, **values}
        periods.append(period)
        field_rows.append((column_date, period))

    # Price is a dated market observation, never inferred from memory.
    price, price_date = _quote_history(ticker_obj, cutoff)

    # Latest balance-sheet inputs for the market bridge.
    latest_balance = None
    if balance is not None and getattr(balance, "columns", None) is not None:
        balance_columns = [
            (column_date, column)
            for column in balance.columns
            if (column_date := _column_date(column)) is not None and column_date <= cutoff
        ]
        if balance_columns:
            latest_balance = max(balance_columns, key=lambda item: item[0])[1]
    shares_from_info = _number(info.get("sharesOutstanding"))
    shares = shares_from_info
    latest_balance_shares = _value(
        balance, latest_balance, ("Ordinary Shares Number", "Share Issued")
    ) if latest_balance is not None else None
    if shares is None:
        shares = latest_balance_shares
    latest_debt = _value(balance, latest_balance, ("Total Debt",)) if latest_balance is not None else None
    latest_cash = _value(
        balance,
        latest_balance,
        ("Cash Cash Equivalents And Short Term Investments", "Cash And Cash Equivalents"),
    ) if latest_balance is not None else None
    latest_minority = _value(balance, latest_balance, ("Minority Interest",)) if latest_balance is not None else None
    latest_preferred = _value(balance, latest_balance, ("Preferred Stock",)) if latest_balance is not None else None

    data_gaps: list[str] = []
    warnings: list[str] = []
    if len(periods) < 5:
        data_gaps.append(
            f"Only {len(periods)} complete fiscal year(s) of vendor statements are available; "
            "the workflow asks for five to ten years."
        )
    if excluded_periods:
        data_gaps.append(
            "Vendor statement period(s) with no usable income/asset data were excluded: "
            + ", ".join(excluded_periods)
            + "."
        )
    if not reporting_currency or not quote_currency:
        data_gaps.append("Quote currency or reporting currency was not reported by the vendor.")
    elif reporting_currency != quote_currency:
        data_gaps.append(
            f"Reporting currency {reporting_currency} differs from quote currency "
            f"{quote_currency}; FX conversion was not sourced, so market multiples and "
            "FCFF DCF are withheld."
        )
    if not quote_type:
        data_gaps.append("The vendor did not identify the security type (quoteType).")
    elif quote_type != "EQUITY":
        data_gaps.append(
            f"Vendor quote type is {quote_type}; finance-00-workflow targets listed "
            "operating companies, not funds, ETFs or other structures."
        )
    if shares_from_info is not None:
        data_gaps.append(
            "Fully diluted share count is not supplied by the vendor; basic shares "
            "outstanding from company info are used for per-share calculations."
        )
    elif latest_balance_shares is not None:
        data_gaps.append(
            "Fully diluted share count is not supplied by the vendor; the latest "
            "reported ordinary share count is used for per-share calculations."
        )
    if latest_balance is not None and (latest_minority is None or latest_preferred is None):
        missing = [name for name, value in (("minority interest", latest_minority), ("preferred stock", latest_preferred)) if value is None]
        data_gaps.append(
            "The vendor statement does not report " + " and ".join(missing)
            + "; it is treated as 0 only for the market bridge and is flagged, not hidden."
        )
    if price is None:
        data_gaps.append("No closing price at or before the evidence cut-off was available.")
    elif price_date and price_date != analysis_date:
        data_gaps.append(
            f"The latest price supplied is the {price_date} close, not an {analysis_date} intraday quote."
        )
    data_gaps.append(
        "Statements and quote come from Yahoo Finance via yfinance (vendor Grade C for "
        "statements, B for the quote), not an audited filing. No Grade A filing locator "
        "was retrieved."
    )
    if not sector:
        data_gaps.append("Sector classification was not reported by the vendor.")
    if _is_financial_company(sector, industry):
        data_gaps.append(
            f"{sector or 'Financial'}"
            + (f" / {industry}" if industry else "")
            + " needs bank/insurer/REIT-specific valuation; FCFF DCF is not applied in this MVP."
        )

    # Market object: only when every input is present and currencies match.
    market: dict[str, float] | None = None
    market_reason: str | None = None
    if quote_type != "EQUITY":
        market_reason = "security type is not a listed operating company"
    elif not reporting_currency or not quote_currency or reporting_currency != quote_currency:
        market_reason = "reporting and quote currencies differ; no FX conversion was sourced"
    elif price is None:
        market_reason = "no price at or before the evidence cutoff"
    elif shares is None or latest_debt is None or latest_cash is None:
        market_reason = "shares, debt or cash was not reported by the vendor"
    else:
        market = {
            "price": price,
            "diluted_shares": shares,
            "cash_and_investments": latest_cash,
            "debt": latest_debt,
            "minority_interest": latest_minority if latest_minority is not None else 0.0,
            "preferred_stock": latest_preferred if latest_preferred is not None else 0.0,
        }

    valuation_unsupported_reason: str | None = None
    if quote_type != "EQUITY":
        valuation_unsupported_reason = (
            "finance-00-workflow is for listed operating companies; the vendor quote type is "
            f"{quote_type or 'UNKNOWN'}."
        )
    elif _is_financial_company(sector, industry):
        valuation_unsupported_reason = (
            "This sector/industry needs a bank/insurer/REIT-specific method; FCFF DCF is not used in this MVP."
        )
    elif market is None:
        valuation_unsupported_reason = market_reason or "market bridge inputs are incomplete"
    elif reporting_currency != quote_currency:
        valuation_unsupported_reason = "reporting currency differs from quote currency"
    elif latest_balance is not None:
        # Pairing a current quote with a stale balance sheet is a state we must
        # name rather than silently accept.
        latest_date = _column_date(latest_balance)
        if latest_date is not None and price_date:
            data_gaps.append(
                f"Market multiples pair the {price_date} price with the balance sheet at "
                f"{latest_date.isoformat()}; they are not the same date."
            )

    # Evidence register: one row per material numeric input + quote + shares.
    evidence: list[dict[str, Any]] = []
    evidence_id = 0
    unit = reporting_currency or "currency"
    for column_date, period in field_rows:
        for field, _frame_name, _names in _PERIOD_FIELDS:
            if field not in period:
                continue
            value = period[field]
            evidence_id += 1
            evidence.append(
                {
                    "id": f"S{evidence_id}",
                    "claim": f"{_LABELS.get(field, field)} for {period['period']}",
                    "value": _fmt_number(value),
                    "period": period["period"],
                    "unit": "shares" if field == "diluted_shares" else unit,
                    "source": "Yahoo Finance via yfinance",
                    "locator": f"annual {field} statement column {column_date.isoformat()}",
                    "grade": "C",
                    "kind": "fact",
                    "status": "vendor-only",
                }
            )
    if shares is not None:
        evidence_id += 1
        evidence.append(
            {
                "id": f"S{evidence_id}",
                "claim": "Shares used for per-share calculations",
                "value": _fmt_number(shares),
                "period": price_date or analysis_date,
                "unit": "shares",
                "source": "Yahoo Finance via yfinance (company info / latest balance sheet)",
                "locator": "sharesOutstanding / Ordinary Shares Number",
                "grade": "B",
                "kind": "fact",
                "status": "vendor-only",
            }
        )
    if price is not None:
        evidence_id += 1
        evidence.append(
            {
                "id": f"S{evidence_id}",
                "claim": "Closing price",
                "value": f"{price:.2f}",
                "period": price_date or analysis_date,
                "unit": quote_currency or "quote currency",
                "source": "Yahoo Finance price history",
                "locator": "history.Close, last row at or before evidence cutoff",
                "grade": "B",
                "kind": "fact",
                "status": "vendor-only",
            }
        )

    # The calculator input: only sourced values and explicit assumptions.
    metrics_input: dict[str, Any] = {
        "entity": company,
        "as_of": analysis_date,
        "currency": reporting_currency or unit,
        "sources": [
            "Yahoo Finance via yfinance — annual statements (Grade C)",
            "Yahoo Finance via yfinance — closing price (Grade B)",
        ],
        "periods": periods,
    }
    if market is not None:
        metrics_input["market"] = market

    return {
        "ticker": canonical,
        "company": company,
        "as_of": analysis_date,
        "horizon_years": horizon_years,
        "quote_type": quote_type,
        "sector": sector,
        "industry": industry,
        "quote_currency": quote_currency,
        "reporting_currency": reporting_currency,
        "price": price,
        "price_date": price_date,
        "periods": periods,
        "market": market,
        "metrics_input": metrics_input,
        "evidence": evidence,
        "data_gaps": data_gaps,
        "warnings": warnings,
        "valuation_supported": valuation_unsupported_reason is None,
        "valuation_unsupported_reason": valuation_unsupported_reason,
    }
