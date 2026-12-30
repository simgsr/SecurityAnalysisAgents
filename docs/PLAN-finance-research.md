# Task Plan & Design Review — integrate `finance-00-workflow`

Date: 2026-12-30
Skill sources: [finance-00-workflow](../../rs-skills/finance-00-workflow/SKILL.md),
`devops-01-plan-design`, `appdev-02-ui-review`, `appdev-03-apple-developer`.

## Task Plan: Equity Research workspace (single-company MVP)

### Goal & constraints

- **Goal:** Add a second, separate research workflow to
  SecurityAnalysisAgents that follows `finance-00-workflow` — evidence pack,
  deterministic calculation, G1–G4 gates, valuation, challenge, decision memo —
  without changing the existing trading-signal graph.
- **User-visible outcome:** a **Research** sidebar destination asks for ticker,
  evidence cutoff and horizon; runs a local Python research pipeline; shows a
  `CANDIDATE / WATCH / PASS / NO THESIS` verdict, four gate cards, valuation
  range, strongest countercase, data gaps and the full research memo in the
  existing block Markdown reader. The memo exports to PDF/HTML/Markdown.
- **Platform:** macOS 14+ SwiftUI app, macOS-only, repo-backed `.venv` engine,
  existing key/provider plumbing. No iOS/iPadOS target.
- **Scope (files/modules):**
  - Python: `securityanalysisagents/research/` (new), `macos_bridge.py`
  - Swift: `Models/ResearchModels.swift`, `Services/ResearchModel.swift`,
    `Views/ResearchView.swift`, `RootView.swift`, `SecurityAnalysisAgentsApp.swift`,
    `Services/BridgeClient.swift`, `Models/BridgeModels.swift`, `Support/Platform.swift`
  - Tests: `tests/test_research_*.py`, `macos/Tests/ResearchModelsTests.swift`
  - Docs: README, CHANGELOG, FEATURE_PARITY, VERIFICATION, UI_REVIEW
- **Risk:** Medium-High — new external data interpretation, new LLM prompt and
  verdict semantics, rendered UI. It must not be confused with the trading
  signal; missing data must stay visible.
- **Rollback:** revert the research commit; no migration, no trading-state
  format change. Research result files are new, additive JSON files under
  `~/.securityanalysisagents/research/`.
- **Non-negotiables from finance skill:** no memory for numbers; no silent
  zeros; calculator for derived metrics; separate fact/claim/estimate/judgment;
  gates do not compensate; no personalized advice; no target price.

### Tasks

- [x] **T1 — Vendor the calculator and add a deterministic wrapper**
  (`securityanalysisagents/research/finance_calc.py`, `calculator.py`).
  - *DoD*: `pytest tests/test_research_calculator.py` proves metrics, DCF,
    reverse DCF, schema-error exit, sensitivity and missing-values-as-null.
- [x] **T2 — Build the evidence pack** (`research/evidence.py`).
  - Read annual income statement, balance sheet and cash flow via yfinance for
    the requested ticker and evidence cutoff; normalize to the calculator
    schema (`periods`, `market`); generate an `S#` evidence register with
    source grade C for vendor statements and B for quote history; list data
    gaps (fewer than 5 complete years, diluted-share unavailability, missing
    minority/preferred rows, reporting vs quote currency mismatch, non-equity
    quote type, financial-sector method mismatch).
  - *DoD*: `pytest tests/test_research_evidence.py` with a fake ticker proves
    mapping, cutoff filtering, missing→None, gaps, and that no audited Grade A
    is claimed for yfinance data.
- [x] **T3 — Research pipeline** (`research/schemas.py`, `pipeline.py`, `report.py`).
  - One structured LLM assessment returns three assumptions, G1–G3 evidence,
    bear case/response, pre-mortem, four lenses, bias check, triggers.
  - Deterministic code runs calculator metrics, builds a three-scenario FCFF
    DCF from the assessment's valuation assumptions, runs reverse DCF, computes
    G4 from the conservative end of the base sensitivity range, applies the
    finance verdict rules, and renders the finance report template with exact
    calculator numbers.
  - *DoD*: `pytest tests/test_research_pipeline.py` with a fake LLM verifies
    the verdict rules, G3 capped when no primary filing exists, G4 from
    valuation, report headings, and no CANDIDATE from vendor-only evidence.
- [x] **T4 — Bridge commands** (`macos_bridge.py`: `research-run`,
  `latest-research`). Stream `started` → `stage` → `complete` (result JSON) /
  `error`; persist `research_<analysis_date>.json`.
  - *DoD*: `pytest tests/test_research_bridge.py` with a fake pipeline proves
    NDJSON contract, result persistence and latest lookup.
- [x] **T5 — Swift research workspace.**
  - `ResearchModels.swift` decodes the result; `ResearchModel` owns phase,
    stage, ticker/date/horizon, start/stop and `Open Last Research`;
    `ResearchView` shows inputs + provider provenance, verdict banner,
    G1–G4 cards, valuation range, gaps, full memo; `ReportExporter` reused for
    PDF/HTML/Markdown export; `.research` added as a **separate** sidebar
    destination.
  - *DoD*: `xcodebuild ... test` passes a decoding fixture and verdict/gate
    model test; `make macos-app` succeeds; the trading `.analysis/.run`
    screens still compile.
- [x] **T6 — Rendered proof, install and cleanup.**
  - *DoD*: install the new build with `make macos-install`, launch the
    `/Applications` copy, run/open a research result; light + dark screenshot;
    AX census; export PDF proof; UI review verdict in
    `docs/port/UI_REVIEW.md`; Apple cleanup ledger in `docs/port/VERIFICATION.md`.
- [x] **T7 — Docs, evidence, commit.**
  - *DoD*: README, CHANGELOG, FEATURE_PARITY (F-040 / V-051), VERIFICATION;
    `git diff --check`, full Swift/Python suites; conventional commit.

### Not in scope for this MVP

- Primary filing retrieval (SEC EDGAR, HKEXnews, company IR PDFs) and Grade A
  citations. The pipeline labels yfinance vendor data as Grade C and caps G3
  at CONDITIONAL/UNRESOLVED. Later phase.
- Bank/insurer/REIT/revenue-stage valuation methods. Mark G4 `UNRESOLVED` and
  state the method gap rather than using FCFF DCF.
- Multi-company comparison, persisted thesis update, watchlist, order
  execution, price targets, personalized advice.
- A full "all depths" router UI: v1 exposes the full review only.
- Streaming token UI; only stage names and elapsed time are streamed.

## Design review

### API & interface compatibility

- New bridge subcommands only (`research-run`, `latest-research`); `run` and
  `latest-report` are unchanged. The trading `REPORT_FIELDS`, graph and
  verdict (`Buy…Sell`) are not touched.
- New `ResearchResult` JSON is additive; no migration. Swift `BridgeEvent`
  gains optional `stage` and `research` fields, so old events still decode.
- The research verdict vocabulary is separate from trading ratings; the UI
  never maps one to the other.

### Data & persistence

- Inputs are read from the local `.venv` yfinance client; results are written
  to `~/.securityanalysisagents/research/<ticker>/research_<date>.json`.
  Existing report/log files are untouched.
- A missing input is `None` in the calculator JSON; the calculator returns null
  metrics with a reason. Gaps are carried into the verdict and report.
- No silent zeros: minority interest/preferred stock may only be set to 0 with
  an explicit data-gap entry; without them market metrics are omitted.

### Security & privacy

- No new permissions, no Keychain changes, no secrets in inputs or outputs.
  Provider keys continue to pass only via the child process environment.
- Network use is the existing yfinance data path plus the configured LLM
  provider. No new service.

### Performance & concurrency

- Evidence fetch uses annual statements only; one structured LLM call; metrics
  and three DCFs are local and fast (sub-second).
- The Swift model cancels the research process on stop and disables repeated
  starts while running. Stage events update a single label.
- Report rendering uses the existing cached `ReportDocumentStore`, so the long
  research memo does not become the old wall of text.

### Failure modes

- Data fetch error → explicit in-app error, no fabricated report.
- LLM structured-output failure → explicit error with provider detail.
- Valuation inputs missing/non-positive FCF → DCF skipped; G4 `UNRESOLVED`;
  report says why.
- Missing primary filings → G3 cannot be MET; no `CANDIDATE` from vendor data.
- Stop cancels the bridge child; partial work never appears as complete.

### Reproducibility

- `finance_calc.py` is vendored from rs-skills (MIT licence) and pinned in the
  repo; no new Python dependency is added (yfinance, pydantic and langchain are
  already required).
- New tests run offline with fake tickers / fake LLMs; the live yfinance/Ollama
  path is exercised manually and marked in the verification ledger.

### UI contract

- New destination "Research" beside Analyze/Run; provider/model provenance is
  shown next to Run using the same `AppModel` values (provider name, models).
- Verdict is text + coloured symbol; gate statuses are text labels, never
  colour alone. Use the documented `Theme.readingSecondary` token, existing
  semantic colours and the 700 pt reading column.
- Primary action is pinned in a bottom bar; run progress shows stage + Stop;
  empty state offers "Open Last Research"; result shows verdict, gates,
  valuation range, gaps and full memo.
- Both appearances measured; accessibility labels on status badges; minimum
  900×620 window; long tables use the existing horizontal-scroll table view.
- Export is the same screen as the report: `ReportExporter` PDF/HTML/Markdown
  from `ReportExportDocument`; PDF page geometry verified with PDFKit.

### Proof & rollback

- Each task has a named pytest/xcodebuild command above; UI proof is a rendered
  light/dark screenshot + AX block census; install proof is the `/Applications`
  copy reading back the same hash and showing the Research result.
- Rollback = revert commit; results are additive files and the old trading
  graphs do not depend on the new module.

### Verdict

**PASS WITH REVISIONS** — build the single-company, vendor-data MVP described
above with these required scope limits:

1. No `CANDIDATE` unless G1–G3 are MET and no material unknown remains; a
   vendor-only evidence pack caps G3 at `CONDITIONAL`/`UNRESOLVED`.
2. Only non-financial operating companies use FCFF DCF; banks/insurers/REITs
   and non-equity quote types produce `G4 UNRESOLVED` with the method gap
   stated.
3. Keep the existing trading analysis/rating untouched; the new destination
   and vocabulary are separate.
4. Primary filings, comparison and thesis update remain explicitly out of
   scope and are listed as next-phase work.


## Outcome (2026-12-30)

- **Implemented:** `securityanalysisagents/research/` (calculator wrapper,
  evidence pack, one structured assessment call, deterministic DCF/reverse DCF,
  G1–G4 gates, verdict rules, template memo), `research-run`/`latest-research`
  bridge commands, Swift **Research** destination and `ResearchModel`.
- **Proven:** Python **635 passed / 2 skipped**; Swift **32 passed**. Live
  bridge `research-run` AAPL 2026-12-30 with local qwen4: **WATCH**, G1/G2
  CONDITIONAL, G3 UNRESOLVED, G4 NOT MET, 65.16 s, 31,248-char memo, 63
  evidence rows, 7 gaps. Installed app auto-loaded the result; after scroll
  41 AXHeading / 568 AXStaticText at 85,981 chars; screenshots
  `docs/port/evidence/2026-12-30/research-aapl-*`.
- **Verdicts:** UI **PASS WITH FIXES** (`docs/port/UI_REVIEW.md`), local Apple
  install **READY** (`docs/port/APPLE_DEVELOPER_REVIEW.md`). Not a distribution
  release.
- **Not clicked / not verified:** the UI Run button (identical bridge command
  exercised), VoiceOver/AX5/Increase Contrast, Share-sheet destination, and
  primary-filing connectors / comparison / thesis update (explicitly out of
  MVP scope).
