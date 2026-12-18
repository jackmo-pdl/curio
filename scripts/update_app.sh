#!/usr/bin/env zsh
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
cd "$PROJECT_DIR"

LSREGISTER="/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"

# Auto-select Developer ID Application (preferred — embeds TeamIdentifier + Hardened Runtime without needing a provisioning profile),
# falling back to Apple Development, or ad-hoc ("-") only if no signing certificate is installed.
SIGN_IDENTITY="${CURIO_SIGN_IDENTITY:-}"
if [[ -z "$SIGN_IDENTITY" ]]; then
  SIGN_IDENTITY="$(security find-identity -v -p codesigning 2>/dev/null | sed -n 's/.*"\(Developer ID Application: [^"]*\)".*/\1/p' | head -n 1)"
fi
if [[ -z "$SIGN_IDENTITY" ]]; then
  SIGN_IDENTITY="$(security find-identity -v -p codesigning 2>/dev/null | sed -n 's/.*"\(Apple Development: [^"]*\)".*/\1/p' | head -n 1)"
fi
if [[ -z "$SIGN_IDENTITY" ]]; then
  SIGN_IDENTITY="-"
fi
echo "==> Using code signing identity: $SIGN_IDENTITY"

echo "==> 1. Regenerating Curio.xcodeproj via xcodegen..."
xcodegen generate

echo "==> 2. Building Release Curio.app..."
xcodebuild -project Curio.xcodeproj \
  -scheme Curio \
  -configuration Release \
  -derivedDataPath build/ReleaseBuild \
  CODE_SIGN_IDENTITY="-" \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGNING_ALLOWED=NO \
  build

echo "==> 3. Signing & verifying dist/Curio.app..."
rm -rf dist
mkdir -p dist/dmg-staging
cp -R build/ReleaseBuild/Build/Products/Release/Curio.app dist/Curio.app
if [[ "$SIGN_IDENTITY" == "-" ]]; then
  if [[ -d "dist/Curio.app/Contents/PlugIns/CurioShareExtension.appex" ]]; then
    codesign --force --timestamp=none --entitlements CurioShareExtension/CurioShareExtension.entitlements --sign - "dist/Curio.app/Contents/PlugIns/CurioShareExtension.appex"
  fi
  if [[ -d "dist/Curio.app/Contents/PlugIns/CurioMacWidgets.appex" ]]; then
    codesign --force --timestamp=none --entitlements CurioMacWidgets/CurioMacWidgets.entitlements --sign - "dist/Curio.app/Contents/PlugIns/CurioMacWidgets.appex"
  fi
  codesign --force --timestamp=none --entitlements Curio/Curio.entitlements --sign - dist/Curio.app
else
  if [[ -d "dist/Curio.app/Contents/PlugIns/CurioShareExtension.appex" ]]; then
    codesign --force --timestamp=none --options runtime --entitlements CurioShareExtension/CurioShareExtension.entitlements --sign "$SIGN_IDENTITY" "dist/Curio.app/Contents/PlugIns/CurioShareExtension.appex"
  fi
  if [[ -d "dist/Curio.app/Contents/PlugIns/CurioMacWidgets.appex" ]]; then
    codesign --force --timestamp=none --options runtime --entitlements CurioMacWidgets/CurioMacWidgets.entitlements --sign "$SIGN_IDENTITY" "dist/Curio.app/Contents/PlugIns/CurioMacWidgets.appex"
  fi
  codesign --force --timestamp=none --options runtime --entitlements Curio/Curio.entitlements --sign "$SIGN_IDENTITY" dist/Curio.app
fi
codesign --verify --deep --strict --verbose=2 dist/Curio.app

# Guard against profile-restricted entitlements or unexpanded Xcode macros in Direct (profile-less) macOS builds,
# which cause AMFI / taskgated-helper (-413 "No matching profile found") to block Curio.app at launch.
for signed_bundle in \
  "dist/Curio.app" \
  "dist/Curio.app/Contents/PlugIns/CurioShareExtension.appex" \
  "dist/Curio.app/Contents/PlugIns/CurioMacWidgets.appex"; do
  if [[ -d "$signed_bundle" && ! -f "$signed_bundle/Contents/embedded.provisionprofile" ]]; then
    embedded_ent="$(codesign -d --entitlements - --xml "$signed_bundle" 2>/dev/null || true)"
    if grep -q 'keychain-access-groups' <<< "$embedded_ent" || grep -q '\$(' <<< "$embedded_ent"; then
      echo "ERROR: $signed_bundle embeds profile-restricted keychain-access-groups or unexpanded \$(...) macros without a provisioning profile!" >&2
      exit 1
    fi
  fi
done

# Detach any stale mounted Curio DMGs so Finder / LaunchServices never resolve an old mounted volume
for vol in /Volumes/Curio*(N); do
  if [[ -d "$vol" ]]; then
    hdiutil detach "$vol" -quiet 2>/dev/null || true
  fi
done

echo "==> 4. Packaging dist/Curio.dmg..."
cp -R dist/Curio.app dist/dmg-staging/Curio.app
ln -s /Applications dist/dmg-staging/Applications
rm -f dist/Curio-new.dmg
hdiutil create -volname "Curio" -srcfolder dist/dmg-staging -ov -format UDZO dist/Curio-new.dmg
mv -f dist/Curio-new.dmg dist/Curio.dmg
rm -rf dist/dmg-staging build

if [[ "${1:-}" == "--install" ]]; then
  echo "==> 5. Quitting running Curio (if open) and updating /Applications/Curio.app..."
  osascript -e 'tell application "Curio" to quit' 2>/dev/null || true
  sleep 0.4
  killall Curio 2>/dev/null || true
  sleep 0.3

  # Detach any stale mounted Curio DMGs so LaunchServices / Shortcuts never resolve an old mounted volume
  for vol in /Volumes/Curio*(N); do
    if [[ -d "$vol" ]]; then
      hdiutil detach "$vol" -quiet 2>/dev/null || true
    fi
  done

  rm -rf /Applications/Curio.app
  cp -R dist/Curio.app /Applications/Curio.app

  # Unregister duplicate build/dist copies and explicitly register /Applications/Curio.app for Apple Shortcuts (linkd)
  "$LSREGISTER" -u "$PROJECT_DIR/dist/Curio.app" 2>/dev/null || true
  for dd_app in "$HOME"/Library/Developer/Xcode/DerivedData/Curio-*/Build/Products/*/Curio.app(N); do
    "$LSREGISTER" -u "$dd_app" 2>/dev/null || true
  done
  "$LSREGISTER" -f /Applications/Curio.app 2>/dev/null || true

  echo "==> Updated /Applications/Curio.app (your collections & database are preserved)."
fi

echo "==> Done! Updated app ready at:"
echo "    - $PROJECT_DIR/dist/Curio.app"
echo "    - $PROJECT_DIR/dist/Curio.dmg"
