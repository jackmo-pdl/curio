#!/usr/bin/env bash
set -euo pipefail

DMG_PATH="${1:-dist/Curio.dmg}"

if [[ ! -f "$DMG_PATH" ]]; then
  echo "verify_dmg_release: FAILED — DMG not found at '$DMG_PATH'" >&2
  exit 1
fi

echo "==> 1. Validating stapled Apple Notarization ticket on '$DMG_PATH'..."
if ! xcrun stapler validate "$DMG_PATH"; then
  echo "verify_dmg_release: FAILED — '$DMG_PATH' does not carry a valid stapled notarization ticket." >&2
  exit 1
fi

echo "==> 2. Assessing DMG container signature via Gatekeeper (spctl)..."
if ! spctl -a -vvv -t open --context context:primary-signature "$DMG_PATH"; then
  echo "verify_dmg_release: FAILED — Gatekeeper rejected DMG container '$DMG_PATH'." >&2
  exit 1
fi

MOUNT_DIR="$(mktemp -d /tmp/curio_dmg_verify.XXXXXX)"
cleanup() {
  hdiutil detach "$MOUNT_DIR" -quiet 2>/dev/null || true
  rmdir "$MOUNT_DIR" 2>/dev/null || true
}
trap cleanup EXIT

echo "==> 3. Mounting '$DMG_PATH' read-only to verify enclosed Curio.app..."
hdiutil attach "$DMG_PATH" -mountpoint "$MOUNT_DIR" -nobrowse -readonly -quiet

APP_PATH="$MOUNT_DIR/Curio.app"
if [[ ! -d "$APP_PATH" ]]; then
  echo "verify_dmg_release: FAILED — Curio.app not found inside '$DMG_PATH'" >&2
  exit 1
fi

echo "==> 4. Verifying strict deep codesign & Hardened Runtime on Curio.app..."
codesign --verify --deep --strict --verbose=2 "$APP_PATH"

for bundle in \
  "$APP_PATH" \
  "$APP_PATH/Contents/PlugIns/CurioShareExtension.appex" \
  "$APP_PATH/Contents/PlugIns/CurioMacWidgets.appex"; do
  if [[ -d "$bundle" && ! -f "$bundle/Contents/embedded.provisionprofile" ]]; then
    ent="$(codesign -d --entitlements - --xml "$bundle" 2>/dev/null || true)"
    if grep -q 'keychain-access-groups' <<< "$ent" || grep -q '\$(' <<< "$ent"; then
      echo "verify_dmg_release: FAILED — '$bundle' embeds profile-restricted entitlements without a provisioning profile." >&2
      exit 1
    fi
  fi
done

echo "==> 5. Assessing Curio.app executable acceptance via Gatekeeper (spctl -t exec)..."
if ! spctl -a -vvv -t exec "$APP_PATH"; then
  echo "verify_dmg_release: FAILED — Gatekeeper rejected '$APP_PATH' execution." >&2
  exit 1
fi

echo "verify_dmg_release: PASSED — '$DMG_PATH' is signed, notarized, stapled, and Gatekeeper-approved."
