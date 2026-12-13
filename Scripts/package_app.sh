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
MARKETING_VERSION=${MARKETING_VERSION:-1.0.0}
BUILD_NUMBER=${BUILD_NUMBER:-1}

HOST_ARCH=$(uname -m)

# Auto-generate Icon.icns if not yet generated
if [[ ! -f "$ROOT/Assets/Icon.icns" && -f "$ROOT/Scripts/generate_icon.swift" ]]; then
  mkdir -p "$ROOT/Assets"
  swiftc -module-cache-path /tmp/swift-module-cache "$ROOT/Scripts/generate_icon.swift" -framework AppKit -o /tmp/gen_openflow_icon
  /tmp/gen_openflow_icon /tmp/OpenFlowBar.iconset
  /usr/bin/iconutil -c icns /tmp/OpenFlowBar.iconset -o "$ROOT/Assets/Icon.icns"
fi

swift build -c "$CONF" --arch "$HOST_ARCH"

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

BUILD_DIR=".build/${HOST_ARCH}-apple-macosx/${CONF}"
if [[ ! -f "${BUILD_DIR}/${APP_NAME}" ]]; then
  BUILD_DIR=".build/${CONF}"
fi

cp "${BUILD_DIR}/${APP_NAME}" "$APP/Contents/MacOS/$APP_NAME"
chmod +x "$APP/Contents/MacOS/$APP_NAME"

# Copy SwiftPM resource bundles (localizations)
shopt -s nullglob
for bundle in "${BUILD_DIR}/"*.bundle; do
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

echo "Packaged: $APP"
