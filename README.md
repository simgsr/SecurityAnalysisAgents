<p align="center">
  <img src="assets/TauricResearch.png" style="width: 60%; height: auto;">
</p>

<div align="center" style="line-height: 1;">
  <a href="https://arxiv.org/abs/2412.20138" target="_blank"><img alt="arXiv" src="https://img.shields.io/badge/arXiv-2412.20138-B31B1B?logo=arxiv"/></a>
  <a href="https://discord.com/invite/hk9PGKShPK" target="_blank"><img alt="Discord" src="https://img.shields.io/badge/Discord-TradingResearch-7289da?logo=discord&logoColor=white&color=7289da"/></a>
  <a href="https://x.com/TauricResearch" target="_blank"><img alt="X Follow" src="https://img.shields.io/badge/X-TauricResearch-white?logo=x&logoColor=white"/></a>
  <a href="https://github.com/TauricResearch/" target="_blank"><img alt="Community" src="https://img.shields.io/badge/GitHub_Community-TauricResearch-14C290?logo=discourse"/></a>
</div>
<br>
<div align="center">
  <a href="https://github.com/TauricResearch" target="_blank"><img alt="SecurityAnalysisAgents #1 Repository of the Day" src="https://trendshift.io/api/badge/repositories/16192" width="250" height="55"/></a>
</div>
<br>
<div align="center">
  <!-- Keep these links. Translations will automatically update with the README. -->
  <a href="https://www.readme-i18n.com/TauricResearch/SecurityAnalysisAgents?lang=de">Deutsch</a> | 
  <a href="https://www.readme-i18n.com/TauricResearch/SecurityAnalysisAgents?lang=es">Español</a> | 
  <a href="https://www.readme-i18n.com/TauricResearch/SecurityAnalysisAgents?lang=fr">français</a> | 
  <a href="https://www.readme-i18n.com/TauricResearch/SecurityAnalysisAgents?lang=ja">日本語</a> | 
  <a href="https://www.readme-i18n.com/TauricResearch/SecurityAnalysisAgents?lang=ko">한국어</a> | 
  <a href="https://www.readme-i18n.com/TauricResearch/SecurityAnalysisAgents?lang=pt">Português</a> | 
  <a href="https://www.readme-i18n.com/TauricResearch/SecurityAnalysisAgents?lang=ru">Русский</a> | 
  <a href="https://www.readme-i18n.com/TauricResearch/SecurityAnalysisAgents?lang=zh">中文</a>
</div>

---

# SecurityAnalysisAgents: Multi-Agents LLM Financial Trading Framework

## News
- [2026-07] **SecurityAnalysisAgents v0.3.1** released with correctness and stability fixes: Alpha Vantage look-ahead filtering, graph-router crash-safety, graph-shape-aware checkpoint resume, working crypto sentiment sources, a configurable LLM retry budget, Bedrock API-key auth, and Claude Sonnet 5 / Fable 5 support. See [CHANGELOG.md](CHANGELOG.md) for the full list.
- [2026-06] **SecurityAnalysisAgents v0.3.0** released with a verified data-access contract, an expanded provider registry (NVIDIA, Kimi, Groq, Mistral, Bedrock, and any OpenAI-compatible endpoint), FRED and Polymarket data vendors, a current-generation model catalog, and a CI gate.
- [2026-05] **SecurityAnalysisAgents v0.2.5** released with the grounded Sentiment Analyst, GPT-5.5 etc. model coverage, Qwen/GLM/MiniMax dual-region support, `SECURITYANALYSISAGENTS_*` env-var configurability with API-key auto-detection, remote Ollama support, non-US alpha benchmarks, and ticker path-traversal hardening.
- [2026-04] **SecurityAnalysisAgents v0.2.4** released with structured-output agents (Research Manager, Trader, Portfolio Manager), LangGraph checkpoint resume, persistent decision log, DeepSeek/Qwen/GLM/Azure provider support, Docker, and a Windows UTF-8 encoding fix.
- [2026-03] **SecurityAnalysisAgents v0.2.3** released with multi-language support, GPT-5.4 family models, unified model catalog, backtesting date fidelity, and proxy support.
- [2026-03] **SecurityAnalysisAgents v0.2.2** released with GPT-5.4/Gemini 3.1/Claude 4.6 model coverage, five-tier rating scale, OpenAI Responses API, Anthropic effort control, and cross-platform stability.
- [2026-02] **SecurityAnalysisAgents v0.2.0** released with multi-provider LLM support (GPT-5.x, Gemini 3.x, Claude 4.x, Grok 4.x) and improved system architecture.
- [2026-01] **Trading-R1** [Technical Report](https://arxiv.org/abs/2509.11420) released, with [Terminal](https://github.com/TauricResearch/Trading-R1) expected to land soon.

<div align="center">

🚀 [SecurityAnalysisAgents](#securityanalysisagents-framework) | ⚡ [Installation & CLI](#installation-and-cli) | 🎬 [Demo](https://www.youtube.com/watch?v=90gr5lwjIho) | 📦 [Package Usage](#securityanalysisagents-package) | 🤝 [Contributing](#contributing) | 📄 [Citation](#citation)

</div>

> 🎉 **SecurityAnalysisAgents** officially released! We have received numerous inquiries about the work, and we would like to express our thanks for the enthusiasm in our community.
>
> So we decided to fully open-source the framework. Looking forward to building impactful projects with you!

## SecurityAnalysisAgents Framework

SecurityAnalysisAgents is a multi-agent trading framework that mirrors the dynamics of real-world trading firms. By deploying specialized LLM-powered agents: from fundamental analysts, sentiment experts, and technical analysts, to trader, risk management team, the platform collaboratively evaluates market conditions and informs trading decisions. Moreover, these agents engage in dynamic discussions to pinpoint the optimal strategy.

<p align="center">
  <img src="assets/schema.png" style="width: 100%; height: auto;">
</p>

> SecurityAnalysisAgents framework is designed for research purposes. Trading performance may vary based on many factors, including the chosen backbone language models, model temperature, trading periods, the quality of data, and other non-deterministic factors. [It is not intended as financial, investment, or trading advice.](https://tauric.ai/disclaimer/)

Our framework decomposes complex trading tasks into specialized roles.

### Analyst Team
- Fundamentals Analyst: Evaluates company financials and performance metrics, identifying intrinsic values and potential red flags.
- Sentiment Analyst: Aggregates news headlines, StockTwits, and Reddit chatter into a single sentiment read to gauge short-term market mood.
- News Analyst: Monitors global news and macroeconomic indicators, interpreting the impact of events on market conditions.
- Technical Analyst: Utilizes technical indicators (like MACD and RSI) to detect trading patterns and forecast price movements.

<p align="center">
  <img src="assets/analyst.png" width="100%" style="display: inline-block; margin: 0 2%;">
</p>

### Researcher Team
- Comprises both bullish and bearish researchers who critically assess the insights provided by the Analyst Team. Through structured debates, they balance potential gains against inherent risks.

<p align="center">
  <img src="assets/researcher.png" width="70%" style="display: inline-block; margin: 0 2%;">
</p>

### Trader Agent
- Composes reports from the analysts and researchers to make informed trading decisions, determining the timing and magnitude of trades.

<p align="center">
  <img src="assets/trader.png" width="70%" style="display: inline-block; margin: 0 2%;">
</p>

### Risk Management and Portfolio Manager
- Continuously evaluates portfolio risk by assessing market volatility, liquidity, and other risk factors. The risk management team evaluates and adjusts trading strategies, providing assessment reports to the Portfolio Manager for final decision.
- The Portfolio Manager approves/rejects the transaction proposal. If approved, the order will be sent to the simulated exchange and executed.

<p align="center">
  <img src="assets/risk.png" width="70%" style="display: inline-block; margin: 0 2%;">
</p>

## Installation and CLI

### Quick start

You need Python 3.10+ and `make`. No conda, Node, or manual virtualenv activation
is required for the local install.

```bash
git clone https://github.com/simgsr/SecurityAnalysisAgents.git
cd SecurityAnalysisAgents
make install        # create .venv, install the app + dev tools, create .env
make run            # launch the interactive CLI
```

`make run` is the shortcut: it runs the same bootstrap automatically when
`.venv` is missing or `pyproject.toml` has changed, so after cloning you can
go straight to `make run`. The Python `make` targets invoke `.venv/bin/python`
directly, so there is no `source .venv/bin/activate` step.

`make install` copies `.env.example` to `.env` only when `.env` does not exist;
an existing `.env` is never overwritten. You do not need an API key to start:
the default provider is Ollama. For a hosted provider, add one key to `.env` or
paste it when the CLI prompts for it.

If your `python3` is older than 3.10, pick a compatible interpreter explicitly:
`make install PYTHON=/path/to/python3.12`.

Verify the install without making any LLM calls, then run the developer checks:

```bash
make verify         # dependency check + imports + CLI help
make test           # test suite
make lint           # ruff
```

Run `make` with no target for the full command list (install, run, verify,
demo, docker, test, lint, lock, clean).

#### Optional: auto-activate on `cd`

`make` already handles `.venv` for you. If you also want `cd` to activate it and
load `.env`, install [direnv](https://direnv.net), hook it into your shell, and
run `direnv allow` once in this folder. The committed `.envrc` only adds
`.venv/bin` to `PATH` and loads `.env`; it is strictly optional.

#### Reproducible install

`make install` resolves fresh from `pyproject.toml`. For the exact pinned
reference set (maintainer's macOS + Python 3.12), use the checked-in lock:

```bash
make install-locked   # uses Python 3.12 and installs requirements.lock
```

`make install-locked` recreates `.venv` with Python 3.12 if needed and fails
with an actionable message when no `python3.12` is installed. The lock is
platform/Python-specific, so use `make install` on other platforms.

### Docker

Alternatively, run in a container (reads `.env` for your keys):
```bash
cp .env.example .env  # add your API keys
make docker-run       # docker compose run --rm securityanalysisagents
```

For local models with Ollama:
```bash
make docker-ollama    # docker compose --profile ollama run --rm securityanalysisagents-ollama
```

### Choose an LLM provider

The default provider is Ollama, so no API key is required for local models.
Install it from [ollama.com/download](https://ollama.com/download) and make sure
`ollama` is on your `PATH`; the CLI starts a local server when needed. Cloud proxy
models (the default `:cloud` models) use a one-time `ollama signin` on the host.

For a hosted provider, set the key for the provider you choose in `.env`
(created by `make install`) or export it in your shell. You only need one:

```bash
export OPENAI_API_KEY=...          # OpenAI (GPT)
export GOOGLE_API_KEY=...          # Google (Gemini)
export ANTHROPIC_API_KEY=...       # Anthropic (Claude)
export XAI_API_KEY=...             # xAI (Grok)
export DEEPSEEK_API_KEY=...        # DeepSeek
export DASHSCOPE_API_KEY=...       # Qwen — International (dashscope-intl.aliyuncs.com)
export DASHSCOPE_CN_API_KEY=...    # Qwen — China (dashscope.aliyuncs.com)
export ZHIPU_API_KEY=...           # GLM via Z.AI (international)
export ZHIPU_CN_API_KEY=...        # GLM via BigModel (China, open.bigmodel.cn)
export MINIMAX_API_KEY=...         # MiniMax — Global (api.minimax.io)
export MINIMAX_CN_API_KEY=...      # MiniMax — China (api.minimaxi.com)
export OPENROUTER_API_KEY=...      # OpenRouter
export OLLAMA_API_KEY=...          # Ollama Cloud (ollama.com/v1; local Ollama needs no key)
export ALPHA_VANTAGE_API_KEY=...   # Alpha Vantage
```

For Azure OpenAI, copy `.env.enterprise.example` to `.env.enterprise` and fill in your credentials.

For AWS Bedrock, install the extra with `.venv/bin/python -m pip install -e ".[bedrock]"`, set `llm_provider: "bedrock"`, configure AWS credentials (environment variables, `~/.aws/credentials`, or an IAM role) and `AWS_DEFAULT_REGION`, and use a Bedrock model ID, e.g. `us.anthropic.claude-opus-4-8-v1:0`.

For local models, use Ollama. In the interactive CLI it's the **first** entry in the "Select your LLM Provider" menu; choose it and — when the endpoint is local and no server is running — the CLI auto-starts `ollama serve` for you (it must be installed and on your `PATH`; a remote `OLLAMA_BASE_URL` is left untouched). You can also set it non-interactively with `llm_provider: "ollama"`. The default endpoint is `http://localhost:11434/v1`; set `OLLAMA_BASE_URL` to point at a remote `ollama-serve`. After you pick your thinking-agent models, the CLI auto-pulls any that aren't already present locally (`:cloud` proxy models and remote endpoints are skipped). Pick "Custom model ID" in the CLI for any model not listed by default; you can still pull manually with `ollama pull <name>`.

For any other OpenAI-compatible server (vLLM, LM Studio, llama.cpp, or a custom relay), use `llm_provider: "openai_compatible"` and set the endpoint via `backend_url` (or `SECURITYANALYSISAGENTS_LLM_BACKEND_URL`), e.g. `http://localhost:8000/v1` for vLLM or `http://localhost:1234/v1` for LM Studio. The model is whatever your server serves. No key is needed for local servers; set `OPENAI_COMPATIBLE_API_KEY` when the endpoint requires one.

### CLI Usage

Launch the interactive CLI:
```bash
make run                        # recommended; bootstraps .venv if needed
.venv/bin/python -m cli.main    # same CLI directly, without make
```
After activating `.venv` (optional), the installed `securityanalysisagents`
command is also available; `make run ARGS="--help"` shows non-interactive help.
You will see a screen where you can select your desired tickers, analysis date, LLM provider, research depth, and more.

### Native macOS app

The repository now includes a native SwiftUI macOS app. It keeps the Python
analysis engine and adds a desktop workflow for the same analysis form, live
progress, report reading/export, checkpoints, and provider/key management.
The Run screen renders the report as a document (title hierarchy, paragraphs,
lists, tables and native charts), with a **Sections** jump menu and a
**Share & Export** menu: Export PDF (Letter pages), HTML or Markdown, Copy
Report (rich text with Markdown fallback), Share Report…, and Save Full Report
Tree. **Open Last Saved Report** reopens the most recent completed run from the
engine's state log after a relaunch. A final Financial Report Writer step
turns the team's working papers into the titled **Investment Committee Brief**
shown first in the report.

A separate **Research** sidebar destination adds the `finance-00-workflow`
evidence-first, long-horizon equity research MVP for one listed operating
company. It asks for a ticker, evidence cut-off and holding horizon, builds an
S#-indexed evidence register from vendor annual statements and a dated quote
(Grade C statements, Grade B quote), runs the vendored deterministic
`finance_calc.py` metrics and FCFF/reverse DCF, assigns the non-compensating
G1–G4 gates and returns `CANDIDATE | WATCH | PASS | NO THESIS` with a memo,
countercase, pre-mortem and data gaps. It is a research conclusion, not a
trading signal, price target or personalized advice. Vendor-only data cannot
make G3 `MET`, so no `CANDIDATE` is emitted without primary filing evidence.
The result is saved under `~/.securityanalysisagents/research/` for **Open Last
Research** and reuses the report reader and export/share menu.

Requirements:

- macOS 14+ and Xcode
- [XcodeGen](https://github.com/yonaskolb/XcodeGen): `brew install xcodegen`
- The Python engine environment: `make install` in this checkout

Build and open it:

```bash
make macos-app      # builds dist/SecurityAnalysisAgents.app
make macos-run      # builds and opens the app
make macos-install  # installs the app into /Applications (or ~/Applications)
make macos-test     # runs the Swift unit tests
```

`make macos-run` only opens the local `dist/` build — it does **not** add the
app to Launchpad or Spotlight. Run `make macos-install` once to install
`SecurityAnalysisAgents.app` into `/Applications` (or `~/Applications` when
that folder is not writable), then open it from Launchpad/Spotlight.

The app is repo-backed (the same pattern as the bbtc_sermon reference app): it
locates the checkout and its `.venv`, then launches
`python -m securityanalysisagents.macos_bridge`. If the checkout is not found,
use **Providers → Choose Folder…** or set
`SECURITYANALYSISAGENTS_ENGINE_ROOT`. The `.app` does not embed a Python
runtime; run `make install` in the checkout first.

If the checkout lives in Documents, Desktop, or Downloads, macOS may ask for
access to that folder on first launch (for example: “SecurityAnalysisAgents
would like to access files in your Documents folder”). Choose **Allow** so the
app can launch its Python engine. The app explains this reason in the system
permission prompt.

The **Providers** sidebar contains:

- **Ollama · Local** — keyless local inference with live model discovery,
  endpoint refresh, start/open Ollama, and model pull controls. Its model
  picker lists every installed non-cloud chat/tool model from `ollama list`;
  embedding-only models are excluded.
- **Ollama · Cloud** — direct `https://ollama.com/v1` access using
  `OLLAMA_API_KEY`. Its model picker lists all completion-capable, tool-capable
  models available from `https://ollama.com/api/tags` (28 at the time of
  writing) and can refresh the catalog in place.
- **Google Gemini** and every existing hosted provider (OpenAI, Anthropic,
  xAI, DeepSeek, Qwen/GLM/MiniMax regions, OpenRouter, Mistral, Kimi, Groq,
  NVIDIA NIM, Azure, Bedrock, OpenAI-compatible).

Provider keys are stored in macOS Keychain (service
`com.simgsr.SecurityAnalysisAgents`) and passed to the engine only as child
process environment variables. An existing `.env` or shell environment remains
a fallback; the app never rewrites `.env`. Missing keys show a per-provider
“API key required” state. Each key-bearing provider has a **Get API Key**
button that opens its official key page (the same pattern as the reference
app). A saved key is labeled as Keychain configuration, not as proof the
provider is reachable.

Optional Alpha Vantage and FRED data keys remain `.env`/environment settings
for the Python engine; the default yfinance data path needs no key.

### Markets and tickers

SecurityAnalysisAgents works with any market Yahoo Finance covers, using the exchange-suffixed ticker. Company identity and the alpha benchmark resolve automatically per market.

- US: `AAPL`, `SPY`
- Hong Kong: `0700.HK` · Tokyo: `7203.T` · London: `AZN.L`
- India: `RELIANCE.NS`, `.BO` · Canada: `.TO` · Australia: `.AX`
- China A-shares: Shanghai `.SS`, Shenzhen `.SZ` (e.g. `600519.SS` for Kweichow Moutai)
- Crypto: `BTC-USD`, `ETH-USD`

<p align="center">
  <img src="assets/cli/cli_init.png" width="100%" style="display: inline-block; margin: 0 2%;">
</p>

An interface will appear showing results as they load, letting you track the agent's progress as it runs.

<p align="center">
  <img src="assets/cli/cli_news.png" width="100%" style="display: inline-block; margin: 0 2%;">
</p>

<p align="center">
  <img src="assets/cli/cli_transaction.png" width="100%" style="display: inline-block; margin: 0 2%;">
</p>

## SecurityAnalysisAgents Package

### Implementation Details

We built SecurityAnalysisAgents with LangGraph to ensure flexibility and modularity. The framework supports multiple LLM providers: OpenAI, Google, Anthropic, xAI, DeepSeek, Qwen (Alibaba DashScope, international and China endpoints), GLM (Zhipu), MiniMax (global + China), OpenRouter, Ollama for local models, and Azure OpenAI for enterprise.

### Python Usage

To use SecurityAnalysisAgents inside your code, you can import the `securityanalysisagents` module and initialize a `SecurityAnalysisAgentsGraph()` object. The `.propagate()` function will return a decision. You can run `main.py`, here's also a quick example:

```python
from securityanalysisagents.graph.trading_graph import SecurityAnalysisAgentsGraph
from securityanalysisagents.default_config import DEFAULT_CONFIG

ta = SecurityAnalysisAgentsGraph(debug=True, config=DEFAULT_CONFIG.copy())

# forward propagate
_, decision = ta.propagate("NVDA", "2026-01-15")
print(decision)
```

You can also adjust the default configuration to set your own choice of LLMs, debate rounds, etc.

```python
from securityanalysisagents.graph.trading_graph import SecurityAnalysisAgentsGraph
from securityanalysisagents.default_config import DEFAULT_CONFIG

config = DEFAULT_CONFIG.copy()
config["llm_provider"] = "openai"        # e.g. openai, google, anthropic, deepseek, groq, ollama; openai_compatible covers any OpenAI-compatible endpoint (vLLM, LM Studio, llama.cpp, ...)
config["deep_think_llm"] = "gpt-5.5"     # Model for complex reasoning
config["quick_think_llm"] = "gpt-5.4-mini" # Model for quick tasks
config["max_debate_rounds"] = 2

ta = SecurityAnalysisAgentsGraph(debug=True, config=config)
_, decision = ta.propagate("NVDA", "2026-01-15")
print(decision)
```

See `securityanalysisagents/default_config.py` for all configuration options.

## Persistence and Recovery

SecurityAnalysisAgents persists two kinds of state across runs.

### Decision log

The decision log is always on. Each completed run appends its decision to `~/.securityanalysisagents/memory/trading_memory.md`. On the next run for the same ticker, SecurityAnalysisAgents fetches the realised return (raw and alpha vs SPY), generates a one-paragraph reflection, and injects the most recent same-ticker decisions plus recent cross-ticker lessons into the Portfolio Manager prompt, so each analysis carries forward what worked and what didn't.

Override the path with `SECURITYANALYSISAGENTS_MEMORY_LOG_PATH`.

### Checkpoint resume

Checkpoint resume is opt-in via `--checkpoint`. When enabled, LangGraph saves state after each node so a crashed or interrupted run resumes from the last successful step instead of starting over. On a resume run you will see `Resuming from step N for <TICKER> on <date>` in the logs; on a new run you will see `Starting fresh`. Checkpoints are cleared automatically on successful completion.

Per-ticker SQLite databases live at `~/.securityanalysisagents/cache/checkpoints/<TICKER>.db` (override the base with `SECURITYANALYSISAGENTS_CACHE_DIR`). Use `--clear-checkpoints` to reset all of them before a run.

```bash
securityanalysisagents analyze --checkpoint           # enable for this run
securityanalysisagents analyze --clear-checkpoints    # reset before running
```

```python
config = DEFAULT_CONFIG.copy()
config["checkpoint_enabled"] = True
ta = SecurityAnalysisAgentsGraph(config=config)
_, decision = ta.propagate("NVDA", "2026-01-15")
```

## Reproducibility

SecurityAnalysisAgents is LLM-driven, so two runs of the same ticker and date can differ. This is expected for a research tool built on language models, not a defect. The variation comes from a few distinct sources, and it helps to separate them.

Language model sampling is non-deterministic. Even at a fixed temperature, providers do not guarantee byte-identical output across calls, and reasoning models (the default GPT-5.x family, and any thinking-mode model) vary the most because their internal reasoning is itself sampled.

Live data moves. News, StockTwits, and Reddit return different content as time passes, so a run today sees different inputs than a run last week even for the same historical trade date. Pin the analysis date to hold the price and indicator window fixed, but the social and news sources still reflect "now".

To reduce variation you can lower the sampling temperature. Set `temperature` in your config (or `SECURITYANALYSISAGENTS_TEMPERATURE` in `.env`); lower values make models that honor it more repeatable. The current curated models are reasoning-first and largely ignore temperature, so for tighter reproducibility use a non-reasoning model, which you can set explicitly via the Custom model ID option.

```python
config = DEFAULT_CONFIG.copy()
config["llm_provider"] = "openai"
config["temperature"] = 0.0
# Reasoning models ignore temperature. For tighter reproducibility, set a
# non-reasoning deep/quick model explicitly (e.g. via the Custom model ID option).
```

What does not vary anymore: the analyzed company identity is resolved deterministically from the ticker before any agent runs, and the market analyst grounds exact price and indicator claims in a verified data snapshot. Earlier reports of "different companies" or fabricated price levels across runs are addressed by these two mechanisms.

Backtest results are not guaranteed to match any published figure. Returns depend on the model, the temperature, the date range, data quality, and the sampling above. Treat the framework as a research scaffold for studying multi-agent analysis, not as a strategy with a fixed, replicable return.

## Contributing

Contributions are welcome: bug fixes, documentation, and feature ideas; past contributions are credited per release in [`CHANGELOG.md`](CHANGELOG.md).

## Citation

Please reference our work if you find *SecurityAnalysisAgents* provides you with some help :)

```
@misc{xiao2025securityanalysisagentsmultiagentsllmfinancial,
      title={SecurityAnalysisAgents: Multi-Agents LLM Financial Trading Framework}, 
      author={Yijia Xiao and Edward Sun and Di Luo and Wei Wang},
      year={2025},
      eprint={2412.20138},
      archivePrefix={arXiv},
      primaryClass={q-fin.TR},
      url={https://arxiv.org/abs/2412.20138}, 
}
```
