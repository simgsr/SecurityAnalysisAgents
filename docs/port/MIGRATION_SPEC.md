# MIGRATION_SPEC.md — SecurityAnalysisAgents CLI → native macOS app

## 1. Goal, scope, constraints

- **Goal:** Add a native macOS SwiftUI app for the existing SecurityAnalysisAgents behavior, with local/cloud Ollama, Google Gemini, every existing provider, Keychain-backed key management and “Get API Key” buttons, without rewriting the Python analysis engine.
- **In scope:** `FEATURE_PARITY.md` F-001–F-036; macOS 14.0+; native SwiftUI app; Python bridge; provider catalog including new `ollama_cloud`; Keychain; app bundle and packaging; tests and UI proof.
- **Out of scope:** iOS/iPadOS target (macOS-only user request 2026-12-29); a full Swift rewrite of the agent graph/dataflows; terminal-only mechanics (CLI remains); paid live API calls in automated tests; App Store/notarization release (later `appdev-03-apple-developer` and `devops-03-release-gate`).
- **Constraints:**
  - Source of truth is the existing Python CLI and its tests; existing Python package/CLI behavior must remain green.
  - User chose `/Users/simgsr/Documents/git_project/rs-skills/appdev-01-apple-port`; follow its Phase 1 gate: artifacts must be confirmed before implementation.
  - No new provider-specific secrets in source, logs, request JSON, or UserDefaults.
  - The app remains usable while a provider or Ollama is offline; cloud providers do not require a local daemon.
- **Open decisions:** Q-01–Q-04 in `FEATURE_PARITY.md` must be resolved at the Phase 1 confirmation. Defaults in this spec assume the proposed answers.

## 2. Architecture decision

| Option | Verdict (chosen / rejected) | Why | Evidence / spike |
|---|---|---|---|
| Native SwiftUI macOS app + Python engine as a child process | **Chosen** | Preserves the entire LangGraph/dataflow engine and existing CLI/tests; native window/menus/Keychain remain SwiftUI; matches the reference app's Python-backend pattern | Reference `bbtc_sermon` launches its Python backend from the app (`BackendManager.swift:151-240`); existing CLI baseline 592 tests pass |
| Shared Swift module + Mac/iOS app targets | Rejected for this port | macOS-only was requested; no iOS target is approved | User request 2026-12-29; F-header note |
| Mac Catalyst | Rejected | Source is not a UIKit/iPad app and has no Mac UI to port; a native SwiftUI shell is more appropriate | No existing Xcode target in this checkout |
| Full Swift rewrite of agents/dataflows/providers | Rejected for this port | 78 Python modules, hundreds of tests, provider-specific wire formats; high feature-drift risk and huge schedule | `git ls-files` shows the Python package/tests; baseline tests |
| Electron/Python GUI/Tauri web UI | Rejected | User explicitly requested a macOS app; native SwiftUI gives Keychain/menu/bundle integration and matches reference | Reference app is SwiftUI |

## 3. Target and module graph

| Target / module | Platform(s) | Responsibility | Depends on | Build/test command |
|---|---|---|---|---|
| `securityanalysisagents/provider_catalog.py` (new Python module) | macOS (engine) | Single source of provider metadata: IDs, display names, env-key names, key URLs, base URLs, model options, regions, config fields; includes `ollama_cloud` | stdlib only | `make test` |
| `securityanalysisagents/macos_bridge.py` (new Python module) | macOS (engine) | Headless JSON interface: `providers` (catalog + live local Ollama availability) and `run` (request JSON → NDJSON progress/report/result events); model pull/clear-checkpoint actions | provider catalog, `trading_graph`, `default_config`, `checkpointer`, `reporting`, `llm_clients` | `make test` + bridge unit tests |
| `cli/utils.py`, `cli/main.py` (small refactor) | macOS (engine) | Consume the shared provider catalog; add Ollama Cloud to CLI provider menu; no user-visible CLI regressions | provider catalog | existing 592+ tests |
| `macos/SecurityAnalysisAgents` (XcodeGen app target) | macOS 14+ | Native SwiftUI app shell, analysis form, provider/key settings, run progress, report viewer, save panel, menus, app lifecycle | SwiftUI/AppKit/Security; local `SecurityAnalysisAgentsCore` sources | `xcodegen generate`; `xcodebuild ... build` |
| `macos/SecurityAnalysisAgentsCore` (plain Swift sources in same app target or local Swift package) | macOS 14+ | Codable provider/analysis models, KeychainStore, EngineLocator, BridgeClient, SettingsStore, event decoder; no UI dependencies | Foundation, Security | `xcodebuild ... test` |
| `macos/SecurityAnalysisAgentsTests` | macOS 14+ | Unit tests for provider catalog decoding, keychain abstraction, bridge event decoding, URL mapping, config/precedence logic | app/core module | `xcodebuild ... test` |
| `macos/SecurityAnalysisAgentsUITests` | macOS 14+ | Launch, provider/key row, analysis form validation, cancel/retry, save report, relaunch persistence; mock bridge fixture | app target | `xcodebuild ... test` (where environment allows) |
| `macos/project.yml` + generated `.xcodeproj` | macOS | Canonical XcodeGen project and schemes | XcodeGen 2.49.1 | `xcodegen generate` |
| `scripts/build_macos_app.sh` (new) | macOS | Build `dist/SecurityAnalysisAgents.app`, copy Info.plist/resources, ad-hoc sign for local proof | xcodebuild/codesign | `make macos-app` |

- **Bundle identifier:** `com.simgsr.SecurityAnalysisAgents` (new; no existing Mac bundle ID to preserve).
- **Signing:** local ad-hoc signing for proof; no developer team assumed. App is **not sandboxed** because it must spawn the repo's `.venv/bin/python` and access the checkout; document this in README. Do not add App Sandbox entitlements without a separate design.
- **Entitlements:** no Keychain access group needed when not sandboxed; Keychain generic-password items service `com.simgsr.SecurityAnalysisAgents`; no App Groups, iCloud, or network extension.
- **Canonical project tool:** XcodeGen `macos/project.yml`; generated `macos/SecurityAnalysisAgents.xcodeproj` checked in or generated deterministically; schemes `SecurityAnalysisAgents` and `SecurityAnalysisAgentsTests`.
- **Python-only boundary rule:** Swift never imports Python or embeds an interpreter; all engine interaction is via `BridgeClient` JSON Lines. Swift models must not depend on AppKit for testability; SwiftUI views may import SwiftUI/AppKit.

## 4. Shared boundary and platform services

| Capability | Shared module owns | Mac adapter | iOS adapter | Notes |
|---|---|---|---|---|
| Models / validation | Python `provider_catalog` (providers, models, env mapping); Swift Codable `ProviderInfo`/`AnalysisRequest` | Swift form validates ticker/date/URLs; Python bridge validates provider/model/config | N/A — macOS-only | JSON contract versioned (`schemaVersion: 1`) |
| Persistence / migration | Python owns existing `~/.securityanalysisagents` memory/checkpoints/logs; Swift `SettingsStore` uses UserDefaults for UI defaults | `UserDefaults.standard` | N/A | Existing Python data paths and formats unchanged |
| File import/export (report save) | Python `write_report_tree` unchanged | Swift `NSSavePanel` selects destination, bridge writes tree | N/A | No new report format |
| Network / LLM service | Python `llm_clients` + LangGraph; Swift never calls provider endpoints | Swift only opens provider key URLs with `NSWorkspace.open` | N/A | Cloud Ollama uses Python `OpenAIClient` + `OLLAMA_API_KEY` |
| Background work | Swift `BridgeClient` manages child process + cancellation; Python graph streams events | `Process` + pipes + task cancellation | N/A | Stop sends terminate, escalates after grace; no zombie process |
| Keychain / secrets | Python reads env only; Swift owns UI/Keychain | `Security` framework via `KeychainStore` | N/A | Keys passed to child process env; never in JSON/logs/UserDefaults |
| Ollama local discovery | Python bridge lists `/v1/models`; Swift can show status from bridge event | `OllamaLocal` UI via bridge; open Ollama app via NSWorkspace | N/A | No Swift network call needed; status is an engine event |

## 5. Data, identity, and migration

- **Existing Python state (unchanged):**
  - `~/.securityanalysisagents/logs/` — run logs/reports; `~/.securityanalysisagents/cache/checkpoints/` — SQLite checkpoints; `~/.securityanalysisagents/memory/trading_memory.md` — decision log. Defaults in `default_config.py:72-75`.
  - App sends the same ticker/date/provider/model/rounds/analyst/output-language/checkpoint fields; engine writes exactly as CLI does. No migration, no data deletion.
  - Clear Checkpoints calls existing `clear_all_checkpoints`; confirmation dialog is required before destructive action.
- **New app settings:** `UserDefaults` keys under `com.simgsr.SecurityAnalysisAgents` for provider/model/default language/depth/analysts/checkpoint/reasoning/base URLs; no secrets. Settings can be reset to defaults.
- **API keys:** Keychain generic password, service `com.simgsr.SecurityAnalysisAgents`, account = env-var name (e.g. `GOOGLE_API_KEY`, `OLLAMA_API_KEY`, `OPENAI_API_KEY`). If no Keychain entry, app leaves env unchanged so `.env`/process env fallback applies. Removing a Keychain entry does not edit `.env`. `.env` is not rewritten by the app.
- **Engine discovery:** `SECURITYANALYSISAGENTS_ENGINE_ROOT` env override → saved UserDefaults engine path → walk up from the app bundle looking for `pyproject.toml` and `.venv/bin/python` → show guidance if none. The reference app uses the same repo-`.venv` pattern (`bbtc_sermon/.../BackendManager.swift:151-155,346-369`).
- **Bridge contract:** request JSON on stdin (no secrets; `apiKeyEnv` names only), NDJSON events on stdout, diagnostics on stderr; `schemaVersion: 1`. Keys are set in the child environment from Keychain. The app never parses Python logs for secrets.
- **Rollback:** remove `macos/`, `scripts/build_macos_app.sh`, bridge/catalog files, and revert Python catalog refactor; no existing user data is touched, so rollback is a source revert. `dist/SecurityAnalysisAgents.app` is generated and ignored.

## 6. UI divergence map

| Screen/flow (F-xx) | Shared view? | Mac treatment | iOS/iPadOS treatment | Reason |
|---|---|---|---|---|
| Analysis form (F-002–F-019, F-031) | No (macOS only) | Native SwiftUI `Form`/`NavigationSplitView` with sidebar **Analyze**, **Providers**, **Run**; inline validation, provider-specific fields, key row in provider settings | N/A | Desktop workflow; keyboard/pointer/menus; macOS 14+ |
| Provider & Keys settings (F-007–F-018, F-035) | No | Provider picker + model pickers + key row modeled on the reference: SecureField, Paste, Save key, Get API Key, Remove key; advanced provider disclosure | N/A | Keychain + reference pattern; official key URLs |
| Run / progress (F-020–F-022, F-028) | No | Sidebar/list of agents, live messages/tool calls, progress header with Stop; native error/empty/offline states | N/A | Long-running task; native cancellation |
| Report viewer / save (F-023, F-024) | No | Scrollable Markdown sections, Save Report (⌘S) with `NSSavePanel`, path confirmation | N/A | Desktop report workflow |
| Launch / announcements (F-001, F-029) | No | Launch sheet/banner; fallback; attention acknowledgment modal | N/A | Native app shell |
| Settings / checkpoints (F-019, F-026, F-031, F-033) | No | Standard Settings scene (⌘,), confirmation dialogs, Clear Checkpoints | N/A | macOS conventions |
| Python engine status (F-032) | No | Engine section in Settings with status, path, Choose Folder, Refresh, `make install` guidance | N/A | Repo-backed engine lifecycle; reference pattern |

**HIG decisions:** primary action is a single prominent Run Analysis button in the form/toolbar; provider/key settings are a separate sidebar destination; destructive clear/remove actions require confirmation; menus expose Run, Stop, Save, Settings; controls use system semantic colors and native focus/keyboard order; no hover-only functionality; light/dark are first-class; accessible labels and hints on every custom control.

## 7. Phase plan and exit criteria

| Phase | Scope | Files/modules | Exit command / evidence | Revert plan |
|---|---|---|---|---|
| 2 Scaffold | Add provider catalog + `ollama_cloud` + bridge skeleton; SwiftUI app shell + XcodeGen project + tests skeleton | `securityanalysisagents/provider_catalog.py`, `macos_bridge.py`, `macos/project.yml`, app sources | CLI tests still pass; `xcodegen generate`; `xcodebuild ... build`; `xcodebuild ... test` basic scaffold | revert new files/directories |
| 3 Shared logic | Provider/model catalog JSON, Keychain abstraction, EngineLocator, BridgeClient, settings persistence, Ollama Cloud client/tests; CLI catalog refactor | Python modules, Swift core files, unit tests | `make test`; `xcodebuild ... test`; bridge JSON fixture tests | revert files; CLI remains via old table |
| 4 Features | Analysis form, provider/key UI, run/progress/cancel/retry, report viewer/save, checkpoint controls, announcements/errors | SwiftUI views/services | each F row via V-001…V-036; UI/manual evidence under `docs/port/evidence/` | revert affected views/services; Python engine unchanged |
| 5 Polish | Accessibility, appearance, menu/shortcuts, long text, reduce transparency/motion; `appdev-02-ui-review` | SwiftUI views | `appdev-02-ui-review` PASS or PASS WITH FIXES | revert styling if behavior changes |
| 6 Release proof | Full matrix + clean build/test; package app; signing/cleanup; release gate | scripts, `dist/`, docs | `devops-02-verify-commit` (if commit requested) → `appdev-03-apple-developer` READY + cleanup → `devops-03-release-gate` READY | source revert; no user-data migration |

- **Riskiest first:** Phase 2/3 prove the Python bridge can start, stop, stream and be mocked before UI features are built. A failed bridge design changes the plan, not the release date.
- **Mac baseline gate:** after each phase, existing Python CLI tests (`make test`) and `make verify` remain green. No port step may weaken them.

## 8. Risks and open decisions

| Risk / question | Impact | Mitigation / experiment | Owner | Status |
|---|---|---|---|---|
| Q-02: repo `.venv` dependency vs standalone app | App cannot run without Python env; shipping requires extra setup | Repo-backed default; clear engine status/path picker; standalone runtime explicitly out of scope for this port | user | OPEN |
| Q-03: Keychain vs `.env` fallback | Users with existing `.env` keys may see confusing state | Keychain primary, env/.env fallback; UI shows “from Keychain” vs “from environment”; never auto-writes `.env` | user | OPEN |
| Ollama Cloud API compatibility/models | New provider could fail against real API | Use official OpenAI-compatible endpoint from reference (`https://ollama.com/v1`), official key URL, model IDs from reference; unit-test request shape; live call opt-in only | implementer | OPEN |
| Provider key URLs change | Get API Key buttons could open stale pages | Centralize URLs in Python catalog; unit-test exact values; manually open each in UI review; update as needed | implementer | OPEN |
| Real provider tests cost/network | Cannot run full analysis in CI | Mock bridge/LLM in unit/UI tests; live tests opt-in with explicit env flags; no paid calls in default suite | implementer | OPEN |
| macOS UI test automation environment | `xcodebuild test` / UI tests may need signing or a window server | Build app target with ad-hoc signing; run logic tests first; capture manual UI evidence with `appdev-02-ui-review`; record unavailable automation honestly | implementer | OPEN |
| Python subprocess lifetime/cleanup | Orphaned python process on quit | Parent termination handler, graceful SIGTERM then SIGKILL, app termination hook, tests; reference `BackendManager.swift` pattern | implementer | OPEN |
| Long-running analysis cancellation | Partial outputs misrepresented as complete | Bridge emits `cancelled`/`error` states; UI only shows complete after `complete` event; Stop/Retry tests | implementer | OPEN |
| `appdev-02` rendered verdict not yet run | Cannot mark parity rows PASS from build alone | After implementation, load `appdev-02-ui-review` and capture light/dark/AX/long-text evidence | implementer | OPEN |

## 9. Approval

- Port plan approved by: **user, 2026-12-29** — approved the proposed defaults (macOS 14+, macOS-only, repo-backed `.venv`, Keychain primary + env/.env fallback, `ollama_cloud`)
- UI verdict authority: `appdev-02-ui-review`
- Package/cleanup authority: `appdev-03-apple-developer`
- Commit/final release: `devops-02-verify-commit`, then `devops-03-release-gate`
- No implementation may start until Q-01–Q-04 are confirmed or accepted defaults are explicitly approved.

## 10. Implementation record (2026-12-29)

- Implemented the Python provider catalog and headless bridge at
  `securityanalysisagents/provider_catalog.py` and
  `securityanalysisagents/macos_bridge.py`; added `ollama_cloud` with
  `OLLAMA_API_KEY` and `https://ollama.com/v1`.
- Implemented the native SwiftUI app under `macos/` with XcodeGen
  `macos/project.yml`, Keychain key storage, provider/model settings,
  Ollama Local/Cloud, Google Gemini, all existing providers, analysis form,
  run/progress view, report view/save controls, checkpoint controls, menus,
  and Get API Key buttons.
- Build tooling: `scripts/build_macos_app.sh` builds
  `dist/SecurityAnalysisAgents.app`; `make macos-app`, `make macos-run`, and
  `make macos-test` are documented in README.
- Verified commands (2026-12-29, macOS 27.3.1 arm64, Xcode 27.3):
  - `make test` → **605 passed, 2 skipped** (18 warnings)
  - `make macos-test` → **11 tests, 0 failures**
  - `make macos-app` → Release app built/signed; Info.plist bundle id
    `com.simgsr.SecurityAnalysisAgents`, version `0.3.1` (build 1), minimum
    macOS 14.0, AppIcon; `codesign --verify --deep --strict` OK
  - Rendered AX/OCR walk on the built app: Analyze form, Providers & Keys,
    Ollama Local running with live model count, Ollama Cloud and Google Gemini
    key rows, **Get API Key** buttons with official URLs, Keychain save/remove
    confirmation, and Run empty state. Screenshots/OCR are under
    `docs/port/evidence/2026-12-29/`.
- Ollama catalog follow-up (user request 2026-12-29): Local lists all installed
  non-cloud, tool-capable chat models from `ollama list` (8 on this host;
  `bge-m3` embedding and cloud proxies excluded). Ollama Cloud fetches the live
  tool-capable catalog from `https://ollama.com/api/tags` (28 models; `clef`
  decision-only models excluded) with a full offline fallback list. Verified
  through the installed app's model menus.
- Not verified / limitations: no live LLM analysis (paid provider calls were
  not made), no full report/save run, no full checkpoint/cancel walk; TCC
  Documents prompt was treated as a user permission decision and not answered;
  visual contrast/Dynamic Type/AX5 review was not completed with an
  image-capable model. These rows remain `NOT VERIFIED` in
  `VERIFICATION.md` rather than being counted as migrated.
