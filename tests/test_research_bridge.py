"""Tests for the Equity Research bridge commands and result persistence."""

from __future__ import annotations

import json
import sys
from types import SimpleNamespace

import pytest

from securityanalysisagents import macos_bridge
from securityanalysisagents.macos_bridge import _latest_research, _research_request


def _result(ticker="TEST"):
    return {
        "schema_version": 1,
        "ticker": ticker,
        "company": "Example Inc.",
        "as_of": "2026-12-30",
        "verdict": "WATCH",
        "report_markdown": "# Example Inc. (TEST) — Equity research\n\n**Research verdict: WATCH**",
        "gates": [],
        "valuation": {},
        "data_gaps": [],
    }


def _events(capsys):
    return [json.loads(line) for line in capsys.readouterr().out.splitlines() if line.strip()]


@pytest.mark.unit
def test_research_request_streams_stages_and_persists_result(tmp_path, monkeypatch, capsys):
    from securityanalysisagents.default_config import DEFAULT_CONFIG

    monkeypatch.setitem(DEFAULT_CONFIG, "results_dir", str(tmp_path / "logs"))
    monkeypatch.setattr(macos_bridge, "_build_research_llm", lambda request: object())
    monkeypatch.setattr(
        "securityanalysisagents.research.run_research",
        lambda ticker, date, horizon, llm, emit=None: (
            emit("metrics", "Running metrics") if emit else None,
            _result(ticker),
        )[1],
    )
    request = {
        "ticker": "TEST",
        "analysis_date": "2026-12-30",
        "horizon_years": 5,
        "llm_provider": "ollama",
        "deep_think_llm": "qwen-test",
    }
    assert _research_request(request) == 0
    events = _events(capsys)
    assert events[0]["type"] == "started"
    assert any(event["type"] == "stage" and event["stage"] == "metrics" for event in events)
    complete = events[-1]
    assert complete["type"] == "complete"
    assert complete["research"]["ticker"] == "TEST"
    saved = tmp_path / "research" / "TEST" / "research_2026-12-30.json"
    assert saved.exists()
    assert json.loads(saved.read_text())["verdict"] == "WATCH"


@pytest.mark.unit
def test_research_request_requires_ticker_date_and_horizon(monkeypatch):
    with pytest.raises(ValueError, match="ticker is required"):
        _research_request({"analysis_date": "2026-12-30"})
    with pytest.raises(ValueError, match="analysis_date is required"):
        _research_request({"ticker": "TEST"})
    with pytest.raises(ValueError, match="horizon_years"):
        _research_request({"ticker": "TEST", "analysis_date": "2026-12-30", "horizon_years": 50})


@pytest.mark.unit
def test_latest_research_returns_most_recent_file(tmp_path, monkeypatch, capsys):
    from securityanalysisagents.default_config import DEFAULT_CONFIG

    monkeypatch.setitem(DEFAULT_CONFIG, "results_dir", str(tmp_path / "logs"))
    root = tmp_path / "research"
    for ticker in ("OLD", "NEW"):
        directory = root / ticker
        directory.mkdir(parents=True)
        (directory / "research_2026-12-30.json").write_text(json.dumps(_result(ticker)))
    # Make NEW newer by mtime order (mkdir/write order is not reliable on all FS).
    import os
    import time

    time.sleep(0.01)
    os.utime(root / "NEW" / "research_2026-12-30.json", None)

    assert _latest_research() == 0
    event = _events(capsys)[0]
    assert event["ok"] is True
    assert event["research"]["ticker"] == "NEW"
    assert str(root / "NEW") in event["path"]


@pytest.mark.unit
def test_latest_research_without_results_says_so(tmp_path, monkeypatch, capsys):
    from securityanalysisagents.default_config import DEFAULT_CONFIG

    monkeypatch.setitem(DEFAULT_CONFIG, "results_dir", str(tmp_path / "logs"))
    assert _latest_research() == 0
    event = _events(capsys)[0]
    assert event["ok"] is False
    assert "No saved equity research" in event["message"]


@pytest.mark.unit
def test_research_main_rejects_bad_request_as_error_event(monkeypatch, capsys):
    monkeypatch.setattr(sys, "stdin", SimpleNamespace(read=lambda: "{not json"))
    # json.load(sys.stdin) expects a file-like read method; this request fails in main.
    assert macos_bridge.main(["research-run"]) == 1
    event = _events(capsys)[-1]
    assert event["type"] == "error"
