#!/usr/bin/env python3
"""Deterministic financial calculations for finance-00-workflow.

The script is intentionally dependency-free and offline. It never fetches data
and never edits its input. Missing inputs remain missing; they are not treated
as zero.

Commands:
  metrics      Financial-quality and current-market ratios
  dcf          FCFF DCF with optional WACC x terminal-growth sensitivity
  reverse-dcf  Uniform FCFF growth implied by the current enterprise value
"""

from __future__ import annotations

import argparse
import json
import math
import sys
from pathlib import Path
from typing import Any


SCHEMA_VERSION = 1
MAX_INPUT_BYTES = 5_000_000


class InputError(ValueError):
    """A user-correctable input problem."""


def _is_number(value: Any) -> bool:
    return (
        isinstance(value, (int, float))
        and not isinstance(value, bool)
        and math.isfinite(float(value))
    )


def _number(
    obj: dict[str, Any],
    key: str,
    context: str,
    *,
    minimum: float | None = None,
    maximum: float | None = None,
    strictly_positive: bool = False,
) -> float:
    if key not in obj or obj[key] is None:
        raise InputError(f"{context}.{key} is required and must be a number")
    value = obj[key]
    if not _is_number(value):
        raise InputError(f"{context}.{key} must be a finite number")
    value = float(value)
    if strictly_positive and value <= 0:
        raise InputError(f"{context}.{key} must be greater than zero")
    if minimum is not None and value < minimum:
        raise InputError(f"{context}.{key} must be >= {minimum}")
    if maximum is not None and value > maximum:
        raise InputError(f"{context}.{key} must be <= {maximum}")
    return value


def _optional_number(
    obj: dict[str, Any],
    key: str,
    context: str,
    *,
    minimum: float | None = None,
) -> float | None:
    if key not in obj or obj[key] is None:
        return None
    value = obj[key]
    if not _is_number(value):
        raise InputError(f"{context}.{key} must be a finite number when present")
    value = float(value)
    if minimum is not None and value < minimum:
        raise InputError(f"{context}.{key} must be >= {minimum}")
    return value


def _metadata(data: dict[str, Any]) -> dict[str, Any]:
    meta = {
        "schema_version": SCHEMA_VERSION,
        "command": data["_command"],
    }
    for key in ("entity", "as_of", "currency"):
        value = data.get(key)
        if value is not None:
            if not isinstance(value, str) or not value.strip():
                raise InputError(f"{key} must be a non-empty string when present")
            meta[key] = value.strip()
    if "sources" in data:
        meta["sources"] = data["sources"]
    return meta


def _metric(
    value: float | None,
    unit: str,
    period: str,
    formula: str,
    reason: str | None = None,
) -> dict[str, Any]:
    item: dict[str, Any] = {
        "value": value,
        "unit": unit,
        "period": period,
        "formula": formula,
    }
    if value is None and reason:
        item["reason"] = reason
    return item


def _parse_periods(data: dict[str, Any]) -> list[dict[str, Any]]:
    periods = data.get("periods")
    if not isinstance(periods, list) or not periods:
        raise InputError("periods must be a non-empty list ordered oldest to newest")
    if len(periods) > 50:
        raise InputError("periods is limited to 50 entries")

    allowed = {
        "period",
        "revenue",
        "gross_profit",
        "operating_income",
        "net_income",
        "cfo",
        "capex",
        "sbc",
        "da",
        "interest_expense",
        "tax_expense",
        "pretax_income",
        "total_assets",
        "equity",
        "total_debt",
        "cash",
        "diluted_shares",
    }
    nonnegative = {
        "revenue",
        "capex",
        "sbc",
        "da",
        "interest_expense",
        "total_assets",
        "total_debt",
        "cash",
        "diluted_shares",
    }
    parsed: list[dict[str, Any]] = []
    seen: set[str] = set()
    for index, raw in enumerate(periods):
        context = f"periods[{index}]"
        if not isinstance(raw, dict):
            raise InputError(f"{context} must be an object")
        unknown = sorted(set(raw) - allowed)
        if unknown:
            raise InputError(f"{context} has unknown fields: {', '.join(unknown)}")
        period = raw.get("period")
        if not isinstance(period, str) or not period.strip():
            raise InputError(f"{context}.period must be a non-empty string")
        period = period.strip()
        if period in seen:
            raise InputError(f"{context}.period is duplicated: {period}")
        seen.add(period)
        item: dict[str, Any] = {"period": period}
        for key in allowed - {"period"}:
            value = _optional_number(
                raw,
                key,
                context,
                minimum=0 if key in nonnegative else None,
            )
            if value is not None:
                item[key] = value
        parsed.append(item)
    return parsed


def _parse_market(data: dict[str, Any]) -> dict[str, float] | None:
    if "market" not in data or data["market"] is None:
        return None
    raw = data["market"]
    if not isinstance(raw, dict):
        raise InputError("market must be an object when present")
    allowed = {
        "price",
        "diluted_shares",
        "cash_and_investments",
        "debt",
        "minority_interest",
        "preferred_stock",
    }
    unknown = sorted(set(raw) - allowed)
    if unknown:
        raise InputError(f"market has unknown fields: {', '.join(unknown)}")
    market = {
        "price": _number(raw, "price", "market", strictly_positive=True),
        "diluted_shares": _number(
            raw, "diluted_shares", "market", strictly_positive=True
        ),
        "cash_and_investments": _number(
            raw, "cash_and_investments", "market", minimum=0
        ),
        "debt": _number(raw, "debt", "market", minimum=0),
        "minority_interest": _number(raw, "minority_interest", "market", minimum=0),
        "preferred_stock": _number(raw, "preferred_stock", "market", minimum=0),
    }
    return market


def _ratio(
    numerator: float | None,
    denominator: float | None,
    *,
    allow_negative_denominator: bool = False,
) -> float | None:
    if numerator is None or denominator is None:
        return None
    if denominator == 0:
        return None
    if denominator < 0 and not allow_negative_denominator:
        return None
    return numerator / denominator


def _average(*values: float | None) -> float | None:
    present = [value for value in values if value is not None]
    if len(present) != len(values) or not present:
        return None
    return sum(present) / len(present)


def compute_metrics(data: dict[str, Any]) -> dict[str, Any]:
    periods = _parse_periods(data)
    market = _parse_market(data)
    normalized_tax_rate = _optional_number(
        data, "normalized_tax_rate", "input", minimum=0
    )
    if normalized_tax_rate is not None and normalized_tax_rate >= 1:
        raise InputError("normalized_tax_rate must be below 1")

    first, latest = periods[0], periods[-1]
    previous = periods[-2] if len(periods) >= 2 else None
    currency = str(data.get("currency") or "currency")
    warnings: list[str] = []
    metrics: dict[str, dict[str, Any]] = {}

    latest_period = latest["period"]
    periods_span = f"{first['period']} to {latest['period']}"

    if len(periods) < 2:
        warnings.append("Only one period supplied; growth, trend and average-based metrics are unavailable.")

    revenue_cagr = None
    if (
        len(periods) >= 2
        and first.get("revenue", 0) > 0
        and latest.get("revenue", 0) > 0
    ):
        revenue_cagr = (
            (latest["revenue"] / first["revenue"]) ** (1 / (len(periods) - 1)) - 1
        )
    metrics["revenue_cagr"] = _metric(
        revenue_cagr,
        "ratio",
        periods_span,
        "(latest revenue / earliest revenue)^(1/(periods-1)) - 1",
        "requires at least two periods with positive revenue",
    )

    latest_revenue_growth = None
    if previous and previous.get("revenue", 0) > 0 and latest.get("revenue") is not None:
        latest_revenue_growth = latest["revenue"] / previous["revenue"] - 1
    metrics["revenue_growth_latest"] = _metric(
        latest_revenue_growth,
        "ratio",
        latest_period,
        "latest revenue / previous revenue - 1",
        "requires the previous period and positive previous revenue",
    )

    metrics["gross_margin_latest"] = _metric(
        _ratio(latest.get("gross_profit"), latest.get("revenue")),
        "ratio",
        latest_period,
        "gross profit / revenue",
        "requires revenue > 0 and gross_profit",
    )
    metrics["operating_margin_latest"] = _metric(
        _ratio(latest.get("operating_income"), latest.get("revenue")),
        "ratio",
        latest_period,
        "operating income / revenue",
        "requires revenue > 0 and operating_income",
    )
    metrics["net_margin_latest"] = _metric(
        _ratio(latest.get("net_income"), latest.get("revenue")),
        "ratio",
        latest_period,
        "net income / revenue",
        "requires revenue > 0 and net_income",
    )

    fcf = None
    if latest.get("cfo") is not None and latest.get("capex") is not None:
        fcf = latest["cfo"] - latest["capex"]
    metrics["fcf_latest"] = _metric(
        fcf,
        currency,
        latest_period,
        "cash flow from operations - capital expenditure",
        "requires cfo and capex; capex is entered as a positive spend",
    )
    metrics["fcf_conversion_latest"] = _metric(
        _ratio(fcf, latest.get("net_income")),
        "ratio",
        latest_period,
        "free cash flow / net income",
        "requires positive net income and fcf",
    )
    metrics["cfo_to_net_income_latest"] = _metric(
        _ratio(latest.get("cfo"), latest.get("net_income")),
        "ratio",
        latest_period,
        "cash flow from operations / net income",
        "requires positive net income and cfo",
    )
    metrics["adjusted_fcf_latest"] = _metric(
        fcf - latest["sbc"] if fcf is not None and latest.get("sbc") is not None else None,
        currency,
        latest_period,
        "free cash flow - stock-based compensation",
        "requires fcf and sbc; this is one adjusted view, not a reported GAAP figure",
    )
    metrics["sbc_pct_revenue_latest"] = _metric(
        _ratio(latest.get("sbc"), latest.get("revenue")),
        "ratio",
        latest_period,
        "stock-based compensation / revenue",
        "requires revenue > 0 and sbc",
    )
    metrics["sbc_pct_fcf_latest"] = _metric(
        _ratio(latest.get("sbc"), fcf),
        "ratio",
        latest_period,
        "stock-based compensation / free cash flow",
        "requires positive fcf and sbc",
    )

    accrual_ratio = None
    if previous:
        avg_assets = _average(latest.get("total_assets"), previous.get("total_assets"))
        if (
            avg_assets is not None
            and avg_assets > 0
            and latest.get("net_income") is not None
            and latest.get("cfo") is not None
        ):
            accrual_ratio = (latest["net_income"] - latest["cfo"]) / avg_assets
    metrics["accrual_ratio_latest"] = _metric(
        accrual_ratio,
        "ratio",
        latest_period,
        "(net income - cfo) / average total assets",
        "requires two periods, total assets, net income and cfo",
    )

    tax_rate = normalized_tax_rate
    if (
        tax_rate is None
        and latest.get("tax_expense") is not None
        and latest.get("pretax_income") is not None
        and latest["pretax_income"] > 0
    ):
        candidate = latest["tax_expense"] / latest["pretax_income"]
        if 0 <= candidate <= 1:
            tax_rate = candidate
    roic = None
    if (
        latest.get("operating_income") is not None
        and tax_rate is not None
        and latest.get("equity") is not None
        and latest.get("total_debt") is not None
        and latest.get("cash") is not None
    ):
        latest_capital = latest["equity"] + latest["total_debt"] - latest["cash"]
        capital = latest_capital
        if previous and all(
            previous.get(key) is not None for key in ("equity", "total_debt", "cash")
        ):
            previous_capital = (
                previous["equity"] + previous["total_debt"] - previous["cash"]
            )
            capital = (latest_capital + previous_capital) / 2
        if capital > 0:
            nopat = latest["operating_income"] * (1 - tax_rate)
            roic = nopat / capital
    metrics["roic_latest"] = _metric(
        roic,
        "ratio",
        latest_period,
        "operating income * (1 - tax rate) / average invested capital; invested capital = equity + total debt - cash",
        "requires operating_income, usable tax rate, equity, total_debt and cash; use normalized_tax_rate when the effective rate is not representative",
    )

    net_debt = None
    if latest.get("total_debt") is not None and latest.get("cash") is not None:
        net_debt = latest["total_debt"] - latest["cash"]
    metrics["net_debt_latest"] = _metric(
        net_debt,
        currency,
        latest_period,
        "total debt - cash",
        "requires total_debt and cash; negative means net cash",
    )
    ebitda = None
    if latest.get("operating_income") is not None and latest.get("da") is not None:
        ebitda = latest["operating_income"] + latest["da"]
    metrics["net_debt_to_ebitda_latest"] = _metric(
        _ratio(net_debt, ebitda),
        "ratio",
        latest_period,
        "(total debt - cash) / (operating income + depreciation and amortisation)",
        "requires debt, cash and positive EBITDA",
    )
    metrics["interest_coverage_latest"] = _metric(
        _ratio(latest.get("operating_income"), latest.get("interest_expense")),
        "ratio",
        latest_period,
        "operating income / interest expense",
        "requires positive interest expense and operating_income",
    )

    share_cagr = None
    if (
        len(periods) >= 2
        and first.get("diluted_shares", 0) > 0
        and latest.get("diluted_shares", 0) > 0
    ):
        share_cagr = (
            (latest["diluted_shares"] / first["diluted_shares"])
            ** (1 / (len(periods) - 1))
            - 1
        )
    metrics["diluted_share_count_cagr"] = _metric(
        share_cagr,
        "ratio",
        periods_span,
        "(latest diluted shares / earliest diluted shares)^(1/(periods-1)) - 1",
        "requires two periods with positive diluted share counts",
    )

    if market is None:
        warnings.append(
            "No market object supplied; price-based multiples and current enterprise value were not computed."
        )
    else:
        market_cap = market["price"] * market["diluted_shares"]
        enterprise_value = (
            market_cap
            + market["debt"]
            + market["minority_interest"]
            + market["preferred_stock"]
            - market["cash_and_investments"]
        )
        current_net_debt = market["debt"] - market["cash_and_investments"]
        metrics["market_cap"] = _metric(
            market_cap, currency, latest_period, "price * diluted shares"
        )
        metrics["enterprise_value"] = _metric(
            enterprise_value,
            currency,
            latest_period,
            "market cap + debt + minority interest + preferred stock - cash and investments",
        )
        metrics["net_debt_current"] = _metric(
            current_net_debt,
            currency,
            latest_period,
            "debt - cash and investments",
        )
        metrics["pe_latest"] = _metric(
            _ratio(market_cap, latest.get("net_income")),
            "ratio",
            latest_period,
            "market cap / net income",
            "requires positive net income",
        )
        metrics["earnings_yield_latest"] = _metric(
            _ratio(latest.get("net_income"), market_cap),
            "ratio",
            latest_period,
            "net income / market cap",
            "requires market data and net income",
        )
        metrics["ev_revenue_latest"] = _metric(
            _ratio(enterprise_value, latest.get("revenue")),
            "ratio",
            latest_period,
            "enterprise value / revenue",
            "requires revenue > 0",
        )
        metrics["ev_ebitda_latest"] = _metric(
            _ratio(enterprise_value, ebitda),
            "ratio",
            latest_period,
            "enterprise value / (operating income + depreciation and amortisation)",
            "requires positive EBITDA",
        )
        metrics["fcf_yield_latest"] = _metric(
            _ratio(fcf, market_cap),
            "ratio",
            latest_period,
            "free cash flow / market cap",
            "requires market data and fcf",
        )
        metrics["p_fcf_latest"] = _metric(
            _ratio(market_cap, fcf),
            "ratio",
            latest_period,
            "market cap / free cash flow",
            "requires positive fcf",
        )

    if latest.get("net_income") is not None and latest["net_income"] <= 0:
        warnings.append("Latest net income is non-positive; profit-based multiples are not meaningful.")
    if ebitda is not None and ebitda <= 0:
        warnings.append("Latest EBITDA is non-positive; EV/EBITDA is not meaningful.")
    if fcf is not None and fcf <= 0:
        warnings.append("Latest free cash flow is non-positive; FCF multiples are not meaningful.")
    if normalized_tax_rate is None and roic is None and latest.get("operating_income") is not None:
        warnings.append(
            "ROIC is unavailable because a usable tax rate or invested-capital bridge was missing; supply normalized_tax_rate only with a documented assumption."
        )

    output = _metadata({**data, "_command": "metrics"})
    output.update(
        {
            "latest_period": latest_period,
            "periods": [item["period"] for item in periods],
            "metrics": metrics,
            "warnings": warnings,
        }
    )
    return output


def _sensitivity_axis(
    raw: dict[str, Any], key: str, context: str, *, required: bool = False
) -> list[float]:
    if key not in raw or raw[key] is None:
        if required:
            raise InputError(f"{context}.{key} is required")
        return [0.0]
    values = raw[key]
    if not isinstance(values, list) or not values:
        raise InputError(f"{context}.{key} must be a non-empty list of numbers")
    if len(values) > 9:
        raise InputError(f"{context}.{key} is limited to 9 values")
    parsed = []
    for index, value in enumerate(values):
        if not _is_number(value):
            raise InputError(f"{context}.{key}[{index}] must be a finite number")
        parsed.append(float(value))
    if 0.0 not in parsed:
        raise InputError(f"{context}.{key} must include 0 for the base cell")
    return parsed


def _dcf_values(
    forecast: list[float],
    discount_rate: float,
    terminal_growth: float,
    *,
    midyear: bool,
    terminal_method: str,
    exit_multiple: float | None,
    terminal_ebitda: float | None,
) -> dict[str, Any]:
    if discount_rate <= terminal_growth:
        raise InputError("discount_rate must be greater than terminal_growth")
    if terminal_growth <= -1:
        raise InputError("terminal_growth must be greater than -100%")
    if terminal_method == "gordon" and forecast[-1] <= 0:
        raise InputError(
            "the final forecast FCFF must be positive for a Gordon terminal value; use an explicit exit multiple or repair the forecast"
        )
    if terminal_method == "exit_multiple":
        if exit_multiple is None or terminal_ebitda is None:
            raise InputError(
                "terminal_method exit_multiple requires terminal_ebitda and exit_multiple"
            )
        if exit_multiple <= 0 or terminal_ebitda <= 0:
            raise InputError("terminal_ebitda and exit_multiple must be positive")

    n = len(forecast)
    pv_explicit = 0.0
    for year, fcff in enumerate(forecast, start=1):
        exponent = year - 0.5 if midyear else year
        pv_explicit += fcff / (1 + discount_rate) ** exponent

    if terminal_method == "gordon":
        terminal_value = forecast[-1] * (1 + terminal_growth) / (
            discount_rate - terminal_growth
        )
    else:
        terminal_value = terminal_ebitda * exit_multiple
    terminal_exponent = n - 0.5 if midyear else n
    pv_terminal = terminal_value / (1 + discount_rate) ** terminal_exponent
    enterprise_value = pv_explicit + pv_terminal
    return {
        "pv_explicit": pv_explicit,
        "terminal_value": terminal_value,
        "pv_terminal": pv_terminal,
        "enterprise_value": enterprise_value,
        "terminal_value_share": (
            pv_terminal / enterprise_value if enterprise_value != 0 else None
        ),
    }


def compute_dcf(data: dict[str, Any]) -> dict[str, Any]:
    valuation = data.get("valuation")
    if not isinstance(valuation, dict):
        raise InputError("valuation must be an object")
    allowed = {
        "fcff_forecast",
        "discount_rate",
        "terminal_growth",
        "terminal_method",
        "terminal_ebitda",
        "exit_multiple",
        "net_debt",
        "diluted_shares",
        "current_price",
        "midyear",
        "sensitivity",
    }
    unknown = sorted(set(valuation) - allowed)
    if unknown:
        raise InputError(f"valuation has unknown fields: {', '.join(unknown)}")

    raw_forecast = valuation.get("fcff_forecast")
    if not isinstance(raw_forecast, list) or not raw_forecast:
        raise InputError("valuation.fcff_forecast must be a non-empty list")
    if len(raw_forecast) > 30:
        raise InputError("valuation.fcff_forecast is limited to 30 years")
    forecast = []
    for index, value in enumerate(raw_forecast):
        if not _is_number(value):
            raise InputError(f"valuation.fcff_forecast[{index}] must be a finite number")
        forecast.append(float(value))

    discount_rate = _number(
        valuation,
        "discount_rate",
        "valuation",
        minimum=-0.99,
        maximum=2.0,
    )
    terminal_growth = _number(
        valuation,
        "terminal_growth",
        "valuation",
        minimum=-0.99,
        maximum=2.0,
    )
    if discount_rate <= 0:
        raise InputError("valuation.discount_rate must be positive for this model")
    if discount_rate <= terminal_growth:
        raise InputError("valuation.discount_rate must be greater than valuation.terminal_growth")
    terminal_method = valuation.get("terminal_method", "gordon")
    if terminal_method not in {"gordon", "exit_multiple"}:
        raise InputError("valuation.terminal_method must be 'gordon' or 'exit_multiple'")
    exit_multiple = _optional_number(valuation, "exit_multiple", "valuation", minimum=0)
    terminal_ebitda = _optional_number(valuation, "terminal_ebitda", "valuation", minimum=0)
    if terminal_method == "gordon" and (
        exit_multiple is not None or terminal_ebitda is not None
    ):
        if exit_multiple is not None or terminal_ebitda is not None:
            # Allow one to be supplied for a later exit-multiple cross-check only
            # when both are supplied and positive.
            if not (exit_multiple is not None and terminal_ebitda is not None):
                raise InputError(
                    "exit_multiple and terminal_ebitda must be supplied together for an exit-multiple cross-check"
                )
    net_debt = _number(valuation, "net_debt", "valuation")
    diluted_shares = _number(
        valuation, "diluted_shares", "valuation", strictly_positive=True
    )
    current_price = _number(
        valuation, "current_price", "valuation", strictly_positive=True
    )
    midyear = valuation.get("midyear", True)
    if not isinstance(midyear, bool):
        raise InputError("valuation.midyear must be true or false")

    values = _dcf_values(
        forecast,
        discount_rate,
        terminal_growth,
        midyear=midyear,
        terminal_method=terminal_method,
        exit_multiple=exit_multiple,
        terminal_ebitda=terminal_ebitda,
    )
    equity_value = values["enterprise_value"] - net_debt
    value_per_share = equity_value / diluted_shares
    warnings: list[str] = []
    if terminal_method == "gordon" and terminal_growth > 0.05:
        warnings.append(
            "Terminal growth above 5% is unusual; justify it against long-run nominal GDP and industry limits."
        )
    if values["terminal_value_share"] is not None and values["terminal_value_share"] > 0.8:
        warnings.append(
            "More than 80% of enterprise value comes from the terminal value; the result is highly assumption-sensitive."
        )
    if forecast[-1] <= 0:
        warnings.append("Final-year FCFF is non-positive; the valuation is not meaningful.")
    if equity_value <= 0:
        warnings.append("The model implies non-positive equity value.")
    if len(forecast) < 3:
        warnings.append("The explicit forecast is shorter than three years; justify the abrupt fade.")

    result: dict[str, Any] = {
        "discount_rate": discount_rate,
        "terminal_growth": terminal_growth,
        "terminal_method": terminal_method,
        "midyear": midyear,
        "years": len(forecast),
        "fcff_forecast": forecast,
        "pv_explicit": values["pv_explicit"],
        "terminal_value": values["terminal_value"],
        "pv_terminal": values["pv_terminal"],
        "terminal_value_share": values["terminal_value_share"],
        "enterprise_value": values["enterprise_value"],
        "net_debt": net_debt,
        "equity_value": equity_value,
        "diluted_shares": diluted_shares,
        "value_per_share": value_per_share,
        "current_price": current_price,
        "upside_downside": value_per_share / current_price - 1,
    }
    if terminal_method == "gordon" and exit_multiple is not None and terminal_ebitda is not None:
        if exit_multiple > 0 and terminal_ebitda > 0:
            cross = _dcf_values(
                forecast,
                discount_rate,
                terminal_growth,
                midyear=midyear,
                terminal_method="exit_multiple",
                exit_multiple=exit_multiple,
                terminal_ebitda=terminal_ebitda,
            )
            cross_equity = cross["enterprise_value"] - net_debt
            result["exit_multiple_cross_check"] = {
                "terminal_ebitda": terminal_ebitda,
                "exit_multiple": exit_multiple,
                "terminal_value": cross["terminal_value"],
                "pv_terminal": cross["pv_terminal"],
                "enterprise_value": cross["enterprise_value"],
                "equity_value": cross_equity,
                "value_per_share": cross_equity / diluted_shares,
            }

    if "sensitivity" in valuation:
        raw_sensitivity = valuation["sensitivity"]
        if not isinstance(raw_sensitivity, dict):
            raise InputError("valuation.sensitivity must be an object")
        if terminal_method != "gordon":
            raise InputError(
                "valuation.sensitivity is only available for terminal_method 'gordon'"
            )
        rate_deltas = _sensitivity_axis(
            raw_sensitivity,
            "discount_rate_deltas",
            "valuation.sensitivity",
            required=True,
        )
        growth_deltas = _sensitivity_axis(
            raw_sensitivity,
            "terminal_growth_deltas",
            "valuation.sensitivity",
            required=True,
        )
        grid = []
        for rate_delta in rate_deltas:
            for growth_delta in growth_deltas:
                cell_rate = discount_rate + rate_delta
                cell_growth = terminal_growth + growth_delta
                if cell_rate <= cell_growth or cell_rate <= 0 or cell_growth <= -1:
                    grid.append(
                        {
                            "discount_rate": cell_rate,
                            "terminal_growth": cell_growth,
                            "value_per_share": None,
                            "reason": "discount rate must exceed a positive terminal-growth difference",
                        }
                    )
                    continue
                try:
                    cell = _dcf_values(
                        forecast,
                        cell_rate,
                        cell_growth,
                        midyear=midyear,
                        terminal_method="gordon",
                        exit_multiple=None,
                        terminal_ebitda=None,
                    )
                except InputError:
                    grid.append(
                        {
                            "discount_rate": cell_rate,
                            "terminal_growth": cell_growth,
                            "value_per_share": None,
                            "reason": "cell is not a valid DCF",
                        }
                    )
                    continue
                grid.append(
                    {
                        "discount_rate": cell_rate,
                        "terminal_growth": cell_growth,
                        "value_per_share": (cell["enterprise_value"] - net_debt)
                        / diluted_shares,
                    }
                )
        result["sensitivity"] = grid

    output = _metadata({**data, "_command": "dcf"})
    output.update({"result": result, "warnings": warnings})
    return output


def compute_reverse_dcf(data: dict[str, Any]) -> dict[str, Any]:
    valuation = data.get("valuation")
    if not isinstance(valuation, dict):
        raise InputError("valuation must be an object")
    allowed = {
        "base_fcff",
        "years",
        "discount_rate",
        "terminal_growth",
        "net_debt",
        "diluted_shares",
        "current_price",
        "midyear",
        "bounds",
    }
    unknown = sorted(set(valuation) - allowed)
    if unknown:
        raise InputError(f"valuation has unknown fields: {', '.join(unknown)}")
    base_fcff = _number(
        valuation, "base_fcff", "valuation", strictly_positive=True
    )
    years_raw = valuation.get("years")
    if not isinstance(years_raw, int) or isinstance(years_raw, bool):
        raise InputError("valuation.years must be an integer")
    if not 1 <= years_raw <= 30:
        raise InputError("valuation.years must be between 1 and 30")
    years = years_raw
    discount_rate = _number(
        valuation,
        "discount_rate",
        "valuation",
        minimum=-0.99,
        maximum=2.0,
    )
    terminal_growth = _number(
        valuation,
        "terminal_growth",
        "valuation",
        minimum=-0.99,
        maximum=2.0,
    )
    if discount_rate <= 0:
        raise InputError("valuation.discount_rate must be positive for this model")
    if discount_rate <= terminal_growth:
        raise InputError("valuation.discount_rate must be greater than valuation.terminal_growth")
    net_debt = _number(valuation, "net_debt", "valuation")
    diluted_shares = _number(
        valuation, "diluted_shares", "valuation", strictly_positive=True
    )
    current_price = _number(
        valuation, "current_price", "valuation", strictly_positive=True
    )
    midyear = valuation.get("midyear", True)
    if not isinstance(midyear, bool):
        raise InputError("valuation.midyear must be true or false")

    bounds_raw = valuation.get("bounds", {"low": -0.5, "high": 1.0})
    if not isinstance(bounds_raw, dict):
        raise InputError("valuation.bounds must be an object")
    unknown = sorted(set(bounds_raw) - {"low", "high"})
    if unknown:
        raise InputError(f"valuation.bounds has unknown fields: {', '.join(unknown)}")
    low = _number(bounds_raw, "low", "valuation.bounds", minimum=-0.99)
    high = _number(bounds_raw, "high", "valuation.bounds", maximum=10.0)
    if low >= high:
        raise InputError("valuation.bounds.low must be below valuation.bounds.high")
    if high < -0.99:
        raise InputError("valuation.bounds.high must be above -0.99")

    target_ev = current_price * diluted_shares + net_debt
    if target_ev <= 0:
        raise InputError(
            "current-price enterprise value is non-positive; reverse DCF is not meaningful"
        )

    def equity_value_for_growth(growth: float) -> float:
        forecast = [
            base_fcff * (1 + growth) ** year for year in range(1, years + 1)
        ]
        values = _dcf_values(
            forecast,
            discount_rate,
            terminal_growth,
            midyear=midyear,
            terminal_method="gordon",
            exit_multiple=None,
            terminal_ebitda=None,
        )
        return values["enterprise_value"] - target_ev

    low_value = equity_value_for_growth(low)
    high_value = equity_value_for_growth(high)
    warnings: list[str] = []
    status = "solved"
    implied_growth: float | None = None
    if low_value > 0 and high_value > 0:
        status = "below_bounds"
        warnings.append(
            "The current enterprise value implies growth below the search range; widen bounds only with justification."
        )
    elif low_value < 0 and high_value < 0:
        status = "above_bounds"
        warnings.append(
            "The current enterprise value implies growth above the search range; widen bounds only with justification."
        )
    elif low_value == 0:
        implied_growth = low
    elif high_value == 0:
        implied_growth = high
    else:
        lower, upper = low, high
        for _ in range(200):
            midpoint = (lower + upper) / 2
            value = equity_value_for_growth(midpoint)
            if abs(upper - lower) < 1e-12:
                break
            if value < 0:
                lower = midpoint
            else:
                upper = midpoint
        implied_growth = (lower + upper) / 2

    if implied_growth is not None and implied_growth > 0.5:
        warnings.append(
            "The implied growth rate is above 50% per year for the full forecast; verify the inputs and consider whether the model is appropriate."
        )
    result: dict[str, Any] = {
        "base_fcff": base_fcff,
        "years": years,
        "discount_rate": discount_rate,
        "terminal_growth": terminal_growth,
        "midyear": midyear,
        "net_debt": net_debt,
        "diluted_shares": diluted_shares,
        "current_price": current_price,
        "target_enterprise_value": target_ev,
        "search_bounds": {"low": low, "high": high},
        "status": status,
        "implied_fcff_growth": implied_growth,
    }
    output = _metadata({**data, "_command": "reverse-dcf"})
    output.update({"result": result, "warnings": warnings})
    return output


def _load(path: str) -> dict[str, Any]:
    if path == "-":
        text = sys.stdin.read()
    else:
        source = Path(path)
        if not source.is_file():
            raise InputError(f"input file does not exist or is not a regular file: {path}")
        if source.stat().st_size > MAX_INPUT_BYTES:
            raise InputError(
                f"input file exceeds {MAX_INPUT_BYTES} bytes; keep the evidence pack small"
            )
        text = source.read_text(encoding="utf-8")
    try:
        data = json.loads(text)
    except json.JSONDecodeError as exc:
        raise InputError(f"input is not valid JSON: {exc}") from exc
    if not isinstance(data, dict):
        raise InputError("input JSON must be an object")
    return data


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        description="Offline, deterministic calculations for finance-00-workflow."
    )
    sub = parser.add_subparsers(dest="command", required=True)
    for command, help_text in (
        ("metrics", "compute financial-quality and market multiples"),
        ("dcf", "run an FCFF DCF and optional sensitivity grid"),
        ("reverse-dcf", "solve for the uniform FCFF growth implied by the current price"),
    ):
        child = sub.add_parser(command, help=help_text)
        child.add_argument(
            "--input",
            required=True,
            help="path to the JSON input file, or - to read stdin",
        )
    args = parser.parse_args(argv)
    try:
        data = _load(args.input)
        if args.command == "metrics":
            result = compute_metrics(data)
        elif args.command == "dcf":
            result = compute_dcf(data)
        else:
            result = compute_reverse_dcf(data)
    except InputError as exc:
        print(f"finance_calc: {exc}", file=sys.stderr)
        return 2
    json.dump(result, sys.stdout, indent=2, ensure_ascii=False)
    sys.stdout.write("\n")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
