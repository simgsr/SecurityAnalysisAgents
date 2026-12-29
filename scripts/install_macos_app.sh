#!/bin/bash
# Install the built app into /Applications (or ~/Applications when that folder
# is not writable), preserving its repo-backed Python engine path.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BUILT="$ROOT/dist/SecurityAnalysisAgents.app"

if [[ ! -d "$BUILT" ]]; then
  echo "error: $BUILT was not found — run: make macos-app" >&2
  exit 1
fi

INSTALL_DIR="${MACOS_INSTALL_DIR:-/Applications}"
if [[ ! -d "$INSTALL_DIR" || ! -w "$INSTALL_DIR" ]]; then
  INSTALL_DIR="$HOME/Applications"
  mkdir -p "$INSTALL_DIR"
fi
if [[ ! -w "$INSTALL_DIR" ]]; then
  echo "error: cannot write to $INSTALL_DIR; pass MACOS_INSTALL_DIR=/path" >&2
  exit 1
fi

DEST="$INSTALL_DIR/SecurityAnalysisAgents.app"
echo "==> Installing to $DEST"
rm -rf "$DEST"
ditto "$BUILT" "$DEST"

# Re-point the installed bundle at this checkout. A build made from another
# checkout can be installed later with the same command.
mkdir -p "$DEST/Contents/Resources"
printf '%s\n' "$ROOT" > "$DEST/Contents/Resources/engine-root.txt"

SIGN_IDENTITY="${CODESIGN_IDENTITY:-}"
if [[ -z "$SIGN_IDENTITY" ]]; then
  SIGN_IDENTITY="$(security find-identity -v -p codesigning 2>/dev/null | sed -n 's/.*"\(Apple Development:.*\)"/\1/p' | head -n 1 || true)"
fi
if [[ -n "$SIGN_IDENTITY" ]]; then
  codesign --force --deep --sign "$SIGN_IDENTITY" "$DEST"
else
  codesign --force --deep --sign - "$DEST"
fi
codesign --verify --deep --strict "$DEST"

# Help Launchpad/Spotlight pick up the new bundle immediately.
LSREGISTER="/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"
if [[ -x "$LSREGISTER" ]]; then
  "$LSREGISTER" -f "$DEST" >/dev/null 2>&1 || true
fi

echo "==> Installed. Open SecurityAnalysisAgents from Launchpad or Spotlight."
