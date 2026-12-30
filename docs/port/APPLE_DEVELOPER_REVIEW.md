# Apple Developer / install review — Equity Research build (2026-12-30)

**Status: READY for the local macOS development install.**
This is not an App Store / TestFlight / notarized distribution release; no
archive, notarization, tag, or upload was attempted.

## Identity

| Field | Value |
|---|---|
| Bundle id | `com.simgsr.SecurityAnalysisAgents` |
| Version / build | `0.3.1` (1) — `project.yml`, built `Info.plist`, installed app agree |
| Minimum OS | macOS 14.0 |
| Team | `TNV8S5B345` |
| Signing | `Apple Development: simgsr@icloud.com (233CV8GF37)`; `codesign --verify --deep --strict` OK |
| Entitlements | none printed by `codesign -d --entitlements :-` (no sandbox / no extra entitlement) |
| Icon | `CFBundleIconName = AppIcon`; `AppIcon.icns` + `Assets.car` in Contents/Resources |
| Documents purpose | `SecurityAnalysisAgents needs access to the project folder in Documents to run its Python analysis engine.` |
| Artifact | `/Applications/SecurityAnalysisAgents.app` and `dist/SecurityAnalysisAgents.app` |
| Binary SHA-256 | both paths start `76335bc42527e4c4d371f4eb` (built 12:15 local) |
| Distribution route | direct local development install in `/Applications` |

## Device install proof

- Host: macOS 27.3.1 arm64 (the only intended platform; no iPhone/iPad target).
- Install: `make macos-install` replaced `/Applications/SecurityAnalysisAgents.app`
  with the Release build above; codesign verified after copy.
- Launch: installed app opened `New Analysis`, then the **Equity Research**
  destination auto-loaded the saved AAPL 2026-12-30 result (verdict WATCH,
  four gates, 31,248-char memo). See `docs/port/UI_REVIEW.md` and
  `docs/port/evidence/2026-12-30/research-aapl-*`.
- Version/build read back from the installed `Info.plist` as 0.3.1 (1).
- After cleanup the installed app still launches (`New Analysis` window).

## Superseded-copy inventory and cleanup ledger

**Before cleanup** (`mdfind 'SecurityAnalysisAgents.app'`):

| Path | Notes |
|---|---|
| `/Applications/SecurityAnalysisAgents.app` | canonical installed copy — current 12:15 build |
| `dist/SecurityAnalysisAgents.app` | repository build output — current, identical hash |
| `macos/build/Build/Products/Debug/SecurityAnalysisAgents.app` | test/Debug build output — superseded |
| `macos/build/Build/Products/Release/SecurityAnalysisAgents.app` | Release build output — superseded by dist/install |
| `macos/build` | Xcode DerivedData, **348 MB** — regenerable |
| `~/Library/Developer/Xcode/DerivedData/SecurityAnalysisAgents*` | none found |
| `~/Applications/SecurityAnalysisAgents.app` | none found |

**Removed**

| Path | Reason | Size |
|---|---|---:|
| `macos/build` (including both `.app` products, test logs and caches) | regenerable DerivedData; would leave extra launchable copies | 348 MB |

The exact resolved path
`/Users/simgsr/Documents/git_project/SecurityAnalysisAgents/macos/build` was
verified before removal.

**Retained**

| Path | Reason |
|---|---|
| `/Applications/SecurityAnalysisAgents.app` | the single canonical installed copy |
| `dist/SecurityAnalysisAgents.app` | current documented build output; byte-identical to the installed binary; kept for `make macos-install`/rollback; not a superseded version |

**Cleanup verification**

- Post-clean `mdfind` shows only `/Applications/SecurityAnalysisAgents.app` and
  `dist/SecurityAnalysisAgents.app`; both hash to `76335bc4…`.
- `macos/build` is absent.
- No `SecurityAnalysisAgents` process was left running.
- Installed app launched after cleanup (`New Analysis` window observed, then quit).
- User data untouched: `~/.securityanalysisagents` (logs, research result,
  cache) and Keychain remain. The research result is
  `~/.securityanalysisagents/research/AAPL/research_2026-12-30.json`.

## Not verified / not applicable for this local run

- App Store icon variants, App Store Connect, TestFlight, provisioning profile
  expiry/device list, archive/export, Developer ID notarization/stapling and a
  clean-machine install were not performed.
- iPhone/iPad install is not applicable (macOS-only target).
- The full-screen UI matrices (VoiceOver/AX5/Increase Contrast) are in
  `docs/port/UI_REVIEW.md`; this document is the packaging/install verdict only.
