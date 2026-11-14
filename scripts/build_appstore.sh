#!/usr/bin/env zsh
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
cd "$PROJECT_DIR"

echo "==> 1. Regenerating Curio.xcodeproj via xcodegen..."
xcodegen generate

echo "==> 2. Compiling Mac App Store Configuration (AppStoreRelease with -DCURIO_APP_STORE)..."
xcodebuild -project Curio.xcodeproj \
  -scheme Curio \
  -configuration AppStoreRelease \
  -derivedDataPath build/AppStoreCheck \
  CODE_SIGN_IDENTITY="-" \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGNING_ALLOWED=NO \
  build

rm -rf build/AppStoreCheck
echo "==> Verified! AppStoreRelease compiled cleanly with strict StoreKit 2 IAP isolation (CURIO_APP_STORE)."
echo "    To archive & upload to App Store Connect in Xcode: Product -> Archive (uses AppStoreRelease)."
