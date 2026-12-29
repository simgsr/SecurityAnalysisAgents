#!/bin/bash
# Build the native SwiftUI client as dist/SecurityAnalysisAgents.app.
#
# The app is repo-backed (the same model as bbtc_sermon): it locates the
# checkout's .venv and launches the Python bridge. Run `make install` in the
# checkout before launching the app.
#
# Usage: ./scripts/build_macos_app.sh
# Env:   CODESIGN_IDENTITY="Apple Development: …"   (default: ad-hoc)
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP_NAME="SecurityAnalysisAgents"
APP_DIR="$ROOT/dist/$APP_NAME.app"
DERIVED="$ROOT/macos/build"
PROJECT="$ROOT/macos/SecurityAnalysisAgents.xcodeproj"
BUILD_CONFIG="${BUILD_CONFIG:-Release}"

if ! command -v xcodegen >/dev/null 2>&1; then
  echo "error: xcodegen not found — install it with: brew install xcodegen" >&2
  exit 1
fi

echo "==> Generating Xcode project"
(cd "$ROOT/macos" && xcodegen generate)

echo "==> Building SecurityAnalysisAgents (macOS)"
xcodebuild \
  -project "$PROJECT" \
  -scheme SecurityAnalysisAgents \
  -configuration "$BUILD_CONFIG" \
  -destination 'platform=macOS' \
  -derivedDataPath "$DERIVED" \
  CODE_SIGNING_ALLOWED=NO \
  build

BUILT="$DERIVED/Build/Products/$BUILD_CONFIG/$APP_NAME.app"
if [[ ! -d "$BUILT" ]]; then
  echo "error: built app not found at $BUILT" >&2
  exit 1
fi

echo "==> Assembling $APP_DIR"
rm -rf "$APP_DIR"
mkdir -p "$ROOT/dist"
cp -R "$BUILT" "$APP_DIR"
printf 'APPL????' > "$APP_DIR/Contents/PkgInfo"
# Keep the repo-backed engine discoverable after the app is copied to
# /Applications. The installed copy gets this updated again by its installer.
printf '%s\n' "$ROOT" > "$APP_DIR/Contents/Resources/engine-root.txt"

SIGN_IDENTITY="${CODESIGN_IDENTITY:-}"
if [[ -z "$SIGN_IDENTITY" ]]; then
  SIGN_IDENTITY="$(security find-identity -v -p codesigning 2>/dev/null | sed -n 's/.*"\(Apple Development:.*\)"/\1/p' | head -n 1 || true)"
fi
if [[ -n "$SIGN_IDENTITY" ]]; then
  echo "==> Signing with: $SIGN_IDENTITY"
  codesign --force --deep --sign "$SIGN_IDENTITY" "$APP_DIR"
else
  echo "==> Signing (ad-hoc)"
  codesign --force --deep --sign - "$APP_DIR"
fi
codesign --verify --deep --strict "$APP_DIR"

echo "==> Ready: $APP_DIR"
du -sh "$APP_DIR"
