"""Tests for the provider catalog, direct Ollama Cloud, and macOS bridge helpers."""

from __future__ import annotations

import io
import json
import sys
from types import SimpleNamespace

import pytest

from securityanalysisagents.llm_clients.factory import create_llm_client
from securityanalysisagents.macos_bridge import (
    _latest_report,
    _redact,
    _report_sections,
    _run_error_message,
    _run_request,
    _save_report,
    _state_subset,
    main,
)
from securityanalysisagents.provider_catalog import (
    cli_provider_entries,
    ollama_cloud_models_from_tags,
    ollama_local_models_from_tags,
    provider_catalog,
)


@pytest.mark.unit
def test_provider_catalog_has_local_and_cloud_ollama_and_gemini():
    catalog = provider_catalog()
    by_id = {provider["id"]: provider for provider in catalog["providers"]}
    assert by_id["ollama"]["name"] == "Ollama · Local"
    assert by_id["ollama"]["keyEnv"] is None
    assert by_id["ollama_cloud"]["name"] == "Ollama · Cloud"
    assert by_id["ollama_cloud"]["keyEnv"] == "OLLAMA_API_KEY"
    assert by_id["ollama_cloud"]["keyURL"] == "https://ollama.com/settings/keys"
    assert by_id["ollama_cloud"]["defaultBaseURL"] == "https://ollama.com/v1"
    assert by_id["google"]["name"] == "Google Gemini"
    assert by_id["google"]["keyURL"] == "https://aistudio.google.com/app/apikey"
    assert by_id["google"]["models"]["quick"]
    assert by_id["google"]["defaultQuickModel"] == "gemini-3.5-flash"


@pytest.mark.unit
def test_catalog_carries_advanced_provider_fields():
    catalog = provider_catalog()
    by_id = {provider["id"]: provider for provider in catalog["providers"]}
    azure_envs = {field["env"] for field in by_id["azure"]["fields"]}
    assert {"AZURE_OPENAI_ENDPOINT", "AZURE_OPENAI_DEPLOYMENT_NAME", "OPENAI_API_VERSION"} <= azure_envs
    bedrock_envs = {field["env"] for field in by_id["bedrock"]["fields"]}
    assert {"AWS_DEFAULT_REGION", "AWS_PROFILE"} <= bedrock_envs
    base_field = next(field for field in by_id["openai_compatible"]["fields"] if field["id"] == "base_url")
    assert base_field["required"] is True
    assert base_field["target"] == "request"


@pytest.mark.unit
def test_local_ollama_catalog_excludes_cloud_and_embedding_models():
    payload = {
        "models": [
            {"name": "local-chat", "capabilities": ["completion", "tools", "thinking"]},
            {"name": "local-embed", "capabilities": ["embedding"]},
            {"name": "old-local", "capabilities": []},
            {
                "name": "cloud:1214-cloud",
                "capabilities": ["completion", "tools"],
                "remote_host": "https://ollama.com",
            },
            {"name": "proxy-cloud-model", "capabilities": ["completion", "tools"]},
        ]
    }
    assert ollama_local_models_from_tags(payload) == ["local-chat", "old-local"]


@pytest.mark.unit
def test_cloud_ollama_catalog_keeps_only_tool_capable_chat_models():
    payload = {
        "models": [
            {"name": "deepseek-v4.1-flash", "capabilities": ["completion", "tools", "thinking"]},
            {"name": "zeta-chat", "capabilities": ["completion", "tools", "thinking"]},
            {"name": "clef:27b", "capabilities": ["decision", "vision"]},
            {"name": "mystery-entry", "capabilities": []},
        ]
    }
    assert ollama_cloud_models_from_tags(payload) == [
        ("deepseek-v4.1-flash", "deepseek-v4.1-flash"),
        ("zeta-chat", "zeta-chat"),
    ]


@pytest.mark.unit
def test_catalog_ollama_local_has_no_cloud_fallback_and_cloud_has_full_list():
    catalog = provider_catalog()
    by_id = {provider["id"]: provider for provider in catalog["providers"]}
    assert by_id["ollama"]["models"]["quick"] == []
    assert by_id["ollama"]["models"]["deep"] == []
    assert by_id["ollama"]["defaultQuickModel"] == ""
    cloud_names = {model["value"] for model in by_id["ollama_cloud"]["models"]["quick"]}
    assert "deepseek-v4.1-flash" in cloud_names
    assert "kimi-k3.1-pro" in cloud_names
    assert "glm-5.4" in cloud_names
    assert len(cloud_names) == 28


@pytest.mark.unit
def test_cli_provider_table_keeps_ollama_first_and_adds_cloud():
    entries = cli_provider_entries()
    ids = [provider_id for _, provider_id, _ in entries]
    assert ids[0] == "ollama"
    assert "ollama_cloud" in ids
    # Region-specific variants stay behind the CLI region prompt.
    assert "qwen-cn" not in ids
    assert "glm-cn" not in ids
    assert "minimax-cn" not in ids


@pytest.mark.unit
def test_ollama_cloud_uses_account_key_and_direct_endpoint(monkeypatch):
    from securityanalysisagents.llm_clients.openai_client import OpenAIClient

    monkeypatch.setenv("OLLAMA_API_KEY", "ollama-cloud-test-key")
    client = OpenAIClient("deepseek-v4.1-flash", provider="ollama_cloud")
    llm = client.get_llm()
    assert str(llm.openai_api_base) == "https://ollama.com/v1"
    key = llm.openai_api_key.get_secret_value()
    assert key == "ollama-cloud-test-key"

    monkeypatch.delenv("OLLAMA_API_KEY", raising=False)
    with pytest.raises(ValueError, match="OLLAMA_API_KEY"):
        create_llm_client("ollama_cloud", "deepseek-v4.1-flash").get_llm()


@pytest.mark.unit
def test_redaction_and_state_subset_do_not_leak_secret_values(monkeypatch):
    monkeypatch.setenv("OPENAI_API_KEY", "sk-very-secret-value")
    assert "sk-very-secret-value" not in _redact("failed with sk-very-secret-value")
    state = {
        "ticker": "AAPL",
        "market_report": "hello",
        "messages": [object()],
        "investment_debate_state": {"bull_history": "bull", "count": 1},
    }
    subset = _state_subset(state)
    assert subset["market_report"] == "hello"
    assert subset["investment_debate_state"]["bull_history"] == "bull"
    assert "messages" not in subset


@pytest.mark.unit
def test_report_sections_include_every_debate_agent_output():
    state = {
        "market_report": "Market report",
        "investment_debate_state": {
            "bull_history": "Bull case",
            "bear_history": "Bear case",
            "judge_decision": "Research plan",
        },
        "risk_debate_state": {
            "aggressive_history": "Aggressive case",
            "conservative_history": "Conservative case",
            "neutral_history": "Neutral case",
            "judge_decision": "Portfolio decision",
        },
    }

    sections = _report_sections(state)

    assert sections["market_report"] == "Market report"
    assert sections["bull_history"] == "Bull case"
    assert sections["bear_history"] == "Bear case"
    assert sections["aggressive_history"] == "Aggressive case"
    assert sections["conservative_history"] == "Conservative case"
    assert sections["neutral_history"] == "Neutral case"
    # These duplicate the top-level investment_plan/final_trade_decision.
    assert "judge_decision" not in sections


@pytest.mark.unit
def test_auth_failure_is_actionable_and_redacted(monkeypatch):
    monkeypatch.setenv("OLLAMA_API_KEY", "secret-value-123")
    exc = RuntimeError("Error code: 401 - Unauthorized secret-value-123")
    message = _run_error_message(exc, "ollama_cloud")
    assert message.startswith("Ollama · Cloud rejected the saved API key.")
    assert "Error code: 401" in message  # original provider detail is retained
    assert "OLLAMA_API_KEY" in message
    assert "https://ollama.com/settings/keys" in message
    assert "secret-value-123" not in message


@pytest.mark.unit
def test_non_auth_error_keeps_provider_detail():
    assert _run_error_message(RuntimeError("rate limit exceeded"), "ollama_cloud") == (
        "rate limit exceeded"
    )


@pytest.mark.unit
def test_save_report_command_writes_tree(tmp_path, capsys):
    state = {
        "market_report": "Market report",
        "sentiment_report": "",
        "news_report": "",
        "fundamentals_report": "",
        "investment_debate_state": {"bull_history": "Bull", "bear_history": "", "judge_decision": "Plan"},
        "trader_investment_plan": "Trade",
        "risk_debate_state": {"aggressive_history": "", "conservative_history": "", "neutral_history": "", "judge_decision": "Final"},
        "investment_plan": "Plan",
        "final_trade_decision": "Final",
    }
    result = _save_report(
        {"final_state": state, "ticker": "AAPL", "save_path": str(tmp_path / "report")}
    )
    assert result == 0
    payload = json.loads(capsys.readouterr().out.strip())
    assert payload["ok"] is True
    assert (tmp_path / "report" / "complete_report.md").is_file()
    assert (tmp_path / "report" / "1_analysts" / "market.md").read_text() == "Market report"


class _FakeMemory:
    def get_past_context(self, ticker):
        return "past context"

    def store_decision(self, **kwargs):
        self.stored = kwargs


class _FakePropagator:
    def create_initial_state(self, ticker, analysis_date, **kwargs):
        return {"company_of_interest": ticker, "trade_date": analysis_date, **kwargs}

    def get_graph_args(self, callbacks=None):
        return {"config": {}}


@pytest.mark.unit
def test_run_request_streams_events_and_completes(monkeypatch, capsys):
    """Exercise the bridge's run loop without an LLM or network call."""
    from securityanalysisagents.graph import trading_graph

    class FakeWorkflow:
        def compile(self, checkpointer=None):
            return self

    class FakeGraph:
        workflow = FakeWorkflow()

        def __init__(self, analysts, debug=False, config=None, callbacks=None):
            self.selected_analysts = analysts
            self.config = config or {}
            self.memory_log = _FakeMemory()
            self.propagator = _FakePropagator()
            self.graph = self
            self.curr_state = None
            self._checkpointer_ctx = None
            self.logged = None

        def _resolve_pending_entries(self, ticker):
            self.resolved = ticker

        def resolve_instrument_context(self, ticker, asset_type="stock"):
            return "Apple Inc."

        def _run_signature(self, asset_type):
            return f"sig-{asset_type}"

        def stream(self, initial_state, **kwargs):
            yield {
                "messages": [SimpleNamespace(id="m1", content="hello", type="ai", tool_calls=[])],
                "market_report": "Market report",
                "final_trade_decision": "Final decision",
            }
            yield {
                "messages": [],
                "market_report": "Market report",
                "final_trade_decision": "Final decision",
                "investment_debate_state": {
                    "bull_history": "Bull case",
                    "bear_history": "Bear case",
                },
                "risk_debate_state": {
                    "aggressive_history": "Aggressive case",
                    "conservative_history": "Conservative case",
                    "neutral_history": "Neutral case",
                    "judge_decision": "Final decision",
                },
            }

        def _log_state(self, trade_date, state):
            self.logged = (trade_date, state)

        def process_signal(self, text):
            return "HOLD"

    monkeypatch.setattr(trading_graph, "SecurityAnalysisAgentsGraph", FakeGraph)
    request = {
        "ticker": "AAPL",
        "analysis_date": "2026-12-29",
        "llm_provider": "google",
        "quick_think_llm": "gemini-3.5-flash",
        "deep_think_llm": "gemini-3.1-pro-preview",
        "analysts": ["market"],
        "research_depth": 1,
        "output_language": "English",
        "checkpoint": False,
    }

    assert _run_request(request) == 0
    lines = [json.loads(line) for line in capsys.readouterr().out.splitlines() if line.strip()]
    types = [line["type"] for line in lines]
    assert types[0] == "started"
    assert "message" in types
    assert "report" in types
    assert types[-1] == "complete"
    report_sections = {
        line["section"] for line in lines if line["type"] == "report"
    }
    assert {
        "market_report",
        "bull_history",
        "bear_history",
        "aggressive_history",
        "conservative_history",
        "neutral_history",
    } <= report_sections
    complete = lines[-1]
    assert complete["decision"] == "HOLD"
    assert complete["finalState"]["market_report"] == "Market report"
    assert complete["finalState"]["investment_debate_state"]["bull_history"] == "Bull case"
    assert complete["finalState"]["risk_debate_state"]["neutral_history"] == "Neutral case"
    assert complete["stats"]["llm_calls"] == 0
    assert complete["runDirectory"].endswith(
        "/AAPL/SecurityAnalysisAgentsStrategy_logs"
    )


@pytest.mark.unit
def test_run_request_rejects_unknown_provider_without_side_effects(monkeypatch, capsys):
    request = {
        "ticker": "AAPL",
        "analysis_date": "2026-12-29",
        "llm_provider": "not-a-provider",
        "quick_think_llm": "m",
        "deep_think_llm": "m",
        "analysts": ["market"],
    }
    monkeypatch.setattr(sys, "stdin", io.StringIO(json.dumps(request)))
    assert main(["run"]) == 1
    events = [json.loads(line) for line in capsys.readouterr().out.splitlines() if line.strip()]
    assert events[-1]["type"] == "error"
    assert "Unsupported LLM provider" in events[-1]["message"]


@pytest.mark.unit
def test_latest_report_returns_the_same_final_state_shape(tmp_path, monkeypatch, capsys):
    from securityanalysisagents.default_config import DEFAULT_CONFIG

    monkeypatch.setitem(DEFAULT_CONFIG, "results_dir", str(tmp_path))
    log_dir = tmp_path / "AAPL" / "SecurityAnalysisAgentsStrategy_logs"
    log_dir.mkdir(parents=True)
    (log_dir / "full_states_log_2026-12-29.json").write_text(
        json.dumps({
            "company_of_interest": "AAPL",
            "trade_date": "2026-12-29",
            "market_report": "Market report",
            "final_report": "# AAPL — Investment Committee Brief",
            "final_trade_decision": "**Rating**: Buy\n**Executive Summary**: Add.",
            "trader_investment_decision": "Trader plan",
            "investment_debate_state": {
                "bull_history": "Bull case",
                "bear_history": "Bear case",
            },
            "risk_debate_state": {
                "aggressive_history": "Aggressive case",
                "conservative_history": "Conservative case",
                "neutral_history": "Neutral case",
            },
        }),
        encoding="utf-8",
    )

    assert _latest_report() == 0
    event = json.loads(capsys.readouterr().out)
    assert event["ok"] is True
    assert event["ticker"] == "AAPL"
    assert event["analysisDate"] == "2026-12-29"
    assert event["decision"] == "Buy"
    assert event["finalState"]["market_report"] == "Market report"
    assert event["finalState"]["trader_investment_plan"] == "Trader plan"
    assert event["finalState"]["final_report"].startswith("# AAPL")
    assert event["finalState"]["investment_debate_state"]["bull_history"] == "Bull case"
    assert event["finalState"]["risk_debate_state"]["conservative_history"] == "Conservative case"
    assert event["runDirectory"] == str(log_dir)


@pytest.mark.unit
def test_latest_report_without_logs_says_so(tmp_path, monkeypatch, capsys):
    from securityanalysisagents.default_config import DEFAULT_CONFIG

    monkeypatch.setitem(DEFAULT_CONFIG, "results_dir", str(tmp_path))
    assert _latest_report() == 0
    event = json.loads(capsys.readouterr().out)
    assert event["ok"] is False
    assert "No saved report" in event["message"]
