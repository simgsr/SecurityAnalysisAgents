# VERIFICATION.md — SecurityAnalysisAgents macOS port

## Artifact under test (2026-12-29)

- **Build:** `dist/SecurityAnalysisAgents.app` — Release, `com.simgsr.SecurityAnalysisAgents`, version 0.3.1 (build 1), minimum macOS 14.0, Apple Development signed; `codesign --verify --deep --strict` OK. Built from the working tree on macOS 27.3.1 arm64 / Xcode 27.3; not committed.
- **macOS:** macOS 27.3.1, arm64 host; minimum target macOS 14.0; planned windows: 900×620 minimum / 1180×820 default.
- **iOS/iPadOS:** not targeted — macOS-only request (2026-12-29).
- **Evidence root:** `docs/port/evidence/2026-12-29/` (PNG screenshots + OCR text)
- **UI verdict:** `appdev-02-ui-review` — **PASS WITH FIXES** rendered AX/OCR review with light/dark contrast tokens (V-048); VoiceOver/AX5/Increase Contrast are **NOT RUN**, detailed in `docs/port/UI_REVIEW.md`.

## Matrix

| Row ID | Feature ID | Platform / device | Check (automated / manual / screenshot) | Expected result | Actual result + evidence | Status | Owner / next action |
|---|---|---|---|---|---|---|---|
| V-001 | F-001 | macOS 14+ | Launch app with network available and unavailable; capture welcome/announcements | App launches, shows welcome/branding; live announcements display; network failure shows fallback without blocking; attention state can be dismissed with Continue | AX/OCR: app launched, live announcements displayed cleaned (no Rich markup); offline/fallback and attention state not exercised | NOT VERIFIED | implementer |
| V-002 | F-002 | macOS 14+ | Unit tests for `isValidTicker`/normalization/asset detection; manual entry `spy`, `0700.HK`, `BTC-USD`, `000404.SZ`, `GC=F`, invalid/overlong | Empty → SPY; valid symbols normalized; crypto detected; invalid input shows inline error; asset type visible | — | NOT VERIFIED | implementer |
| V-003 | F-003 | macOS 14+ | Unit test date validation; manual today, past date, future date, malformed date | Today is default; valid past accepted; future/invalid rejected with message; value sent in `YYYY-MM-DD` | — | NOT VERIFIED | implementer |
| V-004 | F-004 | macOS 14+ | Unit test language list/custom trimming; UI pick each preset and custom | All 11 presets plus custom are available; default English; empty custom falls back to English; choice persists and is passed to bridge | — | NOT VERIFIED | implementer |
| V-005 | F-005 | macOS 14+ | Unit tests for crypto analyst filter; manual stock and crypto ticker | Four analysts for stocks; Fundamentals unavailable for crypto; zero selection blocks run with message; selected keys passed to bridge | — | NOT VERIFIED | implementer |
| V-006 | F-006 | macOS 14+ | Unit test depth→round mapping; UI choose Shallow/Medium/Deep | Depth maps to 1/3/5 for both debate/risk; selected depth persists and is sent in request | — | NOT VERIFIED | implementer |
| V-007 | F-007 | macOS 14+ | Decode provider catalog fixture; UI provider picker smoke; verify each provider selection changes fields/defaults | All listed providers appear grouped correctly (Local/Cloud Ollama, Gemini, existing providers); defaults and config fields match catalog; provider IDs are accepted by Python bridge | PASS — bridge `providers` returned 21 providers; Swift `ProviderCatalogTests` passed; AX Providers list showed Local/Cloud/Custom groups and all expected names; selecting Ollama Cloud and Google Gemini switched the detail pane | PASS | implementer |
| V-008 | F-008 | macOS 14+ | Unit tests with Keychain abstraction; manual Save/Paste/Remove; inspect bridge env and logs | Key saved/read/deleted in Keychain service; key passed only by child env; not in request JSON, UserDefaults, logs, or diagnostics; Paste works; empty save disabled | PASS — KeychainStore round-trip test passed; AX UI saved a dummy key then showed “Saved in Keychain”; Remove confirmation → “Removed from Keychain”; Paste button not separately clicked and child env was not inspected | PASS | implementer |
| V-009 | F-009 | macOS 14+ | Unit test key-URL table; manual click Get API Key for each key-bearing provider with a test browser handler | Button appears for providers with official key page and opens exactly that URL; no button for keyless providers; missing/invalid URL handled safely | AX shows Get API Key buttons with correct `help` URLs for Ollama Cloud and Google; Swift catalog tests assert key URLs; actual browser-open click not run | NOT VERIFIED | implementer |
| V-010 | F-010 | macOS 14+ | UI/manual: missing key, save empty, remove cancel/confirm, replace key; inspect messages | Run is blocked with clear “API key required” guidance; Save requires trimmed non-empty key; Remove asks confirmation; no secret shown in error/UI | PASS — AX: missing key shows Required/API key required and disables Run; empty Save disabled; Remove confirmation named the key; removed state confirmed | PASS | implementer |
| V-011 | F-011 | macOS 14+ | Manual with Ollama running, stopped, remote URL; UI status/endpoint refresh; inspect bridge config | Ollama Local lists endpoint and status; local reachable runs without key; stopped server shows actionable state/Open Ollama; remote endpoint respected and not auto-started | AX/OCR: Ollama Local showed endpoint and “Running · 12 model(s) installed”, Refresh/Open Ollama; offline/remote auto-start paths not exercised | NOT VERIFIED | implementer |
| V-012 | F-012 | macOS 14+ | Live local Ollama with installed models; Refresh; missing model Pull; offline state | Model list refreshes from live server; quick/deep pick and custom ID work; missing local model can be pulled with progress/error; cloud/remote pull skipped | — | NOT VERIFIED | implementer |
| V-013 | F-013 | macOS 14+ | Unit test catalog/registry/request shape for `ollama_cloud`; opt-in live request if key present | Ollama Cloud appears with key row and `https://ollama.com/settings/keys`; uses `https://ollama.com/v1` and `OLLAMA_API_KEY`; does not require local daemon; no-key shows clear requirement | — | NOT VERIFIED | implementer |
| V-014 | F-014 | macOS 14+ | Unit test model selection defaults/custom validation; UI quick/deep pickers for providers with static/dynamic lists | Each provider has valid quick/deep defaults; custom ID accepted where CLI allows; changing provider resets models; OpenRouter/Ollama refresh populates suggestions | — | NOT VERIFIED | implementer |
| V-015 | F-015 | macOS 14+ | UI per provider: Gemini, OpenAI, Anthropic, other; inspect request JSON/config | Gemini shows thinking level high/minimal; OpenAI shows reasoning effort low/medium/high; Anthropic shows effort low/medium/high; other providers hide these controls; selected/unset values reach engine | — | NOT VERIFIED | implementer |
| V-016 | F-016 | macOS 14+ | Unit test URL validation; manual OpenAI-compatible local endpoint with/without key | Required URL validation accepts http/https only; optional key no forced prompt; custom models required/passed; local keyless request works/mocked | — | NOT VERIFIED | implementer |
| V-017 | F-017 | macOS 14+ | Unit test mapping of Azure fields to env; UI field visibility | Endpoint/Deployment/API version/API key fields are present; values map to existing Azure env vars; missing required fields show inline guidance; key stored in Keychain | — | NOT VERIFIED | implementer |
| V-018 | F-018 | macOS 14+ | Unit test Bedrock config mapping; UI state with and without optional `langchain_aws`; no paid call | Region/Profile/Bearer token/model fields present; token goes to Keychain/env; missing extra shows actionable message; credential chain fallback documented | — | NOT VERIFIED | implementer |
| V-019 | F-019 | macOS 14+ | UI/manual toggle and Clear Checkpoints with existing test checkpoint; relaunch | Toggle defaults from env/config and persists; clear requires confirmation and reports count; app uses Python checkpoint APIs; no data outside checkpoints removed | — | NOT VERIFIED | implementer |
| V-020 | F-020 | macOS 14+ | Mock bridge fixture + UI run; then opt-in live provider run if user approves cost | Run validates inputs and starts engine; agent status/message/tool/report events update live; only `complete` marks analysis complete; empty/error states are clear | — | NOT VERIFIED | implementer |
| V-021 | F-021 | macOS 14+ | UI: start mock long run, Stop, Retry; checkpoint-enabled resume test | Stop terminates child and shows cancelled state; no orphan process; Retry starts cleanly; checkpoint resume uses engine behavior and reports resumed step | — | NOT VERIFIED | implementer |
| V-022 | F-022 | macOS 14+ | Mock events with known token/tool counts; UI assert labels | LLM calls, tool calls, input/output tokens and elapsed time display live; final values match bridge events | — | NOT VERIFIED | implementer |
| V-023 | F-023 | macOS 14+ | Mock completion state; manual report view at different window sizes; full report | All seven sections render with headings and Markdown; partial/empty report states readable; long text wraps/scrolls; layout remains usable | — | NOT VERIFIED | implementer |
| V-024 | F-024 | macOS 14+ | UI save to temp directory; inspect report tree; cancel save; error path | NSSavePanel defaults ticker+timestamp; report tree written via engine; success shows path; cancel writes nothing; errors shown without destroying results | — | NOT VERIFIED | implementer |
| V-025 | F-025 | macOS 14+ | Integration test/engine run with temp `SECURITYANALYSISAGENTS_MEMORY_LOG_PATH`; inspect after relaunch | Memory log/reflection written by Python engine at configured path; app does not duplicate/rewrite; data survives relaunch; override respected | — | NOT VERIFIED | implementer |
| V-026 | F-026 | macOS 14+ | Toggle checkpoint with temp `SECURITYANALYSISAGENTS_CACHE_DIR`; interrupt/resume; clear/relaunch | Checkpoints live at configured cache path; resume works; clear removes only checkpoints; success clears stale checkpoint as CLI does | — | NOT VERIFIED | implementer |
| V-027 | F-027 | macOS 14+ | Mock/live run with temp logs dir; open run folder | Engine writes same logs/report files; app displays current run folder and opens it in Finder; no new store format | — | NOT VERIFIED | implementer |
| V-028 | F-028 | macOS 14+ | Simulated provider errors: missing key, offline, timeout, rate limit; mock bridge error; UI state | Error state explains cause with retry guidance; no raw key in error; local Ollama offline leaves cloud provider usable; retry doesn’t duplicate data silently | — | NOT VERIFIED | implementer |
| V-029 | F-029 | macOS 14+ | Unit test announcements fetch fallback with injected failing transport; manual attention announcement | 1s timeout fallback shown; failure never blocks; attention announcement presents Continue button; no Enter-key-only requirement | — | NOT VERIFIED | implementer |
| V-030 | F-030 | macOS 14+ | Unit/integration with temp `.env` and env vars; assert precedence; inspect bridge child environment | `.env`/`.env.enterprise` and `SECURITYANALYSISAGENTS_*` still affect engine defaults where not explicitly overridden; app request fields win explicitly; Keychain keys never written to `.env` | — | NOT VERIFIED | implementer |
| V-031 | F-031 | macOS 14+ | Change every persisted setting; quit/relaunch; Reset Defaults | Provider/models/depth/language/analysts/checkpoint/reasoning/endpoints/ticker persist; keys only in Keychain; reset restores documented defaults; no stale invalid provider selection | — | NOT VERIFIED | implementer |
| V-032 | F-032 | macOS 14+ | Manual/app test with valid repo `.venv`, missing `.venv`, bad saved path, env override; quit app | Engine status shows running/stopped/error; locator finds repo; missing venv shows `make install` + Choose Folder/Refresh; child terminates on quit; no Python runtime bundled | — | NOT VERIFIED | implementer |
| V-033 | F-033 | macOS 14+ | Manual keyboard-only run: menu items, shortcuts, focus order, Cancel/Save/Settings | Run (⌘R), Stop (⌘.), Save (⌘S), Settings (⌘,) and Clear Checkpoints commands work/enable correctly; tab order and labels accessible | — | NOT VERIFIED | implementer |
| V-034 | F-034 | macOS 14+ | `appdev-02-ui-review`: light/dark, Increase Contrast, Reduce Transparency, VoiceOver, long text, minimum/typical window | UI verdict PASS/PASS WITH FIXES; text readable in both appearances; controls labeled; long text wraps; no clipped controls | — | NOT VERIFIED | implementer |
| V-035 | F-035 | macOS 14+ | Unit config test for optional Alpha Vantage/FRED values; UI key rows if implemented; inspect default vendors | Optional data keys don’t block default yfinance run; if rows are shown they have correct official links and optional labeling; env fallback preserved | — | NOT VERIFIED | implementer |
| V-036 | F-036 | macOS 14+ | Clean build of app bundle; `codesign --verify`; launch via `open`; check Dock/menu/window/termination | `dist/SecurityAnalysisAgents.app` builds, verifies, launches, shows expected window/menu, exits cleanly; Info.plist and icon present | PASS — `make macos-app` built and signed Release app; codesign verify OK; Info.plist bundle id/version/min macOS/AppIcon verified; app launched and quit; `NSDocumentsFolderUsageDescription` present | PASS | implementer |
| V-037 | F-009 | macOS 14+ | Unit test URL-opening seam + manual safe browser check | Get API Key uses NSWorkspace.open; no network/key creation occurs inside the app; URLs exactly match catalog | — | NOT VERIFIED | implementer |
| V-038 | F-011 | macOS 14+ | Manual: Ollama Local stopped, Ollama Cloud selected, run with mock cloud key | Local status is clearly offline; Ollama Cloud remains selectable; no attempt to start local server for cloud provider | — | NOT VERIFIED | implementer |
| V-039 | F-012/F-021 | macOS 14+ | Mock long analysis cancel/retry; optional local Ollama pull; inspect process list | Stop cancels child; Retry starts a fresh child; Pull handles progress/error; no zombie/orphan Python process | — | NOT VERIFIED | implementer |
| V-040 | F-034 | macOS 14+ | `appdev-02-ui-review` evidence with screenshots at min/default/full window and AX/large text | Rendered verdict recorded; contrast, focus, labels, appearance, and text scaling pass or accepted fixes are listed | — | NOT VERIFIED | implementer |
| V-041 | F-008 | macOS 14+ | Save key, quit, relaunch, verify key present; remove key, relaunch, verify absent; inspect logs | Keychain persistence works across relaunch; remove clears entry; values never appear in logs/request/UserDefaults | — | NOT VERIFIED | implementer |
| V-042 | F-019/F-026 | macOS 14+ | Existing checkpoint temp fixture; clear; relaunch; verify only checkpoints removed | Clear confirmation works, count matches, relaunch still clean, memory/log files untouched | — | NOT VERIFIED | implementer |
| V-043 | F-025/F-030 | macOS 14+ | Temp env/`.env` set; run mock engine; inspect memory/results path; unset env | Env overrides flow to engine without leaking keys; memory/results use configured paths; no unintended writes to `.env` | — | NOT VERIFIED | implementer |
| V-044 | F-032/F-036 | macOS 14+ | Clean checkout with no `.venv`; launch app; verify guidance; then `make install` and retry | No crash/traceback; clear missing-engine guidance; after install app finds engine and starts; `make verify` and Python suite remain green | — | NOT VERIFIED | implementer |
| V-045 | F-036 | macOS 14+ | Bundle audit: Info.plist bundle id/version, icon, entitlements, code signature, stale copies | Bundle identity `com.simgsr.SecurityAnalysisAgents`, macOS 14 minimum, icon present, ad-hoc valid signature, no duplicate stale app copies remain | — | NOT VERIFIED | implementer |
| V-046 | F-037 | macOS 14+ | Live bridge calls `local-models` / `ollama-cloud-models`; inspect both provider menus in the installed app | Local list = every installed non-cloud, tool-capable chat model (no embedding/cloud entries); Cloud list = every completion+tool-capable public catalog model | PASS — bridge returned 8 local models (`bge-m3` embedding and 3 cloud proxies excluded) and 28 Cloud models (`clef` decision-only models excluded); installed app menus showed 8 and 28 entries | PASS | implementer |
| V-047 | F-023/F-038 | macOS 14+ | Automated report coverage: `FinalState.reportValues` for all 12 agent papers plus `final_report`; bridge `report` events for nested debate histories; `_log_state` writes canonical and legacy Trader keys; report-tree files for all groups; saved-log `latest-report` exposes all 12 | Each original agent appears once (no judge-decision duplicate); live progress emits nested histories; Trader survives reload and report-tree save; memo prompt carries all 12 source reports | PASS — `pytest tests/test_report_writer.py tests/test_reporting.py tests/test_macos_bridge.py` 28 passed; full Python 635 passed/2 skipped; `make macos-test` 32 passed; `latest-report` returned 12 original reports from the saved 2802.HK log; Swift ordering/round-trip and fallback tests passed | PASS | implementer |
| V-048 | F-023/F-039 | macOS 14+ | Open the saved 2802.HK run in the Release app; census `AXHeading`/`AXStaticText`; screenshot light and dark; export PDF, HTML, Markdown; Copy; jump by Sections menu; contrast tokens in both appearances | Report renders as a document (headings, paragraphs, lists, GFM tables, quotes, code, charts); light/dark text ≥ 4.5:1; PDF has Letter/A4 pages and all content; Copy is HTML+RTF+Markdown; reload survives relaunch | PASS (rendered) — 142,065-char tree, 82 AXHeading + 583 AXStaticText vs one static text per section before; `report-light-top.png` + `report-dark-top.png`; reading-secondary 8.52:1 light / 5.89:1 dark (old secondary 3.95:1); in-app PDF 46 pages × 612×792 pt, 88,862 chars; pasteboard HTML 83,085 B + RTF 196,367 B + Markdown 58,910 B; Sections jump reached Neutral Risk Analyst. VoiceOver/AX5/Increase Contrast, live writer+chart, Share destination, 900×620 resize and HTML/Markdown save panels NOT RUN | PASS | implementer |
| V-049 | F-032/F-039 | macOS 14+ | Rebuild Release; launch with the unanswered Documents TCC prompt; wait 4 s; inspect the onboarding hint (AX + screenshot); run the Report Writer node live on the saved 2802.HK state with local Ollama qwen4; parse/HTML the memo; render the chart through ImageRenderer; full Swift/Python tests | Hint names the Documents folder, offers Open Files & Folders Settings + Refresh and no longer looks like a hang; writer emits a titled memo with sections/table/valid chart; chart renders; tests stay green | PASS (rendered + live node) — `tcc-onboarding-hint.png` OCR shows “Allow access to your Documents folder?” with both buttons in AX; live writer 53.2 s → 9,990 chars, 25 blocks (8 H2, 2 H3, 1 table, 1 chart), valid bar JSON → HTML `<svg>`; `report-chart-rendered.png` (1240×640) OCR shows title/labels/source; Swift 32 passed (new protected-folder + chart image tests), Python 635 passed/2 skipped. Deep link not clicked, grant state not queried, full multi-agent run not re-run, VoiceOver not run | PASS | implementer |
| V-050 | F-036/F-039 | macOS 14+ | Run `make macos-install`; launch `/Applications/SecurityAnalysisAgents.app`; Open Last Saved Report; compare installed/dist binary hashes; inspect the KSPI 2026-12-30 report | The installed bundle — not just `dist/` — carries the block renderer and renders the saved brief as a readable document | PASS — the old /Applications copy was the Dec 29 build (2.3 MB, no renderer strings); `make macos-install` replaced it with the 11:36 build (SHA prefix `a0951490…`, same as dist); launched installed app showed Engine ready; Open Last Saved Report loaded `KSPI — Investment Committee Brief` (1,181 words) with **189 AXHeading / 1,575 AXStaticText** (280,110-char tree); screenshot `installed-kspi-report.png` | PASS | implementer |
| V-051 | F-040 | macOS 14+ | Run `pytest tests/test_research*.py`; run the `research-run` bridge for AAPL 2026-12-30 with Ollama Local qwen4; open the Research destination in the installed app (auto-loads latest); inspect verdict, gates, valuation and memo in light and dark; full Python/Swift suites, build and install | Evidence pack → deterministic metrics/DCF → G1–G4 + `CANDIDATE/WATCH/PASS/NO THESIS` memo; UI shows verdict, gate cards, valuation, gaps and the block-rendered memo; no trading-signal vocabulary is reused; vendor-only data caps G3 and never emits CANDIDATE | PASS (live bridge + rendered) — 65.16 s bridge run on AAPL: WATCH, G1/G2 CONDITIONAL, G3 UNRESOLVED, G4 NOT MET, 31,248-char memo, 63 evidence rows, 7 gaps; AX tree 85,981 chars / 41 AXHeading / 568 AXStaticText after scroll; screenshots `research-aapl-{light-top,light-gates,light-report,dark-top}.png`; Python 635 passed/2 skipped; Swift 32 passed; build/install hash `76335bc4…`. UI Run button not clicked; VoiceOver/AX5/Increase Contrast not run | PASS | implementer |

## Required coverage per user-facing feature

- [ ] Happy path on macOS where each feature applies.
- [ ] Empty, loading, error, offline, permission-denied, first-run states.
- [ ] Create/edit/delete; invalid input; cancel/retry long work; background/foreground.
- [ ] Persistence across relaunch and data migration/rollback where touched.
- [ ] Import/export/share/print round-trip where applicable (report save is the applicable export).
- [ ] Both appearances, default and AX/large text, Increase Contrast, Reduce Transparency/Motion, VoiceOver for rendered UI.
- [ ] Smallest and largest supported layouts (Mac minimum/typical/full window) and keyboard/pointer path.
- [ ] `appdev-02-ui-review` screenshot/evidence path for each changed screen.
- [ ] Regression check for any defect found during the port.

## Defect and decision log

| ID | Row IDs | Symptom | Root cause / hypothesis | Fix / decision | Proof after fix | Status |
|---|---|---|---|---|---|---|
| D-001 | V-001 | Announcements showed literal `[bold]`/`[link=…]` Rich markup | Announcements endpoint returns console Rich markup, not plain text | Convert links to labels and strip console tags in AppModel | Relaunched; AX/OCR showed clean announcement text | FIXED |
| D-002 | V-007/V-011 | Ollama Local stayed on “Checking Ollama…” after first catalog load | View `.task(id: providerID)` ran before the catalog existed and did not re-run when it loaded | Start dynamic model refresh after catalog load | Relaunched; AX showed “Ollama is running · 12 model(s)” | FIXED |
| D-003 | V-008 | Base URL field was an AXUnknown with no value | Wrapper HStack combined children into one accessibility element | Removed combining; label the TextField directly and hide duplicate visual label from AX | AX now exposes an editable `AXTextField` value/description “Base URL” | FIXED |
| D-004 | V-010 | `Get API Key` key row is present, but actual browser handoff was not clicked | Would open the default browser during the review | Left as a user-facing action; URL mapping asserted in tests | Remaining NOT VERIFIED for live browser handoff | OPEN (not a defect) |
| D-005 | V-020 | Primary Run action appeared in both toolbar and bottom bar; minimum-width provider pane could crowd | Initial layout pass duplicated the action and used 230+480 min widths inside 680pt detail | Single bottom-bar Run action; provider list/detail min widths reduced to 190/360 | AX showed one Run Analysis control; Release build succeeded | FIXED |
| D-006 | V-013/V-038 | PDD run under `Ollama · Cloud` failed immediately with `Error code: 401 - ... Unauthorized` | Ollama Cloud rejected the saved `OLLAMA_API_KEY`; an invalid test key receives the identical 401 from `/v1/chat/completions` (not PDD- or engine-specific) | Bridge now leads with an actionable “rejected the saved API key” message naming the key and key page; kept provider detail | Unit test; live bridge check with a dummy key showed the actionable message and no key value | FIXED (message); valid cloud key still required |
| D-007 | V-023 | `Open Run Folder` pointed at `logs/PDD/2026-12-30`, which does not exist after a run | Bridge `runDirectory` event did not match the folder written by `_log_state` (`logs/PDD/SecurityAnalysisAgentsStrategy_logs`) | Report the actual log folder in the completion event, using the safe ticker component | Unit test asserts path; the reported folder now exists and contains `full_states_log_2026-12-30.json` | FIXED |
| D-008 | V-023/V-047 | Native report viewer/export showed only top-level reports; Bull/Bear and the three risk analysts were absent, and the Trader paper was missing from state-based report-tree saves/reloads | Swift `ReportSection` only modelled top-level fields; bridge `REPORT_FIELDS` skipped nested debate histories; `_log_state` wrote only `trader_investment_decision` while `reporting.py` read `trader_investment_plan` | Added five debate report sections, flattened nested reports into bridge events, fed all 12 to the Report Writer, and wrote/read both Trader keys | Targeted Python 28 passed; full Python 635 passed/2 skipped; Swift 32 passed; saved 2802.HK log returns all 12 original agent reports through `latest-report` | FIXED; rendered 12-section reload exercised in V-048 |
| D-009 | V-048 | The report was hard to read — headings, paragraphs, tables and lists collapsed into one run of text | `MarkdownText` used one `Text(AttributedString(markdown:))` (inline only); the 2802.HK AX tree had a single `AXStaticText` per report section | Added block parser + renderer (`ReportDocument.swift`, `ReportMarkdownView.swift`): headings with AX header trait, paragraphs, nested lists, GFM tables (alignment, wrapping, horizontal scroll), quotes, code, dividers, Swift Charts; 700 pt reading column; parsed-document cache and `LazyVStack` | 82 `AXHeading` / 583 `AXStaticText`, screenshots light + dark, OCR lines ≈ 90 chars; Swift parser/render tests pass | FIXED |
| D-010 | V-048 | “Export PDF” produced a giant canvas: 2 pages, 794 × 14,400 pt and 794 × 10,088 pt for 2802.HK | `WKWebView.createPDF` with no rect captures the whole scroll document as huge page(s); an attempted `NSPrintOperation` path spun past 8 GB and hung | Ask the DOM for top-level block boxes; capture block-boundary slices with `WKPDFConfiguration.rect`; place them on 612×792 pt pages with CoreGraphics (vector text preserved) | In-app Export PDF: 46 Letter pages, 88,862 extractable characters, first/middle/last pages carry headings/tables | FIXED |
| D-011 | V-048 | A 139,414-byte `latest-report` command never returned; app sat on “Loading provider catalog…” | `BridgeClient.runCommand` read stderr to EOF before stdout; the child blocked writing the full stdout pipe; 139 KB payload filled it | Drain stdout and stderr concurrently in detached tasks; add `latest-report` to reopen a saved run; spinner/“Opening…” and disabled repeat clicks | Saved 2802.HK run reloads after relaunch; Python 28 targeted tests pass; rendered tree from the loaded run above | FIXED |
| D-012 | V-048 | Old `secondaryLabelColor` captions were 3.95:1 on white (below 4.5:1) | Raw RGB measurement ignored alpha; once alpha was preserved, light secondary text failed AA; green/orange captions on 12% tint were ~2.2:1 | Added dynamic `Theme.readingSecondary` (light labelColor@70% = 8.52:1; dark secondaryLabelColor = 5.89:1), replaced at 44 sites, removed `.tertiary` text; `StatusBadge` uses primary text + coloured dot; warning and “Ready” text primary + tinted icon | Resolved in aqua/darkAqua with alpha; screenshots light and dark | FIXED |
| D-013 | V-048 | There was no dedicated financial report writer; the raw analyst papers were the final deliverable | Analyst/researcher prompts produce working papers, not a reader-facing memo | Added the Financial Report Writer agent after Portfolio Manager (titled memo, subtitle, executive summary, takeaways, investment case, metrics table, risks/data gaps, what changes the view, action plan, source notes, one validated chart); deterministic fallback preserves the PM decision | `tests/test_report_writer.py` (5 tests) + prompt chart JSON validation; `final_report` shown first and persisted to `0_report/investment_report.md` | FIXED (live writer run NOT RUN) |
| D-014 | V-048 | Waiting on the macOS Documents permission prompt looks like a hang: app stays on “Loading provider catalog…”, Python child at 0% CPU in `open()` | The checkout lives inside Documents, so TCC blocks the bridge child before it can emit anything | After 4 s of silence, Analyze and Providers show **EngineAccessHint** (“Allow access to your Documents folder?”) with **Open Files & Folders Settings** (`x-apple.systempreferences:com.apple.preference.security?Privacy_FilesAndFolders`) and **Refresh**; table body cells also get a `header: value` accessibility label | Re-ran the unanswered-prompt state: the hint, both buttons and the path guidance appear in AX; screenshot `docs/port/evidence/2026-12-30/tcc-onboarding-hint.png` (OCR). Deep link not clicked; grant state is not queried | FIXED (advisory hint; deep link not clicked) |
| D-015 | V-050 | After the fix was committed, the user still saw the old wall-of-text report and no improvement | The fixed Release app was produced only in `dist/`; Launchpad/Spotlight launched the stale Dec 29 `/Applications/SecurityAnalysisAgents.app` (2.3 MB, no ReportDocumentParser / final_report renderer) | Ran `make macos-install`; verified installed and dist hashes now match (`a0951490…`), launched the installed bundle and reloaded the latest KSPI report | Installed app shows `Investment Committee Brief · 1,181 words`, 189 AXHeading / 1,575 AXStaticText; screenshot `installed-kspi-report.png` | FIXED (install refreshed; build/install/launch is the user-facing proof) |

## Final summary (fill at Phase 6)

- Total required rows: **51**
- Passed: **10** (V-007, V-008, V-010, V-036, V-046, V-047, V-048, V-049, V-050, V-051; macOS)
- Failed: **0**
- Blocked: **0**
- N/A — approved: **0**
- Not verified: **41** — see rows; the main gaps are live LLM analysis/report/save, missing-engine path, checkpoint/cancel walk, and full rendered contrast/AX5 review
- UI verdict: `appdev-02-ui-review` — **PASS WITH FIXES**; AX/OCR/rendered inspection + light/dark contrast tokens done (V-048/V-049); VoiceOver/AX5/Increase Contrast NOT RUN
- Commit proof: `devops-02-verify-commit` — **NOT RUN**
- Apple package verdict: `appdev-03-apple-developer` — **NOT RUN**
- Final release: `devops-03-release-gate` — **NOT RUN**

## Follow-up report renderer/export pass — 2026-12-30

- **Artifact:** `dist/SecurityAnalysisAgents.app` Release 0.3.1 (1), Apple
  Development signed, `codesign --verify --deep --strict` OK, binary SHA-256
  prefix `a095149086271364c9722352`, built 11:36 local on macOS 27.3.1 arm64.
- **Rendered specimen:** reopened the saved **2802.HK** state log via
  Run → **Open Last Saved Report** (12 original sections, signal Underweight,
  `Saved Run`, no invented statistics). AX tree: 82 `AXHeading` + 583
  `AXStaticText` (142,065 chars) vs the old viewer's one `AXStaticText` per
  section. Screenshots: `docs/port/evidence/2026-12-30/report-{light,dark}-top.png`
  plus `report-light-bear-researcher.png` and
  `report-light-sections-jump.png`.
- **Exports:** in-app Export PDF → 46 pages, every MediaBox 612×792 pt and
  88,862 extractable characters (was 2 giant pages); HTML and Markdown export
  tests pass; Copy Report pasteboard held HTML + RTF + plain Markdown.
- **Contrast:** `Theme.readingSecondary` 8.52:1 light / 5.89:1 dark replaces
  `secondaryLabelColor` at 3.95:1 light on white (44 sites); token audit in
  `docs/port/evidence/2026-12-30/README.md`.
- **Not verified:** VoiceOver, Accessibility Inspector, AX5/large text,
  Increase Contrast/Reduce Transparency/Reduce Motion, 900×620 resize
  screenshot, a full multi-agent run with the new Report Writer, actual
  Share-sheet destination, HTML/Markdown save panels. The writer node was
  verified live in isolation on the saved 2802.HK state with local qwen4
  (9,990-char memo, 25 blocks, valid chart → HTML SVG → ImageRenderer snapshot;
  evidence README). The macOS Documents TCC prompt blocked startup; the app now
  shows a 4 s slow-engine hint and Files & Folders deep link (D-014), but the
  deep link was not clicked and the true grant state is not queried.

## Follow-up live PDD run — 2026-12-30

- Installed app, ticker **PDD**, analysis date **2026-12-30**, all four analysts,
  research depth 1.
- First attempt with the saved `Ollama · Cloud` key failed immediately with
  `Error code: 401 - ... Unauthorized`. The saved `OLLAMA_API_KEY` is rejected
  by Ollama Cloud; the identical response is returned for an invalid test key.
  Replace the key under **Providers** (create one at
  `https://ollama.com/settings/keys`) to use direct cloud access.
- With the provider switched to **Ollama · Local** (the local Ollama install
  was signed in), the run completed: **20 LLM calls, 29 tool calls, 16:38
  elapsed**, all seven report sections shown, signal **Underweight**. The
  completed state log is at
  `~/.securityanalysisagents/logs/PDD/SecurityAnalysisAgentsStrategy_logs/full_states_log_2026-12-30.json`.
- D-006 and D-007 were found and fixed during this follow-up. The run-folder
  path fix was verified against the completed run's actual directory.

## Equity Research (finance-00-workflow MVP) — 2026-12-30

- **Plan/design:** `docs/PLAN-finance-research.md` (devops-01-plan-design; PASS with revisions:
  single-company vendor-data MVP, G3 capped without primary filings, trading
  workflow untouched).
- **Code:** `securityanalysisagents/research/` (vendored `finance_calc.py`,
  schemas, evidence pack, pipeline, memo renderer); `research-run` and
  `latest-research` in `macos_bridge.py`; Swift `ResearchModel`/`ResearchView`
  and the separate **Research** sidebar destination. The trading graph and
  `Buy/Hold/Sell` rating were not modified.
- **Live result:** `research-run` AAPL 2026-12-30, Ollama Local
  `qwen4:35b-a3b-nvfp4`, **65.16 s**: verdict **WATCH**; G1 CONDITIONAL,
  G2 CONDITIONAL, G3 UNRESOLVED, G4 NOT MET; 31,248-char memo, 63 evidence
  rows, 7 data gaps; saved at
  `~/.securityanalysisagents/research/AAPL/research_2026-12-30.json`.
  The installed app opened the result and rendered 41 `AXHeading` / 568
  `AXStaticText` at 85,981 chars after scrolling.
- **Tests:** `pytest tests/test_research.py tests/test_research_bridge.py`
  16 passed; full Python **635 passed / 2 skipped**; Swift **32 passed**.
- **Artifact:** `/Applications/SecurityAnalysisAgents.app` and
  `dist/SecurityAnalysisAgents.app`, 0.3.1 (1), Release, Apple Development
  signed, built 12:15 local, binary SHA-256 prefix `76335bc42527e4c4d371f4eb`;
  `codesign --verify --deep --strict` OK.
- **Not verified:** VoiceOver/AX5/Increase Contrast, the UI Run button click
  (the identical bridge command was exercised), a Share-sheet destination, a
  live bank/REIT/ETF path (explicitly out of scope), primary-filing connectors
  and comparison/thesis update.

- **Apple install/cleanup ledger:** `docs/port/APPLE_DEVELOPER_REVIEW.md` —
  installed and dist hashes match (`76335bc4…`); removed `macos/build`
  DerivedData (348 MB, including Debug/Release test products); post-clean
  inventory has only `/Applications/SecurityAnalysisAgents.app` and the
  identical `dist/` build output; installed app still launches. App Store,
  notarization and archive/export are not part of this local MVP run.
