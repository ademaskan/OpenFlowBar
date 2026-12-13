#!/usr/bin/env bash
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
"$ROOT/Scripts/package_app.sh" release

rm -rf /Applications/OpenFlowBar.app
cp -R "$ROOT/build/OpenFlowBar.app" /Applications/OpenFlowBar.app
echo "Installed: /Applications/OpenFlowBar.app"
