# UI review — SecurityAnalysisAgents macOS app (interim)

**Status: PASS WITH FIXES** — interim rendered/AX/OCR review; not a final `appdev-02-ui-review` verdict because the reviewing model has no image input, so visual contrast, light/dark screenshots, AX5/Dynamic Type, and VoiceOver were not fully exercised.

## Reviewed artifact

- **Path:** `dist/SecurityAnalysisAgents.app`
- **Bundle id:** `com.simgsr.SecurityAnalysisAgents`
- **Version/build:** 0.3.1 (1), Release configuration
- **Signing:** Apple Development signed; `codesign --verify --deep --strict` OK
- **Target:** macOS 14.0+, reviewed on macOS 27.3.1 arm64, window 1180×820 (minimum declared 900×620)
- **Evidence root:** `docs/port/evidence/2026-12-29/`
- **Visible build:** app window titles **New Analysis**, **Providers & Keys**, and **Run**; engine status showed `Engine ready, SecurityAnalysisAgents`; sidebar showed Python Engine ready.

## Evidence ledger

| Claim | Evidence |
|---|---|
| Artifact reviewed | Release app built by `make macos-app`; `codesign --verify --deep --strict` OK; Info.plist id/version/minimum OS/AppIcon verified |
| Visible build | App launched with window titles matching the views; engine-ready status in AX tree; `--help` not applicable (native app) |
| Analyze screen | `analyze-ollama-cloud-iteration.png` + OCR; final Release AX tree showed Analysis form, provider picker Google Gemini, API-key-required validation, single bottom-bar Run Analysis |
| Providers & Keys | `providers-ollama-cloud.png` + OCR; final AX showed Local/Cloud/Custom provider groups, Ollama Local running with 12 models, Ollama Cloud and Google Gemini key rows, **Get API Key** buttons with official URLs, models, and thinking controls |
| API key CRUD | AX walk on Ollama Cloud: empty SecureField had disabled Save; typing a dummy key enabled Save; saving showed “Saved in Keychain”; Remove Key opened an alert naming the key; removing showed “Removed from Keychain”; state returned to Required |
| Missing-key validation | AX: Google Gemini without key showed `Required`, “API key required”, and disabled Run Analysis |
| Run empty state | AX: “No analysis yet”, guidance, and Go to Analyze button |
| Icon/bundle | AppIcon compiled to `Assets.car`/`AppIcon.icns`; Info.plist id/version/minimum OS/AppIcon and `NSDocumentsFolderUsageDescription` present |
| TCC Documents prompt | Captured `analyze-google-gemini-documents-permission-prompt.png` when the checkout was inside the user's Documents folder; app now includes a purpose string and README explains **Allow**. The prompt was not answered by the review agent. |
| Screenshot limitation | CUA screenshot preview failed (`MODEL_DOES_NOT_SUPPORT_IMAGES`); evidence PNGs were captured with macOS `screencapture` and read with Vision OCR + accessibility trees. No human-style visual pass was claimed. |

## Findings found and fixed during the walk

1. **Raw Rich markup in announcements** — `announcements` strings contain `[bold]`, `[link=…]`, `[/link]`; Text rendered the literals. Fixed by converting links to labels and stripping console tags in `AppModel.nativeAnnouncement`. Verified by relaunch/AX/OCR.
2. **Ollama Local status stuck at “Checking Ollama…”** — dynamic model refresh ran before the provider catalog loaded. Fixed by starting the refresh after catalog load. Verified by relaunch showing `Ollama is running · 12 model(s)`.
3. **Base URL field lost from AX** — combining children in `ProviderFieldsEditor` turned the editable TextField into an `AXUnknown`. Fixed by labeling the field directly and hiding the duplicate visual label from AX. Verified: editable `AXTextField` value `http://localhost:11434/v1`, description `Base URL`.
4. **Duplicate primary action** — Run Analysis existed in both the toolbar and the bottom of the form. Removed the toolbar copy and kept one always-visible bottom-bar Run Analysis. Verified: one Run Analysis control in final AX tree.
5. **Minimum-width provider layout** — reduced provider-list/detail minimum widths so the inner split fits the 900pt window minimum.
6. **Documents-folder purpose string** — added `NSDocumentsFolderUsageDescription`, `NSDesktopFolderUsageDescription`, and `NSDownloadsFolderUsageDescription` so the macOS permission prompt explains why the app needs the checkout folder.

## Not verified / remaining gaps

- Live multi-agent analysis, report viewer with real content, Save Report round-trip, stats, checkpoint resume/cancel/retry, and `.env` precedence were not exercised (would require paid LLM calls and/or a full run).
- Light/dark screenshots, measured WCAG contrast, Increase Contrast/Reduce Transparency, AX5/large text, VoiceOver walk, and a resized-window screenshot were not completed.
- The **Get API Key** button and URL mapping were verified in AX/catalog tests, but the actual browser handoff was not clicked.
- Minimum 900×620 window was reviewed from layout code/AX, not via a resized screenshot.
- A final release needs the full `appdev-02-ui-review` verdict and `appdev-03-apple-developer` / `devops-03-release-gate` checks.

## Verdict

**PASS WITH FIXES (interim)** — no known open blocker in the screens exercised; six issues found during the walk were fixed and re-observed. The live-analysis/report workflow and full rendered visual matrix remain **not verified**, so this is not a release-gate UI verdict.
