#!/bin/zsh
set -euo pipefail

ROOT="${0:A:h:h}"
OUTPUT_DIR="${OUTPUT_DIR:-$ROOT/.build/installer}"
VERSION="${VERSION:-$(plutil -extract CFBundleShortVersionString raw "$ROOT/Resources/Info.plist")}"
APP_SIGNING_IDENTITY="${APP_SIGNING_IDENTITY:--}"
INSTALLER_SIGNING_IDENTITY="${INSTALLER_SIGNING_IDENTITY:-}"

WORK_DIR="$(mktemp -d "${TMPDIR:-/tmp}/kimi-quota-installer.XXXXXX")"
trap 'rm -rf "$WORK_DIR"' EXIT

APP_BUILD_DIR="$WORK_DIR/app-build"
PAYLOAD_DIR="$WORK_DIR/payload"
COMPONENT_PACKAGE="$WORK_DIR/KimiQuotaLite-component.pkg"
UNSIGNED_PACKAGE="$WORK_DIR/Kimi-Quota-Lite-$VERSION-unsigned.pkg"
FINAL_PACKAGE="$OUTPUT_DIR/Kimi-Quota-Lite-$VERSION.pkg"
APP_NAME="Kimi Quota Lite.app"

rm -rf "$OUTPUT_DIR"
mkdir -p "$OUTPUT_DIR" "$PAYLOAD_DIR/Applications"

SIGNING_IDENTITY="$APP_SIGNING_IDENTITY" \
OUTPUT_DIR="$APP_BUILD_DIR" \
  "$ROOT/scripts/build.sh"

COPYFILE_DISABLE=1 ditto "$APP_BUILD_DIR/$APP_NAME" "$PAYLOAD_DIR/Applications/$APP_NAME"
xattr -cr "$PAYLOAD_DIR/Applications/$APP_NAME"

COPYFILE_DISABLE=1 pkgbuild \
  --root "$PAYLOAD_DIR" \
  --scripts "$ROOT/installer/scripts" \
  --identifier "com.makerjackie.kimi-quota-lite.pkg" \
  --version "$VERSION" \
  --install-location / \
  --ownership recommended \
  "$COMPONENT_PACKAGE"

COPYFILE_DISABLE=1 productbuild --package "$COMPONENT_PACKAGE" "$UNSIGNED_PACKAGE"

if [[ -n "$INSTALLER_SIGNING_IDENTITY" ]]; then
  productsign \
    --sign "$INSTALLER_SIGNING_IDENTITY" \
    "$UNSIGNED_PACKAGE" \
    "$FINAL_PACKAGE"
  rm -f "$UNSIGNED_PACKAGE"
else
  COPYFILE_DISABLE=1 mv "$UNSIGNED_PACKAGE" "$FINAL_PACKAGE"
fi

pkgutil --check-signature "$FINAL_PACKAGE" || true
echo "$FINAL_PACKAGE"
