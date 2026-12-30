# UI review — SecurityAnalysisAgents macOS app

**Status: PASS WITH FIXES** — rendered + accessibility/OCR review of the
2026-12-30 Release build. No blocker was found in the screens exercised; the
items below are remaining gaps and are marked **not verified**, not passed.

## Reviewed artifact

- **Path:** `dist/SecurityAnalysisAgents.app` and the installed
  `/Applications/SecurityAnalysisAgents.app` (identical binary hash after
  `make macos-install`)
- **Bundle id:** `com.simgsr.SecurityAnalysisAgents`
- **Version/build:** 0.3.1 (1), Release configuration
- **Signing:** Apple Development signed; `codesign --verify --deep --strict` OK
- **Target:** macOS 14.0+, reviewed on macOS 27.3.1 arm64; 1180×820 window
  (minimum 900×620); system appearance dark, light checked with the app-local
  `SAA_AppearanceOverride` review default (removed afterwards)
- **Binary fingerprint:** `shasum -a 256 …/Contents/MacOS/SecurityAnalysisAgents`
  starts `76335bc42527e4c4d371f4eb` (built 12:15 local; both paths match)
- **Visible build (installed copy, 12:15):** the app launched from
  `/Applications` with sidebar `Engine Ready, SecurityAnalysisAgents`. The new
  **Research** destination auto-loaded the saved AAPL 2026-12-30 result
  (**WATCH; G1/G2 CONDITIONAL, G3 UNRESOLVED, G4 NOT MET**) with the ticker
  field synced to AAPL and the 31,248-char memo rendered below
  (`research-aapl-*` screenshots). The earlier Run report build loaded the KSPI
  brief: 280,110-char AX tree, 189 `AXHeading`, 1,575 `AXStaticText`
  (`installed-kspi-report.png`) using the same block renderer. The Dec 29
  `/Applications` copy was stale and had no renderer — finding 12.
- **Evidence:** `docs/port/evidence/2026-12-29/` and
  `docs/port/evidence/2026-12-30/`

## Second-pass rendered evidence (2026-12-30)

| Claim | Evidence |
|---|---|
| Report was a wall of text (before) | The old `MarkdownText` used one `Text(AttributedString(markdown:))` per section: the 2802.HK AX tree was 59,747 characters with one `AXStaticText` carrying an entire report section and no report `AXHeading`s; the OCR screenshot showed headings run into prose |
| Report is a document (after) | Same saved 2802.HK run: 142,065-char AX tree, **82 `AXHeading`** nodes (Workspace + Python Engine chrome included), **583 `AXStaticText`** nodes; e.g. `The valuation is the part that should get you excited`, `Measure`, `Verified value`, `Read` are `AXHeading`s; table cells are individual text nodes; paragraph OCR lines wrap at ~90 characters |
| Light readable | `report-light-top.png` — white/`#f3f2f2` surfaces; label 14.94:1, reading-secondary 8.52:1 on cards |
| Dark readable | `report-dark-top.png` — `#1e1e1e`/`#232222` surfaces; label 12.23:1, reading-secondary 5.89:1 on cards |
| Contrast token audit | Resolved with `NSAppearance.performAsCurrentDrawingAppearance` in aqua/darkAqua, alpha preserved: old `secondaryLabelColor` **3.95:1** on white (fails AA at caption size) vs new `Theme.readingSecondary` **8.52:1** light / **5.89:1** dark. 44 text sites now use the token; `.tertiary` removed from user-readable text. System green/orange captions on tint were 2.22/2.31:1 — `StatusBadge` now uses primary text + coloured dot; validation text primary + tinted icon |
| Reading measure | Run column capped at 700 pt (`RunView.swift`, `.frame(maxWidth: 700)`) centred inside a 960 pt detail area, card inset 26 pt → prose ≈ 650 pt, ~90 chars per OCR line. Headings use title2/title3/headline hierarchy, paragraph line-spacing 4 |
| Tables / lists | GFM tables render as a `Grid` with header weight, `---:` trailing alignment, 280 pt max cell wrap, alternating rows, horizontal scroll inside the table card; nested bullets indent at level; ordered markers keep their numbers; table header cells are `AXHeading`s (e.g. `Measure`, `Verified value`, `Read`) |
| Charts | `chart` fence decodes to `ReportChart` (bar/line, title, subtitle, unit, 2–7 labels, finite paired values, caption); `Charts` renders native bars/lines with an `accessibilitySummary`; malformed JSON falls back to a readable code block (Swift tests) |
| Export parity | In-app Export PDF → `saa-export-test-v2-20261230.pdf`: **46 letter pages, every MediaBox 612 × 792 pt**, 88,862 extractable characters, headings/tables present from first/middle/last pages. Before the fix it was 2 pages of 794 × 14,400 pt and 794 × 10,088 pt. HTML export keeps `<h3>`/`<h4>`, `<table>`, `<strong>`, `<svg>`; Markdown keeps the chart fence (Swift tests) |
| Rich-text copy | `NSPasteboard` after Analysis → Copy Report contained `public.html` (83,085 B), `public.rtf` (196,367 B) and plain Markdown (58,910 B); HTML starts with `<!doctype html>` and the plain text has the `|` tables and the section header — not plain-text-only |
| Saved-report reload | Relaunch → Run → Open Last Saved Report → 12 sections, signal `Underweight`, `Saved Run` note, no fabricated LLM/token stats. Loading a 139,414-byte payload now completes; the loader shows “Opening…” and disables repeat clicks |
| Export feedback | After Save-panel Export the Run banner read `Exported PDF to …/saa-export-test-v2-20261230.pdf`; while working it shows `Preparing PDF export…`. Toolbar menu has `Share Report…`, `Copy Report`, `Copy Report as Markdown`, `Export PDF/HTML/Markdown…`, `Save Full Report Tree…`; Analysis menu exposes Copy/Share/Export too |
| Sections navigation | Toolbar `Sections` menu was opened and arrow-key selection jumped from the top of the report to Neutral Risk Analyst (OCR `report-light-sections-jump.png`); menu items exist in the expanded AX menu tree |
| Empty/loading/error | Run empty state: title, guidance, Go to Analyze, Open Last Saved Report; spinner/“Opening…” while loading; saved-run feedback banner; export failure/feedback uses the same banner. Validation text is primary colour with an orange warning symbol (no colour-only state) |
| Icon-only controls | Progress section icons have `.help` + `.accessibilityLabel` (“… ready/pending”); toolbar menus have Labels + help; `Sections` and `Share & Export` are named `AXMenuButton`s |
| All original agents | Bull/Bear + three risk analysts are now separate readable sections (12 saved reports; 13 with the writer memo); Swift/Python tests cover ordering and the old Trader key alias |
| Permission prompt | A macOS “SecurityAnalysisAgents would like to access files in your Documents folder” prompt was present (the checkout lives inside Documents). With it unanswered the Python child sat blocked in `open()` and the app showed “Loading provider catalog…”. After 4 s the app now shows “Allow access to your Documents folder?” with `Open Files & Folders Settings` (`x-apple.systempreferences:com.apple.preference.security?Privacy_FilesAndFolders`) and `Refresh` — screenshot `tcc-onboarding-hint.png`; both buttons in AX. The reviewer did not answer the OS prompt (the user had allowed it earlier); the deep link was not clicked |
| Artifact identity | Release app built by `make macos-app`, codesign verified, Info.plist id 0.3.1 (1), minimum OS 14.0; visible Run state matched this build |
| Installed copy | `/Applications/SecurityAnalysisAgents.app` replaced by `make macos-install` (11:36, hash `a0951490…`); launched, engine ready, KSPI report loaded as block document — `installed-kspi-report.png` / `.ocr.txt` |
| Automated checks | Swift 32 tests pass (parser blocks, cache identity, chart decode/fallback, HTML/PDF export, 612×792 geometry, clipboard path, protected-folder classification, Research model decoding); Python 635 passed / 2 skipped; 28 targeted writer/bridge/reporting tests and 16 Research tests pass |

## Equity Research workspace (finance-00-workflow MVP, 12:15 build)

| Claim | Evidence |
|---|---|
| Destination and inputs | Sidebar **Research** opens the `Equity Research` window. Input card shows Ticker (shared `AppModel.ticker`), Evidence cut-off, Holding horizon (3/5/10 years), provider/model provenance (`Ollama · Cloud`, `Research model: deepseek-v4-pro:0813`) with a **Change** button, validation messages, and a pinned bottom bar. `research-aapl-light-top.png` / `.ocr.txt`. |
| Saved-result reload | On entering Research the saved AAPL 2026-12-30 result auto-loaded; the ticker field synced to `AAPL` and the result card shows `Apple Inc.`, `WATCH`, `AAPL · evidence cut-off 2026-12-30`, price date `2026-12-29`, `5 years`, `USD`. Dark: `research-aapl-dark-top.png`. Light: `research-aapl-light-top.png`. |
| Verdict and gates | Verdict badge is text + dot, not colour alone; explanation says `WATCH` means price/condition/material unknown blocks a positive conclusion. Gate cards show G1 `CONDITIONAL`, G2 `CONDITIONAL`, G3 `UNRESOLVED`, G4 `NOT MET` with evidence for, evidence against and falsifier in readable prose (`research-aapl-light-gates.png`). |
| Valuation | Valuation card shows current `343.40 USD`, base `185.15`, conservative `152.64`, Bear/Base/Bull values; the current price implies 22.4% uniform FCFF growth for five years; says model-conditional range, not a price target. No target price is manufactured. |
| Memo and block census | After scrolling, the AX tree is **85,981 chars / 41 `AXHeading` / 568 `AXStaticText`** (39 report headings + 2 sidebar chrome). Headings 1–9, evidence table cells (`ID`, `Evidence`, `Period`, `Value`, `Grade`, `Type`), gate table and metric table are separate nodes. `research-aapl-light-report.png` shows the evidence table at readable measure. The same `ReportMarkdownView`/`ReportDocumentStore` is used, so the old wall-of-text regression cannot return. |
| Live pipeline | `research-run` AAPL 2026-12-30 with Ollama Local `qwen4:35b-a3b-nvfp4` took **65.16 s**: WATCH, G1/G2 `CONDITIONAL`, G3 `UNRESOLVED`, G4 `NOT MET`, 31,248-char memo, 63 evidence rows, 7 data gaps; saved at `~/.securityanalysisagents/research/AAPL/research_2026-12-30.json`. Python 635 passed/2 skipped, Swift 32 passed. |
| Controls / accessibility | `Change` is a named button; provider summary is labelled text; bottom bar shows `Run Again` pinned. Gate and verdict statuses are text strings with coloured dots; contrast uses `Theme.readingSecondary`. VoiceOver walk, AX5 and Increase Contrast were not run. |
| Not verified | The **Run Again / Run Equity Research** button was not clicked in the UI pass — the identical `research-run` bridge request was exercised for 65 s. Share-sheet destination, bank/REIT/ETF method path, comparison/thesis update and primary-filing connectors remain out of scope/not run. |

## Findings fixed in this pass

1. **Report viewer lost every block.** `MarkdownText` → new
   `ReportDocument.swift` block parser + `ReportMarkdownView.swift` renderer:
   headings, paragraphs, nested/ordered lists, GFM tables, block quotes, code,
   dividers, native `Charts`; `ReportPaper` gives a section eyebrow, word count
   and reading time. Parsed documents are cached by content (`NSCache`,
   `ReportDocumentStore`), Run uses `LazyVStack`, and equal `runStats` /
   `runSections` / report strings are no longer republished on every streamed
   event (plus activity log capped at 240 items).
2. **No report-writer agent.** Added the Financial Report Writer node after the
   Portfolio Manager (`agents/managers/report_writer.py`): it receives all 12
   agent reports, writes a titled memo with subtitle, executive summary, key
   takeaways, investment case, metrics table, risks/data gaps, what changes the
   view, action plan, source notes and one chart block; `final_report` is
   persisted, streamed to the app, shown first and saved to
   `0_report/investment_report.md`. A deterministic fallback preserves the
   portfolio decision if the editor call fails.
3. **Exports degraded to plain text.** Added Export PDF/HTML/Markdown,
   Copy Report (HTML+RTF+plain), Copy as Markdown, Share (PDF via
   `NSSharingServicePicker`) and kept Save Full Report Tree. PDF is generated
   from the same parsed blocks: WebKit captures page-coordinate slices at DOM
   block boundaries (`WKPDFConfiguration.rect`), then CoreGraphics places them
   on 612 × 792 pt pages (46 pages for 2802.HK, not 2 giant pages). HTML has a
   print stylesheet, inline SVG charts and dark-mode CSS variables.
4. **Bridge command deadlock.** `BridgeClient.runCommand` read stderr to EOF
   before stdout; a 139,414-byte `latest-report` payload filled the pipe and
   hung forever. It now drains stdout and stderr concurrently. Added
   `latest-report` (`Run → Open Last Saved Report`) so a completed run survives
   relaunch; the loader now shows a spinner and ignores repeat clicks.
5. **Contrast failures.** `secondaryLabelColor` was 3.95:1 on white at caption
   size; added the documented dynamic `Theme.readingSecondary` token (8.52:1
   light / 5.89:1 dark) and moved 44 text sites to it. `.tertiary` removed from
   readable text. `StatusBadge` keeps primary label text with a coloured dot
   instead of tiny coloured text on a tint; warning and “Ready to run” text is
   primary with a tinted icon.
6. **Raw counts and unreadable small text.** 212961 → 212,961 for LLM/tool and
   token stats; token labels now say Input/Output tokens; “Ready to run” has a
   tinted symbol; word-count byline is readingSecondary.
7. **Unusable reload state.** Loaded older runs no longer claim a
   “pending Investment Committee Brief” that was never generated
   (`progressSections` lists only sections that exist once a run is finished).
8. **Prior walk (2026-12-29):** raw Rich markup in announcements, Ollama Local
   stuck at “Checking…”, base-URL AX field lost, duplicated Run action,
   minimum-width provider split, Documents purpose string — all fixed and
   re-observed then (see git history of this file).
9. **Documents permission wait looked like a hang.** `refreshEngineAndCatalog`
   now starts a 4 s timer: if the bridge is still silent, Analyze and
   Providers show **EngineAccessHint** (“Allow access to your Documents folder?”
   when the checkout is under Documents/Desktop/Downloads) with **Open Files &
   Folders Settings** and **Refresh** buttons. Evidence:
   `tcc-onboarding-hint.png` and its OCR; both buttons present in AX.
10. **Table cells now carry their column heading for assistive tech.** Each
    rendered table body cell gets `.accessibilityLabel("Header: value")`
    (e.g. “Verified value: 6.199”); headers keep the `.isHeader` trait. Build
    and tests pass; VoiceOver walk is still not run.
11. **Report Writer verified live (single node).** `create_report_writer` was
    run on the saved 2802.HK state with local Ollama `qwen4:35b-a3b-nvfp4`
    (53.2 s): 9,990 chars / 1,551 words; `# 2802.HK — Investment Committee
    Brief`; 25 parsed blocks (1 H1, 8 H2, 2 H3, 8 paragraphs, 4 lists, 1 table,
    1 chart); the chart fence is valid `bar` JSON with six labels/values and a
    source caption; the HTML render has `figure.chart`, inline `<svg>` and
    `<table>`, no raw fence. `report-chart-rendered.png` is the `ImageRenderer`
    snapshot of the real chart values. A title-duplication prompt bug
    (`2802.HK (2802.HK)`) was fixed with a test.
12. **“I see no changes” was a stale installed copy.** The reviewed build
    existed only in `dist/`; Launchpad/Spotlight launched the Dec 29
    `/Applications/SecurityAnalysisAgents.app` (2.3 MB, no renderer strings).
    `make macos-install` now copies the 11:36 build (SHA prefix `a0951490…`)
    there; launching that installed copy showed `Engine ready` and
    `Open Last Saved Report` rendered the KSPI 2026-12-30 brief with
    **189 AXHeading / 1,575 AXStaticText** (`installed-kspi-report.png`).
    Build, install and launch the installed bundle for user-facing
    verification — a green `dist/` build alone is not enough.

## Not verified / remaining gaps

- **VoiceOver walk, Accessibility Inspector audit, AX5/large text, Increase
  Contrast, Reduce Transparency, Reduce Motion, Smart Invert, Bold Text.** Token
  contrast and AX roles/labels were inspected; the full assistive matrix was
  not. Table body cells now have a `header: value` accessibility label and
  headers carry `.isHeader`, but a real VoiceOver pass is still not run.
- **Full multi-agent run with the new Financial Report Writer** was not re-run.
  The writer node was verified live in isolation against the saved 2802.HK
  state (local qwen4, valid memo/table/chart — see finding 11), and a real-data
  Swift Charts snapshot exists; the whole graph was not run again end to end.
- **Share sheet destination** (`NSSharingServicePicker` → AirDrop/Mail/Notes)
  was not exercised; only the generated File URL / PDF path is covered by the
  export tests. HTML/Markdown save panels were not driven through the UI (PDF
  was).
- **Minimum 900×620 window, resized window, iPhone/iPad parity:** not applicable
  to this macOS-only app; the 900×620 minimum was reviewed from layout code/AX
  but not screenshotted.
- **The 2026-12-29 live PDD run** (Ollama Local, 16:38) predates the report
  renderer; its state log exists, but the report was not re-walked in this
  build. The 2802.HK saved log was the rendered specimen for this pass.
- **Documents-permission onboarding:** now has a 4 s slow-engine hint,
  Settings deep link and Refresh (`tcc-onboarding-hint.png`), but the app does
  not query the actual grant state and the deep link was not clicked.
- **Reduce Motion / animations:** the only animation is the section jump
  (`withAnimation(.easeInOut(duration: 0.25))`); no reduced-motion check.
- **Open Run Folder in Finder**, **Get API Key** browser handoff, and
  **checkpoint cancel/resume** were not re-clicked in this pass.
- A full release still needs `appdev-03-apple-developer` and
  `devops-03-release-gate`.

## Verdict

**PASS WITH FIXES** — the rendered report is now a readable document (82
headings / 583 text nodes instead of one string per section), light/dark token
contrast passes, PDF/HTML/Markdown/copy exports are real documents, and the
saved report survives relaunch. Remaining items are the not-verified matrix
above (no blocker in the core task path was found).
