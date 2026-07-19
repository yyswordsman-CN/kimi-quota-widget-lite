#!/bin/zsh
set -euo pipefail

ROOT="${0:A:h}"
BUILD_DIR="$ROOT/.build"
ARCHITECTURE="$(uname -m)"

mkdir -p "$BUILD_DIR"
xcrun swiftc -warnings-as-errors \
  -target "$ARCHITECTURE-apple-macosx13.0" \
  "$ROOT"/Sources/*.swift \
  -framework AppKit \
  -framework ServiceManagement \
  -framework WidgetKit \
  -o "$BUILD_DIR/KimiQuotaLite"

"$BUILD_DIR/KimiQuotaLite" --self-test
xcodebuild \
  -project "$ROOT/KimiHelper.xcodeproj" \
  -scheme KimiHelper \
  -configuration Debug \
  -derivedDataPath "$BUILD_DIR/xcode-test" \
  CODE_SIGNING_ALLOWED=NO \
  build >/dev/null
plutil -lint "$ROOT/Resources/Info.plist"
plutil -lint "$ROOT/Resources/KimiHelper.entitlements"
plutil -lint "$ROOT/WidgetExtension/Info.plist"
plutil -lint "$ROOT/WidgetExtension/KimiHelperWidget.entitlements"
zsh -n \
  "$ROOT/install.sh" \
  "$ROOT/uninstall.sh" \
  "$ROOT/test.sh" \
  "$ROOT/scripts/build.sh" \
  "$ROOT/scripts/build-installer.sh" \
  "$ROOT/scripts/generate-project.sh" \
  "$ROOT/installer/scripts/postinstall"

if grep -R -n -E '(AXUIElement|Accessibility|session_index|\.codex/sessions|kimi-code/sessions|kimi-code/user-history|/v1/messages|chat/completions)' "$ROOT/Sources"; then
  echo "Forbidden high-permission or conversation-reading code found" >&2
  exit 1
fi

echo "All checks passed."
