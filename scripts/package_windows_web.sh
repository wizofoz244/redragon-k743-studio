#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

REBUILD=0
if [[ "${1:-}" == "--rebuild" ]]; then
  REBUILD=1
fi

if [[ "$REBUILD" -eq 1 || ! -d "$ROOT_DIR/build/web" ]]; then
  echo "Building Flutter web bundle (release, no PWA)..."
  flutter build web --release --pwa-strategy=none
fi

APP_VERSION="$(awk '/^version:/{print $2}' "$ROOT_DIR/pubspec.yaml" | cut -d+ -f1)"
if [[ -z "$APP_VERSION" ]]; then
  APP_VERSION="dev"
fi

DIST_DIR="$ROOT_DIR/dist"
BUNDLE_NAME="redragon-k743-studio-v${APP_VERSION}-windows-web"
ZIP_PATH="$DIST_DIR/${BUNDLE_NAME}.zip"
SHA_PATH="${ZIP_PATH}.sha256"
STAGE_PARENT="$(mktemp -d)"
trap 'rm -rf "$STAGE_PARENT"' EXIT

STAGE_DIR="$STAGE_PARENT/$BUNDLE_NAME"
mkdir -p "$STAGE_DIR" "$DIST_DIR"

cp "$ROOT_DIR/scripts/windows/Run-K743-Studio.bat" "$STAGE_DIR/Run-K743-Studio.bat"
cp "$ROOT_DIR/scripts/windows/server.ps1" "$STAGE_DIR/server.ps1"
cp "$ROOT_DIR/scripts/windows/server.py" "$STAGE_DIR/server.py"
cp "$ROOT_DIR/scripts/windows/README-WINDOWS.txt" "$STAGE_DIR/README-WINDOWS.txt"
cp -R "$ROOT_DIR/build/web" "$STAGE_DIR/web"

# Strip build metadata and JS source maps from distributable bundle
rm -f "$STAGE_DIR/web/flutter.js.map" "$STAGE_DIR/web/.last_build_id"

# Ensure CRLF line endings on Windows batch and readme files
python3 - "$STAGE_DIR/Run-K743-Studio.bat" "$STAGE_DIR/README-WINDOWS.txt" << 'PY'
import sys
for path in sys.argv[1:]:
    with open(path, 'rb') as f:
        data = f.read().replace(b'\r\n', b'\n').replace(b'\n', b'\r\n')
    with open(path, 'wb') as f:
        f.write(data)
PY

rm -f "$ZIP_PATH" "$SHA_PATH"
(
  cd "$STAGE_PARENT"
  zip -rq "$ZIP_PATH" "$BUNDLE_NAME"
)

(
  cd "$DIST_DIR"
  if command -v sha256sum >/dev/null 2>&1; then
    sha256sum "$(basename "$ZIP_PATH")" > "$(basename "$SHA_PATH")"
  else
    shasum -a 256 "$(basename "$ZIP_PATH")" > "$(basename "$SHA_PATH")"
  fi
)

echo "Created Windows WebHID bundle: $ZIP_PATH"
ls -lh "$ZIP_PATH" "$SHA_PATH"
cat "$SHA_PATH"
