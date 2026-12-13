#!/usr/bin/env bash
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
cd "$ROOT"

source "$ROOT/version.env"

export ARCHES="${ARCHES:-arm64 x86_64}"
"$ROOT/Scripts/package_app.sh" release

mkdir -p "$ROOT/dist"
if [[ "$ARCHES" == *"arm64"* && "$ARCHES" == *"x86_64"* ]]; then
  ARCH_LABEL="universal"
else
  ARCH_LABEL=$(echo "$ARCHES" | tr ' ' '-')
fi

ZIP_NAME="${APP_NAME}-v${MARKETING_VERSION}-macos-${ARCH_LABEL}.zip"
ZIP_PATH="$ROOT/dist/${ZIP_NAME}"
rm -f "$ZIP_PATH"

/usr/bin/ditto -c -k --sequesterRsrc --keepParent "$ROOT/build/${APP_NAME}.app" "$ZIP_PATH"
echo "Release archive: $ZIP_PATH"
