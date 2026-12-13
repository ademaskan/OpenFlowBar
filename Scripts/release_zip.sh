#!/usr/bin/env bash
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
cd "$ROOT"

source "$ROOT/version.env"
HOST_ARCH=$(uname -m)

"$ROOT/Scripts/package_app.sh" release

mkdir -p "$ROOT/dist"
ZIP_NAME="${APP_NAME}-v${MARKETING_VERSION}-macos-${HOST_ARCH}.zip"
ZIP_PATH="$ROOT/dist/${ZIP_NAME}"
rm -f "$ZIP_PATH"

/usr/bin/ditto -c -k --sequesterRsrc --keepParent "$ROOT/build/${APP_NAME}.app" "$ZIP_PATH"
echo "Release archive: $ZIP_PATH"
