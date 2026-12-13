#!/usr/bin/env bash
set -euo pipefail

CONF=${1:-release}
ROOT=$(cd "$(dirname "$0")/.." && pwd)
cd "$ROOT"

if [[ -f "$ROOT/version.env" ]]; then
  source "$ROOT/version.env"
fi

APP_NAME=${APP_NAME:-OpenFlowBar}
BUNDLE_ID=${BUNDLE_ID:-io.github.ademaskan.openflowbar}
MACOS_MIN_VERSION=${MACOS_MIN_VERSION:-14.0}
MENU_BAR_APP=${MENU_BAR_APP:-1}
SIGNING_MODE=${SIGNING_MODE:-adhoc}
APP_IDENTITY=${APP_IDENTITY:-}
MARKETING_VERSION=${MARKETING_VERSION:-1.1.0}
BUILD_NUMBER=${BUILD_NUMBER:-3}

ARCH_LIST=( ${ARCHES:-} )
if [[ ${#ARCH_LIST[@]} -eq 0 ]]; then
  ARCH_LIST=("$(uname -m)")
fi

# Auto-generate Icon.icns if not yet generated
if [[ ! -f "$ROOT/Assets/Icon.icns" && -f "$ROOT/Scripts/generate_icon.swift" ]]; then
  mkdir -p "$ROOT/Assets"
  swiftc -module-cache-path /tmp/swift-module-cache "$ROOT/Scripts/generate_icon.swift" -framework AppKit -o /tmp/gen_openflow_icon
  /tmp/gen_openflow_icon /tmp/OpenFlowBar.iconset
  /usr/bin/iconutil -c icns /tmp/OpenFlowBar.iconset -o "$ROOT/Assets/Icon.icns"
fi

for ARCH in "${ARCH_LIST[@]}"; do
  swift build -c "$CONF" --arch "$ARCH"
done

APP="$ROOT/build/${APP_NAME}.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

LSUI_VALUE="false"
if [[ "$MENU_BAR_APP" == "1" ]]; then
  LSUI_VALUE="true"
fi

BUILD_TIMESTAMP=$(date -u +"%Y-%m-%dT%H:%M:%SZ")

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key><string>${APP_NAME}</string>
    <key>CFBundleDisplayName</key><string>${APP_NAME}</string>
    <key>CFBundleIdentifier</key><string>${BUNDLE_ID}</string>
    <key>CFBundleExecutable</key><string>${APP_NAME}</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>${MARKETING_VERSION}</string>
    <key>CFBundleVersion</key><string>${BUILD_NUMBER}</string>
    <key>CFBundleDevelopmentRegion</key><string>en</string>
    <key>CFBundleLocalizations</key>
    <array>
        <string>en</string>
        <string>tr</string>
        <string>de</string>
        <string>es</string>
        <string>fr</string>
        <string>zh-Hans</string>
        <string>ja</string>
    </array>
    <key>LSMinimumSystemVersion</key><string>${MACOS_MIN_VERSION}</string>
    <key>LSUIElement</key><${LSUI_VALUE}/>
    <key>CFBundleIconFile</key><string>Icon</string>
    <key>NSBluetoothAlwaysUsageDescription</key><string>OpenFlowBar uses Bluetooth to read battery level and control ANC, Transparency, EQ, and Dual-Device settings on your compatible headphones.</string>
    <key>BuildTimestamp</key><string>${BUILD_TIMESTAMP}</string>
</dict>
</plist>
PLIST

BINARIES=()
FIRST_BUILD_DIR=""
for ARCH in "${ARCH_LIST[@]}"; do
  CANDIDATE=".build/${ARCH}-apple-macosx/${CONF}/${APP_NAME}"
  if [[ ! -f "$CANDIDATE" ]]; then
    CANDIDATE=".build/${CONF}/${APP_NAME}"
  fi
  if [[ ! -f "$CANDIDATE" ]]; then
    echo "ERROR: Built binary missing for arch ${ARCH} at ${CANDIDATE}" >&2
    exit 1
  fi
  if [[ -z "$FIRST_BUILD_DIR" ]]; then
    FIRST_BUILD_DIR="$(dirname "$CANDIDATE")"
  fi
  BINARIES+=("$CANDIDATE")
done

DEST_BIN="$APP/Contents/MacOS/$APP_NAME"
if [[ ${#BINARIES[@]} -gt 1 ]]; then
  /usr/bin/lipo -create "${BINARIES[@]}" -output "$DEST_BIN"
else
  cp "${BINARIES[0]}" "$DEST_BIN"
fi
chmod +x "$DEST_BIN"

# Copy SwiftPM resource bundles (localizations)
shopt -s nullglob
for bundle in "${FIRST_BUILD_DIR}/"*.bundle; do
  cp -R "$bundle" "$APP/Contents/Resources/"
done
shopt -u nullglob

if [[ -f "$ROOT/Assets/Icon.icns" ]]; then
  cp "$ROOT/Assets/Icon.icns" "$APP/Contents/Resources/Icon.icns"
fi

chmod -R u+w "$APP"
/usr/bin/xattr -cr "$APP"
find "$APP" -name '._*' -delete

ENTITLEMENTS_DIR="$ROOT/.build/entitlements"
APP_ENTITLEMENTS="$ENTITLEMENTS_DIR/${APP_NAME}.entitlements"
mkdir -p "$ENTITLEMENTS_DIR"
cat > "$APP_ENTITLEMENTS" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>com.apple.security.device.bluetooth</key><true/>
</dict>
</plist>
PLIST

if [[ "$SIGNING_MODE" == "adhoc" || -z "$APP_IDENTITY" ]]; then
  CODESIGN_ARGS=(--force --sign "-")
else
  CODESIGN_ARGS=(--force --timestamp --options runtime --sign "$APP_IDENTITY")
fi

codesign "${CODESIGN_ARGS[@]}" --entitlements "$APP_ENTITLEMENTS" "$APP"

echo "Packaged: $APP (arches: $(/usr/bin/lipo -archs "$DEST_BIN"))"
