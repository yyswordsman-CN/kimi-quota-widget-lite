#!/bin/zsh
set -euo pipefail

ROOT="${0:A:h}"
APP_NAME="Kimi Quota Lite.app"
APP_PATH="$HOME/Applications/$APP_NAME"
EXECUTABLE="$APP_PATH/Contents/MacOS/KimiQuotaLite"

pkill -x KimiQuotaLite 2>/dev/null || true
SIGNING_IDENTITY="-" OUTPUT_DIR="$ROOT/.build/install" "$ROOT/scripts/build.sh"

rm -rf "$APP_PATH"
mkdir -p "$HOME/Applications"
ditto "$ROOT/.build/install/$APP_NAME" "$APP_PATH"

"$EXECUTABLE" --self-test
open "$APP_PATH"
sleep 1
"$EXECUTABLE" --reload-widgets

echo "Installed: $APP_PATH"
echo "Add the widget: open Edit Widgets and search for Kimi Quota Lite"
