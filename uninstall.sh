#!/bin/zsh
set -euo pipefail

APP_PATH="$HOME/Applications/Kimi Quota Lite.app"
EXECUTABLE="$APP_PATH/Contents/MacOS/KimiQuotaLite"

if [[ -x "$EXECUTABLE" ]]; then
  "$EXECUTABLE" --unregister-login 2>/dev/null || true
fi
pkill -x KimiQuotaLite 2>/dev/null || true
rm -rf "$APP_PATH"

if [[ "${1:-}" == "--purge-data" ]]; then
  rm -f "$HOME/Library/Group Containers/PCJ84YD7HQ.com.makerjackie.kimi-quota-lite/quota-widget.json"
  rm -f "$HOME/Library/Application Support/KimiQuotaLite/quota-widget.json"
  rm -f "$HOME/Library/Containers/com.makerjackie.kimi-quota-lite.widget/Data/Library/Application Support/KimiQuotaLite/quota-widget.json"
fi

echo "Uninstalled Kimi Quota Lite."
echo "Use ./uninstall.sh --purge-data to also remove the cached quota snapshot."
