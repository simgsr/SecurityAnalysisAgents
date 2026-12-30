# Evidence — 2026-12-30 report renderer + export pass

Reviewed artifact: `dist/SecurityAnalysisAgents.app`, bundle
`com.simgsr.SecurityAnalysisAgents`, version 0.3.1 (1), Release, Apple
Development signed (`codesign --verify --deep --strict` OK), built 11:36
local; binary sha256 starts `a095149086271364c9722352`.

System appearance was **Dark**; the light images were taken with the app-local
`SAA_AppearanceOverride` default (`light`), which was removed afterwards. No
global appearance setting was changed.

## Images (window 3200, 1180×820; `screencapture -l` + Vision OCR)

| File | What it shows |
|---|---|
| `report-dark-top.png` | Run after **Open Last Saved Report** for 2802.HK (2026-12-30, signal Underweight, `Saved Run`), dark appearance. Shows the 700 pt report column, saved-run banner, signal, `Reports` heading and the first section, `Portfolio Decision`, with wrapped paragraphs. 82 `AXHeading` / 583 `AXStaticText` in the window tree (142,065 chars) vs the old viewer’s single `AXStaticText` per section (59,747-char tree). |
| `report-light-top.png` | The same state in light appearance (white/`#f3f2f2` surfaces). |
| `report-light-bear-researcher.png` | Light appearance mid-document (`Bear Researcher`, 1,342 words · 7 min read): H1 → H2 → H3 hierarchy, bullet list, reading measure. |
| `report-light-sections-jump.png` | Result of the toolbar **Sections** menu jump: the view is positioned at `Neutral Risk Analyst` (773 words · 4 min read). This is the rendered proof that section navigation scrolls to a later report card. |
| `tcc-onboarding-hint.png` | After the final rebuild the macOS Documents-folder prompt reappeared and the Python bridge waited >4 s. This app-window capture shows the new **EngineAccessHint** on Analyze: “Allow access to your Documents folder?”, guidance to click the system prompt, and the **Open Files & Folders Settings** + **Refresh** buttons. The system prompt was not answered by the reviewer. |
| `report-chart-rendered.png` | SwiftUI `ReportChartView` rendered offscreen through `ImageRenderer` (`testChartViewRendersANonEmptyImage`) with the live writer’s chart values, on white, light appearance (1240×640 px): title, subtitle, six bar labels and the source caption are visible; `.ocr.txt` lists them. |
| `installed-kspi-report.png` | Launched the **installed** `/Applications/SecurityAnalysisAgents.app` (11:36 build, SHA prefix `a0951490…`): Engine ready → Run → Open Last Saved Report → the KSPI 2026-12-30 report renders as `Investment Committee Brief · 1,181 words · 6 min read` with title/subtitle/headings/wrapped paragraphs. AX tree: 280,110 chars, 189 `AXHeading`, 1,575 `AXStaticText`. This is the proof the installed copy carries the renderer (the previous /Applications copy was the old Dec 29 build). |

`.ocr.txt` files are the Vision OCR transcripts of each image
(`/tmp/ocr` helper: Vision `VNRecognizeTextRequest`, accurate, no language
correction, sorted into reading order). Report screenshots were captured on
the 09:30 build; the 09:42 build added the onboarding hint and table labels;
the final installed copy was re-verified at 11:36
(`installed-kspi-report.png`). CUA
screenshots themselves are not
available to this model (`MODEL_DOES_NOT_SUPPORT_IMAGES`); the AX tree and
these OCR transcripts are the evidence.

## Live writer verification (single node)

The `create_report_writer` node was run on the saved 2802.HK state with local
Ollama `qwen4:35b-a3b-nvfp4` (53.2 s): 9,990 chars / 1,551 words, starting
`# 2802.HK — Investment Committee Brief`; parsed 25 blocks (1 H1, 8 H2, 2 H3,
8 paragraphs, 4 lists, 1 table, 1 chart). The emitted chart fence is valid JSON:
six `labels`/`values`, `type: bar`, `title`, `unit: HKD`, source caption. The
same memo rendered to 19,727 chars of HTML with `<figure class="chart">`,
inline `<svg>`, `<table>`, `<h3>` headings and no raw fence leakage. Memo:
`writer-live-qwen4-2802.md`. This is a live single-node writer check, not a new
full multi-agent run.

## Contrast (resolved with AppKit `NSAppearance`, alpha preserved)

| Pair | Light | Dark |
|---|---:|---:|
| Primary label on card / window background | 14.94:1 | 12.23:1 |
| `.secondary` → `secondaryLabelColor` (old) on card | **3.95:1** | 5.89:1 |
| `Theme.readingSecondary` (new token) on card | **8.52:1** | 5.89:1 |
| Label on 6% label-tint capsule | 13.47:1 | 10.52:1 |
| `accentColor` on card (icons / chart bars) | 4.02:1 | 4.15:1 |
| systemGreen accent (dot only) on card | 2.22:1 | 8.25:1 |
| systemOrange accent (icon only) on card | 2.31:1 | 7.47:1 |

`Theme.readingSecondary` is a documented dynamic `NSColor`: light
`labelColor.withAlphaComponent(0.70)`, dark `secondaryLabelColor`. The old
secondary label was replaced at 44 text sites; `.tertiary` was removed from
user-readable text. Tone now lives in a coloured dot/icon with primary-colour
text, never in caption-sized coloured text on its tint.

## Export evidence

- UI: Export PDF from Analysis → Export → PDF, save panel filled with
  `saa-export-test-v2-20261230.pdf`, saved in `~/Documents` (test file removed
  afterwards).
- Result: 46 pages; `PDFDocument.page(at:).bounds(for: .mediaBox)` is
  612 × 792 pt on every sampled page; 88,862 extractable characters; first,
  middle and last pages contain headings and tables (PDFKit). The pre-fix
  build produced 2 pages, 794 × 14,400 and 794 × 10,088 pt, for the same
  report.
- HTML (unit-tested): `<h3>`/`<h4>`, `<table>`, `<strong>`, `<figure
  class="chart">`, inline `<svg>`, no chart fence leakage.
- Pasteboard after Analysis → Copy Report: `public.html` 83,085 B,
  `public.rtf` 196,367 B, plain Markdown 58,910 B (HTML starts `<!doctype
  html>`; plain text contains the pipe tables and section header).
- Swift tests: 29 pass, including `ReportDocumentParserTests` (11), export
  tests (5, incl. PDF 612×792 geometry and `ImageRenderer` chart snapshot) and
  the protected-folder classification test.
- Python: full suite 619 passed / 2 skipped; the report-writer, reporting and
  macOS-bridge files pass 28 targeted tests.

## Known gaps at capture time

Unanswered OS Documents-folder prompt initially left the app at “Loading
provider catalog…” (Python child blocked in `open()`); the user allowed it,
after which the run shown here loaded. The final build adds the 4 s
**EngineAccessHint** with a Files & Folders deep link and Refresh
(`tcc-onboarding-hint.png`); the deep link was not clicked and the grant state
is not queried. VoiceOver, AX5, Increase Contrast, Reduce Transparency, a live
run with the new writer agent/chart, Share-sheet destination handoff, the
900×620 resize screenshot and the HTML/Markdown save panels were not exercised.
The writer node was run live in isolation (above); a full multi-agent run with
it was not. See `docs/port/UI_REVIEW.md`.
