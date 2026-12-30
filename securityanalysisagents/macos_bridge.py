"""Headless JSON bridge for the native macOS app.

Commands
--------
``providers``
    Print the provider catalog as one JSON object.
``run``
    Read a JSON request from stdin and stream NDJSON events to stdout.
``save-report``
    Read a JSON state from stdin and write the same report tree as the CLI.
``clear-checkpoints``
    Delete saved checkpoints and print the number removed.
``local-models`` / ``ollama-cloud-models`` / ``start-ollama`` / ``pull-model``
    Small Ollama helpers used by the native provider settings.
``openrouter-models``
    Fetch the live OpenRouter model shortlist.

The bridge never accepts API keys in request JSON: the app passes them through
the child process environment, and this module never prints secret values.
"""

from __future__ import annotations

import argparse
import contextlib
import io
import json
import os
import shutil
import signal
import subprocess
import sys
import time
import traceback
from pathlib import Path
from typing import Any

from securityanalysisagents.dataflows.utils import safe_ticker_component
from securityanalysisagents.provider_catalog import (
    ollama_cloud_models_from_tags,
    ollama_local_models_from_tags,
    provider_catalog,
)

SCHEMA_VERSION = 1
REPORT_FIELDS = (
    "final_report",
    "market_report",
    "sentiment_report",
    "news_report",
    "fundamentals_report",
    "investment_plan",
    "trader_investment_plan",
    "final_trade_decision",
)
STATE_FIELDS = REPORT_FIELDS + (
    "investment_debate_state",
    "risk_debate_state",
    "company_of_interest",
    "trade_date",
    "asset_type",
    "instrument_context",
)
DEBATE_REPORT_FIELDS = (
    ("investment_debate_state", ("bull_history", "bear_history")),
    (
        "risk_debate_state",
        (
            "aggressive_history",
            "conservative_history",
            "neutral_history",
        ),
    ),
)
ANALYST_IDS = {"market", "social", "news", "fundamentals"}
OPENROUTER_MAINSTREAM = {
    "openai", "anthropic", "google", "deepseek", "qwen", "mistralai",
    "meta-llama", "x-ai", "z-ai", "minimax", "moonshotai",
}


def _emit(event: dict[str, Any]) -> None:
    print(json.dumps(event, ensure_ascii=False, default=str), flush=True)


def _redact(text: str) -> str:
    for name, value in os.environ.items():
        if len(value) < 8:
            continue
        upper = name.upper()
        if any(marker in upper for marker in ("KEY", "TOKEN", "SECRET", "PASSWORD")):
            text = text.replace(value, "[REDACTED]")
    return text


def _run_error_message(exc: BaseException, provider: str) -> str:
    """Return a redacted, actionable error for a failed analysis request.

    Provider SDKs usually surface authentication failures as a raw
    ``Error code: 401 - ...`` string.  In the app that reads like an engine
    bug even though the fix is to replace the saved key.  Keep the original
    provider detail but lead with what the user can do about it.
    """
    detail = _redact(str(exc)) or exc.__class__.__name__
    lowered = detail.lower()
    auth_failure = any(
        marker in lowered
        for marker in ("401", "unauthorized", "invalid api key", "invalid_api_key", "authentication")
    )
    if not auth_failure:
        return detail

    info = next((p for p in provider_catalog()["providers"] if p["id"] == provider), None)
    if info is None:
        return detail

    lines = [f"{info.get('name') or provider} rejected the saved API key."]
    if info.get("keyEnv"):
        lines.append(
            f"Open Providers, replace {info['keyEnv']} with a valid key, then run again."
        )
    if info.get("keyURL"):
        lines.append(f"Create a new key at {info['keyURL']}.")
    lines.append(f"Provider error: {detail}")
    return "\n".join(lines)


def _json_safe(value: Any) -> Any:
    if value is None or isinstance(value, (str, int, float, bool)):
        return value
    if isinstance(value, dict):
        return {str(k): _json_safe(v) for k, v in value.items()}
    if isinstance(value, (list, tuple)):
        return [_json_safe(v) for v in value]
    return str(value)


def _state_subset(state: dict[str, Any]) -> dict[str, Any]:
    return {key: _json_safe(state[key]) for key in STATE_FIELDS if key in state}


def _report_sections(state: dict[str, Any]) -> dict[str, str]:
    """Return every agent-authored report, including the debate transcripts.

    The original graph keeps the Bull/Bear researchers and the three risk
    analysts inside nested debate-state dictionaries.  The Run screen displays
    one paper per agent, so expose those nested reports as first-class section
    values instead of dropping them from live events.
    """
    reports: dict[str, str] = {}
    for field in REPORT_FIELDS:
        value = state.get(field)
        if isinstance(value, str) and value.strip():
            reports[field] = value
    for container, fields in DEBATE_REPORT_FIELDS:
        debate = state.get(container)
        if not isinstance(debate, dict):
            continue
        for field in fields:
            value = debate.get(field)
            if isinstance(value, str) and value.strip():
                reports[field] = value
    return reports


def _python_version_ok() -> tuple[int, int]:
    return sys.version_info.major, sys.version_info.minor


def _message_text(content: Any) -> str:
    if isinstance(content, str):
        return content
    if isinstance(content, list):
        parts: list[str] = []
        for item in content:
            if isinstance(item, str):
                parts.append(item)
            elif isinstance(item, dict):
                text = item.get("text")
                if isinstance(text, str):
                    parts.append(text)
        return "\n".join(parts)
    return ""


def _ollama_http_root(base_url: str) -> str:
    root = base_url.rstrip("/")
    return root[:-3] if root.endswith("/v1") else root


def _ollama_local_models(base_url: str, timeout: float = 5.0) -> list[str]:
    """Return installed, non-cloud, tool-capable chat models."""
    import requests

    response = requests.get(f"{_ollama_http_root(base_url)}/api/tags", timeout=timeout)
    response.raise_for_status()
    return ollama_local_models_from_tags(response.json())


def _ollama_cloud_models(timeout: float = 10.0) -> list[dict[str, str]]:
    """Return tools/completion-capable models from the public Ollama Cloud catalog."""
    import requests

    response = requests.get("https://ollama.com/api/tags", timeout=timeout)
    response.raise_for_status()
    return [
        {"label": label, "value": value}
        for label, value in ollama_cloud_models_from_tags(response.json())
    ]


def _openrouter_models() -> list[dict[str, str]]:
    import requests

    response = requests.get("https://openrouter.ai/api/v1/models", timeout=10)
    response.raise_for_status()
    models = response.json().get("data", [])
    models.sort(key=lambda item: item.get("created") or 0, reverse=True)
    mainstream = [
        (item.get("name") or item["id"], item["id"])
        for item in models
        if isinstance(item, dict)
        and item.get("id")
        and not str(item["id"]).startswith("~")
        and str(item["id"]).split("/", 1)[0] in OPENROUTER_MAINSTREAM
    ]
    return [
        {"label": name, "value": model_id}
        for name, model_id in (mainstream or [
            (item.get("name") or item["id"], item["id"])
            for item in models
            if isinstance(item, dict) and item.get("id")
        ])[:10]
    ]


def _run_request(request: dict[str, Any]) -> int:
    from cli.stats_handler import StatsCallbackHandler
    from securityanalysisagents.default_config import DEFAULT_CONFIG
    from securityanalysisagents.graph.checkpointer import (
        checkpoint_step,
        clear_checkpoint,
        get_checkpointer,
        thread_id,
    )
    from securityanalysisagents.graph.trading_graph import SecurityAnalysisAgentsGraph

    ticker = str(request.get("ticker") or "").strip().upper() or "SPY"
    analysis_date = str(request.get("analysis_date") or "").strip()
    provider = str(request.get("llm_provider") or "ollama").strip().lower()
    quick_model = str(request.get("quick_think_llm") or "").strip()
    deep_model = str(request.get("deep_think_llm") or "").strip()
    output_language = str(request.get("output_language") or "English").strip() or "English"
    analysts = [str(item) for item in (request.get("analysts") or [])]
    research_depth = int(request.get("research_depth") or 1)
    backend_url = request.get("backend_url") or None
    if isinstance(backend_url, str):
        backend_url = backend_url.strip() or None

    if not analysis_date:
        raise ValueError("analysis_date is required (YYYY-MM-DD).")
    if not (providers := {p["id"] for p in provider_catalog()["providers"]}):
        raise ValueError("Provider catalog is empty.")
    if provider not in providers:
        raise ValueError(f"Unsupported LLM provider: {provider}")
    if not analysts or any(a not in ANALYST_IDS for a in analysts):
        raise ValueError("analysts must be a non-empty subset of market/social/news/fundamentals.")
    if not quick_model or not deep_model:
        raise ValueError("Both quick_think_llm and deep_think_llm are required.")

    asset_type = "crypto" if ticker.endswith(("-USD", "-USDT", "-USDC", "-BTC", "-ETH")) else "stock"
    if asset_type == "crypto":
        analysts = [a for a in analysts if a != "fundamentals"]
        if not analysts:
            raise ValueError("Crypto analysis requires at least one of market/social/news.")

    config = DEFAULT_CONFIG.copy()
    config.update(
        {
            "llm_provider": provider,
            "quick_think_llm": quick_model,
            "deep_think_llm": deep_model,
            "backend_url": backend_url,
            "output_language": output_language,
            "max_debate_rounds": research_depth,
            "max_risk_discuss_rounds": research_depth,
            "google_thinking_level": request.get("google_thinking_level"),
            "openai_reasoning_effort": request.get("openai_reasoning_effort"),
            "anthropic_effort": request.get("anthropic_effort"),
        }
    )
    if request.get("checkpoint") is not None:
        config["checkpoint_enabled"] = bool(request["checkpoint"])

    stats_handler = StatsCallbackHandler()
    started = time.monotonic()
    graph = None
    checkpointer_ctx = None
    final_state: dict[str, Any] = {}
    last_sections: dict[str, str] = {}
    seen_message_ids: set[str] = set()

    _emit(
        {
            "type": "started",
            "schemaVersion": SCHEMA_VERSION,
            "ticker": ticker,
            "analysisDate": analysis_date,
            "provider": provider,
            "quickModel": quick_model,
            "deepModel": deep_model,
            "analysts": analysts,
            "researchDepth": research_depth,
            "checkpoint": bool(config.get("checkpoint_enabled")),
            "outputLanguage": output_language,
        }
    )

    try:
        graph = SecurityAnalysisAgentsGraph(
            analysts,
            debug=False,
            config=config,
            callbacks=[stats_handler],
        )
        graph.ticker = ticker
        graph._resolve_pending_entries(ticker)
        past_context = graph.memory_log.get_past_context(ticker)
        instrument_context = graph.resolve_instrument_context(ticker, asset_type)

        if config.get("checkpoint_enabled"):
            checkpointer_ctx = get_checkpointer(config["data_cache_dir"], ticker)
            saver = checkpointer_ctx.__enter__()
            graph.graph = graph.workflow.compile(checkpointer=saver)
            step = checkpoint_step(
                config["data_cache_dir"],
                ticker,
                analysis_date,
                graph._run_signature(asset_type),
            )
            _emit(
                {
                    "type": "checkpoint",
                    "resuming": step is not None,
                    "step": step,
                }
            )

        initial_state = graph.propagator.create_initial_state(
            ticker,
            analysis_date,
            asset_type=asset_type,
            past_context=past_context,
            instrument_context=instrument_context,
        )
        args = graph.propagator.get_graph_args(callbacks=[stats_handler])
        if config.get("checkpoint_enabled"):
            args.setdefault("config", {}).setdefault("configurable", {})["thread_id"] = thread_id(
                ticker,
                analysis_date,
                graph._run_signature(asset_type),
            )

        for chunk in graph.graph.stream(initial_state, **args):
            for key in ("messages",):
                for message in chunk.get(key, []) or []:
                    message_id = getattr(message, "id", None)
                    if message_id is not None:
                        if message_id in seen_message_ids:
                            continue
                        seen_message_ids.add(message_id)
                    content = _message_text(getattr(message, "content", ""))
                    if content.strip():
                        _emit(
                            {
                                "type": "message",
                                "role": getattr(message, "type", "message"),
                                "content": _redact(content),
                            }
                        )
                    for tool_call in getattr(message, "tool_calls", None) or []:
                        if isinstance(tool_call, dict):
                            name = tool_call.get("name") or tool_call.get("tool")
                            args_value = tool_call.get("args")
                        else:
                            name = getattr(tool_call, "name", None)
                            args_value = getattr(tool_call, "args", None)
                        if name:
                            _emit(
                                {
                                    "type": "tool_call",
                                    "name": str(name),
                                    "args": _json_safe(args_value),
                                }
                            )

            for section, text in _report_sections(chunk).items():
                if last_sections.get(section) == text:
                    continue
                last_sections[section] = text
                _emit({"type": "report", "section": section, "content": _redact(text)})

            final_state.update(chunk)
            _emit(
                {
                    "type": "progress",
                    "elapsed": round(time.monotonic() - started, 2),
                    "stats": stats_handler.get_stats(),
                    "sections": list(last_sections),
                }
            )

        final_state = _state_subset(final_state)
        graph.curr_state = final_state
        graph._log_state(analysis_date, final_state)
        graph.memory_log.store_decision(
            ticker=ticker,
            trade_date=analysis_date,
            final_trade_decision=final_state["final_trade_decision"],
        )
        if config.get("checkpoint_enabled"):
            clear_checkpoint(
                config["data_cache_dir"],
                ticker,
                analysis_date,
                graph._run_signature(asset_type),
            )
        decision = graph.process_signal(final_state["final_trade_decision"])
        _emit(
            {
                "type": "complete",
                "finalState": final_state,
                "decision": _redact(str(decision)),
                "stats": stats_handler.get_stats(),
                "elapsed": round(time.monotonic() - started, 2),
                "runDirectory": str(
                    Path(config["results_dir"])
                    / safe_ticker_component(ticker)
                    / "SecurityAnalysisAgentsStrategy_logs"
                ),
            }
        )
        return 0
    except KeyboardInterrupt:
        _emit({"type": "cancelled", "message": "Analysis cancelled."})
        return 130
    except BaseException as exc:
        detail = _redact(traceback.format_exc())
        print(detail, file=sys.stderr, flush=True)
        _emit({"type": "error", "message": _run_error_message(exc, provider)})
        return 1
    finally:
        if checkpointer_ctx is not None:
            checkpointer_ctx.__exit__(None, None, None)
        if graph is not None:
            graph.graph = graph.workflow.compile()


def _providers() -> int:
    _emit(provider_catalog())
    return 0


def _clear_checkpoints() -> int:
    from securityanalysisagents.default_config import DEFAULT_CONFIG
    from securityanalysisagents.graph.checkpointer import clear_all_checkpoints

    count = clear_all_checkpoints(DEFAULT_CONFIG["data_cache_dir"])
    _emit({"schemaVersion": SCHEMA_VERSION, "cleared": count})
    return 0


def _local_models(base_url: str) -> int:
    url = base_url or os.environ.get("OLLAMA_BASE_URL") or "http://localhost:11434/v1"
    try:
        models = _ollama_local_models(url)
        _emit(
            {
                "schemaVersion": SCHEMA_VERSION,
                "online": True,
                "baseURL": url,
                "models": models,
            }
        )
        return 0
    except Exception as exc:
        _emit(
            {
                "schemaVersion": SCHEMA_VERSION,
                "online": False,
                "baseURL": url,
                "models": [],
                "message": _redact(str(exc)),
            }
        )
        return 0


def _start_ollama(base_url: str) -> int:
    url = base_url or os.environ.get("OLLAMA_BASE_URL") or "http://localhost:11434/v1"
    captured = io.StringIO()
    try:
        from cli.utils import ensure_ollama_running

        with contextlib.redirect_stdout(captured):
            ensure_ollama_running(url)
    except Exception as exc:
        _emit({"schemaVersion": SCHEMA_VERSION, "online": False, "message": _redact(str(exc))})
        return 0
    message = _redact(captured.getvalue().strip())
    try:
        models = _ollama_local_models(url, timeout=2.0)
        online = True
    except Exception:
        models = []
        online = False
    _emit(
        {
            "schemaVersion": SCHEMA_VERSION,
            "online": online,
            "baseURL": url,
            "models": models,
            "message": message,
        }
    )
    return 0


def _pull_model(model: str, base_url: str) -> int:
    url = base_url or os.environ.get("OLLAMA_BASE_URL") or "http://localhost:11434/v1"
    if "cloud" in model.lower():
        _emit({"schemaVersion": SCHEMA_VERSION, "ok": True, "skipped": True, "message": "Cloud models belong to the Ollama Cloud provider."})
        return 0
    try:
        if model in _ollama_local_models(url):
            _emit({"schemaVersion": SCHEMA_VERSION, "ok": True, "alreadyPresent": True})
            return 0
    except Exception:
        pass
    ollama_bin = shutil.which("ollama")
    if ollama_bin is None:
        _emit(
            {
                "schemaVersion": SCHEMA_VERSION,
                "ok": False,
                "message": "The 'ollama' command was not found on PATH.",
            }
        )
        return 0
    result = subprocess.run(
        [ollama_bin, "pull", model],
        capture_output=True,
        text=True,
    )
    output = _redact((result.stdout or "") + (result.stderr or ""))
    _emit(
        {
            "schemaVersion": SCHEMA_VERSION,
            "ok": result.returncode == 0,
            "message": output[-4000:],
        }
    )
    return 0


def _openrouter_models_command() -> int:
    try:
        models = _openrouter_models()
        _emit({"schemaVersion": SCHEMA_VERSION, "available": True, "models": models})
    except Exception as exc:
        _emit(
            {
                "schemaVersion": SCHEMA_VERSION,
                "available": False,
                "models": [],
                "message": _redact(str(exc)),
            }
        )
    return 0


def _ollama_cloud_models_command() -> int:
    try:
        models = _ollama_cloud_models()
        _emit({"schemaVersion": SCHEMA_VERSION, "available": True, "models": models})
    except Exception as exc:
        _emit(
            {
                "schemaVersion": SCHEMA_VERSION,
                "available": False,
                "models": [],
                "message": _redact(str(exc)),
            }
        )
    return 0


def _save_report(request: dict[str, Any]) -> int:
    from securityanalysisagents.reporting import write_report_tree

    try:
        final_state = request.get("final_state")
        ticker = str(request.get("ticker") or "").strip()
        save_path = request.get("save_path")
        if not isinstance(final_state, dict) or not ticker or not save_path:
            raise ValueError("final_state, ticker, and save_path are required.")
        path = write_report_tree(final_state, ticker, save_path)
        _emit({"schemaVersion": SCHEMA_VERSION, "ok": True, "path": str(path)})
        return 0
    except Exception as exc:
        _emit({"schemaVersion": SCHEMA_VERSION, "ok": False, "message": _redact(str(exc))})
        return 1


def _latest_report() -> int:
    """Return the most recently written completed state log for the Run screen.

    The macOS app keeps the live run in memory.  Without this command a
    relaunch shows an empty Run screen even though the engine wrote a complete
    report to disk.  The payload mirrors the ``complete`` event's
    ``finalState`` so the same report renderer and export actions can read it.
    """
    from securityanalysisagents.agents.utils.rating import parse_rating
    from securityanalysisagents.default_config import DEFAULT_CONFIG

    results_dir = Path(DEFAULT_CONFIG["results_dir"])
    try:
        candidates = list(results_dir.glob("*/*/full_states_log_*.json"))
    except OSError as exc:
        _emit({"schemaVersion": SCHEMA_VERSION, "ok": False, "message": _redact(str(exc))})
        return 0
    if not candidates:
        _emit({
            "schemaVersion": SCHEMA_VERSION,
            "ok": False,
            "message": "No saved report was found yet. Run an analysis first.",
        })
        return 0

    try:
        path = max(candidates, key=lambda candidate: candidate.stat().st_mtime)
        raw = json.loads(path.read_text(encoding="utf-8"))
        if not isinstance(raw, dict):
            raise ValueError("The saved report is not a JSON object.")
    except Exception as exc:
        _emit({"schemaVersion": SCHEMA_VERSION, "ok": False, "message": _redact(str(exc))})
        return 0

    final_state: dict[str, Any] = {
        key: raw[key]
        for key in REPORT_FIELDS
        if isinstance(raw.get(key), str) and raw[key].strip()
    }
    trader = raw.get("trader_investment_plan") or raw.get("trader_investment_decision")
    if isinstance(trader, str) and trader.strip():
        final_state["trader_investment_plan"] = trader
    for key in ("investment_debate_state", "risk_debate_state"):
        if isinstance(raw.get(key), dict):
            final_state[key] = raw[key]
    for key in ("company_of_interest", "trade_date", "asset_type", "instrument_context"):
        if isinstance(raw.get(key), str):
            final_state[key] = raw[key]

    if not _report_sections(final_state):
        _emit({
            "schemaVersion": SCHEMA_VERSION,
            "ok": False,
            "message": "The saved run has no report sections.",
        })
        return 0

    ticker = str(raw.get("company_of_interest") or path.parent.parent.name)
    analysis_date = str(raw.get("trade_date") or "")
    decision = parse_rating(str(final_state.get("final_trade_decision") or ""))
    _emit({
        "schemaVersion": SCHEMA_VERSION,
        "ok": True,
        "ticker": ticker,
        "analysisDate": analysis_date,
        "finalState": _json_safe(final_state),
        "decision": _redact(str(decision)) if decision else None,
        "runDirectory": str(path.parent),
        "modifiedAt": time.strftime(
            "%Y-%m-%dT%H:%M:%S", time.localtime(path.stat().st_mtime)
        ),
    })
    return 0


def _research_root() -> Path:
    """Return the sibling research directory of the configured results dir."""
    from securityanalysisagents.default_config import DEFAULT_CONFIG

    results = Path(DEFAULT_CONFIG["results_dir"]).expanduser()
    return results.parent / "research"


def _save_research_result(result: dict[str, Any]) -> Path:
    directory = _research_root() / safe_ticker_component(str(result["ticker"]))
    directory.mkdir(parents=True, exist_ok=True)
    path = directory / f"research_{result['as_of']}.json"
    path.write_text(json.dumps(result, ensure_ascii=False, indent=2), encoding="utf-8")
    return path


def _build_research_llm(request: dict[str, Any]):
    """Build one deep-think LLM for the structured research assessment call."""
    from securityanalysisagents.llm_clients import create_llm_client

    provider = str(request.get("llm_provider") or "ollama").strip().lower()
    model = str(request.get("deep_think_llm") or request.get("model") or "").strip()
    backend_url = request.get("backend_url") or None
    if isinstance(backend_url, str):
        backend_url = backend_url.strip() or None
    if not model:
        raise ValueError("deep_think_llm is required for Equity Research.")
    providers = {item["id"] for item in provider_catalog()["providers"]}
    if provider not in providers:
        raise ValueError(f"Unsupported LLM provider: {provider}")

    kwargs: dict[str, Any] = {}
    if provider == "google" and request.get("google_thinking_level"):
        kwargs["thinking_level"] = request["google_thinking_level"]
    if provider == "openai" and request.get("openai_reasoning_effort"):
        kwargs["reasoning_effort"] = request["openai_reasoning_effort"]
    if provider == "anthropic" and request.get("anthropic_effort"):
        kwargs["effort"] = request["anthropic_effort"]

    client = create_llm_client(
        provider=provider,
        model=model,
        base_url=backend_url,
        **kwargs,
    )
    return client.get_llm()


def _research_request(request: dict[str, Any]) -> int:
    """Stream one finance-00-workflow single-company research run as NDJSON."""
    from securityanalysisagents.research import run_research

    ticker = str(request.get("ticker") or "").strip().upper()
    analysis_date = str(request.get("analysis_date") or "").strip()
    try:
        horizon_years = int(request.get("horizon_years") or 5)
    except (TypeError, ValueError) as exc:
        raise ValueError("horizon_years must be an integer.") from exc
    if not ticker:
        raise ValueError("ticker is required for Equity Research.")
    if not analysis_date:
        raise ValueError("analysis_date is required (YYYY-MM-DD).")
    if not 3 <= horizon_years <= 10:
        raise ValueError("horizon_years must be between 3 and 10.")

    provider = str(request.get("llm_provider") or "ollama").strip().lower()
    _emit(
        {
            "type": "started",
            "schemaVersion": SCHEMA_VERSION,
            "ticker": ticker,
            "analysisDate": analysis_date,
            "horizonYears": horizon_years,
            "provider": provider,
            "deepModel": str(request.get("deep_think_llm") or request.get("model") or ""),
        }
    )
    started = time.monotonic()
    try:
        llm = _build_research_llm(request)

        def stage(name: str, detail: str = "") -> None:
            _emit(
                {
                    "type": "stage",
                    "stage": name,
                    "detail": detail,
                    "elapsed": round(time.monotonic() - started, 2),
                }
            )

        result = run_research(
            ticker,
            analysis_date,
            horizon_years,
            llm,
            emit=stage,
        )
        result["elapsed"] = round(time.monotonic() - started, 2)
        result["generated_at"] = time.strftime("%Y-%m-%dT%H:%M:%S")
        path = _save_research_result(result)
        _emit(
            {
                "type": "complete",
                "research": _json_safe(result),
                "path": str(path),
            }
        )
        return 0
    except BaseException as exc:
        print(_redact(traceback.format_exc()), file=sys.stderr, flush=True)
        _emit({"type": "error", "message": _redact(str(exc)) or exc.__class__.__name__})
        return 1


def _latest_research() -> int:
    root = _research_root()
    try:
        candidates = list(root.glob("*/research_*.json"))
    except OSError as exc:
        _emit({"schemaVersion": SCHEMA_VERSION, "ok": False, "message": _redact(str(exc))})
        return 0
    if not candidates:
        _emit(
            {
                "schemaVersion": SCHEMA_VERSION,
                "ok": False,
                "message": "No saved equity research was found yet. Run an Equity Research review first.",
            }
        )
        return 0
    try:
        path = max(candidates, key=lambda candidate: candidate.stat().st_mtime)
        result = json.loads(path.read_text(encoding="utf-8"))
        if not isinstance(result, dict):
            raise ValueError("The saved research is not a JSON object.")
    except Exception as exc:  # noqa: BLE001
        _emit({"schemaVersion": SCHEMA_VERSION, "ok": False, "message": _redact(str(exc))})
        return 0
    _emit(
        {
            "schemaVersion": SCHEMA_VERSION,
            "ok": True,
            "research": _json_safe(result),
            "path": str(path),
        }
    )
    return 0


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("command", choices=[
        "providers",
        "run",
        "save-report",
        "clear-checkpoints",
        "local-models",
        "start-ollama",
        "pull-model",
        "openrouter-models",
        "ollama-cloud-models",
        "latest-report",
        "research-run",
        "latest-research",
    ])
    parser.add_argument("--base-url", default="")
    parser.add_argument("--model", default="")
    args = parser.parse_args(argv)

    if args.command == "providers":
        return _providers()
    if args.command == "run":
        try:
            request = json.load(sys.stdin)
            if not isinstance(request, dict):
                raise ValueError("Request JSON must be an object.")
            return _run_request(request)
        except BaseException as exc:
            print(_redact(traceback.format_exc()), file=sys.stderr, flush=True)
            _emit({"type": "error", "message": _redact(str(exc)) or exc.__class__.__name__})
            return 1
    if args.command == "save-report":
        try:
            request = json.load(sys.stdin)
            if not isinstance(request, dict):
                raise ValueError("Request JSON must be an object.")
            return _save_report(request)
        except BaseException as exc:
            _emit({"schemaVersion": SCHEMA_VERSION, "ok": False, "message": _redact(str(exc))})
            return 1
    if args.command == "clear-checkpoints":
        return _clear_checkpoints()
    if args.command == "local-models":
        return _local_models(args.base_url)
    if args.command == "start-ollama":
        return _start_ollama(args.base_url)
    if args.command == "pull-model":
        return _pull_model(args.model, args.base_url)
    if args.command == "openrouter-models":
        return _openrouter_models_command()
    if args.command == "ollama-cloud-models":
        return _ollama_cloud_models_command()
    if args.command == "latest-report":
        return _latest_report()
    if args.command == "research-run":
        try:
            request = json.load(sys.stdin)
            if not isinstance(request, dict):
                raise ValueError("Request JSON must be an object.")
            return _research_request(request)
        except BaseException as exc:
            print(_redact(traceback.format_exc()), file=sys.stderr, flush=True)
            _emit({"type": "error", "message": _redact(str(exc)) or exc.__class__.__name__})
            return 1
    if args.command == "latest-research":
        return _latest_research()
    return 2


if __name__ == "__main__":
    # SIGTERM from a parent cancellation behaves like Ctrl-C so the app gets a
    # clean cancelled event instead of a bare traceback.
    signal.signal(signal.SIGTERM, signal.default_int_handler)
    sys.exit(main())
