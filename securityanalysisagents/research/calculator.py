"""Deterministic wrapper around the vendored finance-00-workflow calculator.

The LLM never performs the arithmetic: this module passes its only JSON inputs
to ``finance_calc.py`` and raises on a correctable input error. ``None``/missing
values stay missing in the calculator output; they are never silently zero.
"""

from __future__ import annotations

import copy
from typing import Any

from . import finance_calc


class FinanceCalculationError(ValueError):
    """The calculator rejected the supplied input (correctable by the caller)."""


def _clean(value: Any) -> Any:
    """Drop NaN/None values from optional period fields before the calculator.

    Pydantic's JSON encoder emits ``null`` for None; the calculator then
    reports the derived metric as ``null`` with a reason. NaN is not valid JSON
    and is turned into None so a missing vendor value never becomes a numeric
    zero.
    """
    if isinstance(value, float) and value != value:
        return None
    if isinstance(value, dict):
        return {key: _clean(item) for key, item in value.items()}
    if isinstance(value, list):
        return [_clean(item) for item in value]
    return value


def _run(command: str, payload: dict[str, Any]) -> dict[str, Any]:
    data = copy.deepcopy(_clean(payload))
    try:
        if command == "metrics":
            return finance_calc.compute_metrics(data)
        if command == "dcf":
            return finance_calc.compute_dcf(data)
        if command == "reverse-dcf":
            return finance_calc.compute_reverse_dcf(data)
    except finance_calc.InputError as exc:
        raise FinanceCalculationError(str(exc)) from exc
    raise ValueError(f"Unknown calculator command: {command}")


def run_metrics(payload: dict[str, Any]) -> dict[str, Any]:
    return _run("metrics", payload)


def run_dcf(payload: dict[str, Any]) -> dict[str, Any]:
    return _run("dcf", payload)


def run_reverse_dcf(payload: dict[str, Any]) -> dict[str, Any]:
    return _run("reverse-dcf", payload)
