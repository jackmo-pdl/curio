#!/usr/bin/env zsh
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
cd "$PROJECT_DIR"

MODE="${1:---verify}"
TEAM_ID="${CURIO_TEAM_ID:-52ZFU5Q53N}"

typeset -a ASC_AUTH_ARGS
ASC_AUTH_ARGS=()

resolve_asc_auth() {
  if [[ -n "${ASC_KEY_ID:-}" && -n "${ASC_ISSUER_ID:-}" ]]; then
    if [[ -z "${ASC_KEY_PATH:-}" ]]; then
      for candidate in \
        "$HOME/.appstoreconnect/private_keys/AuthKey_${ASC_KEY_ID}.p8" \
        "$HOME/Downloads/AuthKey_${ASC_KEY_ID}.p8"; do
        if [[ -f "$candidate" ]]; then
          ASC_KEY_PATH="$candidate"
          break
        fi
      done
    fi
    if [[ -z "${ASC_KEY_PATH:-}" || ! -f "$ASC_KEY_PATH" ]]; then
      echo "Error: Could not find AuthKey_${ASC_KEY_ID}.p8. Set ASC_KEY_PATH to its path." >&2
      exit 1
    fi
    ASC_AUTH_ARGS=(
      -authenticationKeyPath "$ASC_KEY_PATH"
      -authenticationKeyID "$ASC_KEY_ID"
      -authenticationKeyIssuerID "$ASC_ISSUER_ID"
    )
    echo "==> Using App Store Connect API Key authentication (ASC_KEY_ID set)."
  else
    ASC_AUTH_ARGS=()
    echo "==> Using Xcode signed-in Apple Developer account authentication."
  fi
}

write_export_plist() {
  local plist_path="$1"
  mkdir -p "$(dirname "$plist_path")"
  cat > "$plist_path" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>method</key>
    <string>app-store-connect</string>
    <key>destination</key>
    <string>upload</string>
    <key>signingStyle</key>
    <string>automatic</string>
    <key>teamID</key>
    <string>${TEAM_ID}</string>
    <key>uploadSymbols</key>
    <true/>
    <key>manageAppVersionAndBuildNumber</key>
    <false/>
</dict>
</plist>
EOF
}

upload_scheme() {
  local scheme="$1"
  local destination="$2"
  local archive_path="$PROJECT_DIR/build/AppStoreUpload/${scheme}.xcarchive"
  local export_path="$PROJECT_DIR/build/AppStoreUpload/${scheme}-export"
  local export_plist="$PROJECT_DIR/build/AppStoreUpload/${scheme}-ExportOptions.plist"

  rm -rf "$archive_path" "$export_path"
  write_export_plist "$export_plist"

  echo "==> Archiving ${scheme} (AppStoreRelease) for ${destination}..."
  xcodebuild -project Curio.xcodeproj \
    -scheme "$scheme" \
    -configuration AppStoreRelease \
    -destination "$destination" \
    -archivePath "$archive_path" \
    -allowProvisioningUpdates \
    "${ASC_AUTH_ARGS[@]}" \
    archive

  echo "==> Uploading ${scheme} archive directly to App Store Connect..."
  xcodebuild -exportArchive \
    -archivePath "$archive_path" \
    -exportOptionsPlist "$export_plist" \
    -exportPath "$export_path" \
    -allowProvisioningUpdates \
    "${ASC_AUTH_ARGS[@]}"

  echo "==> Successfully uploaded ${scheme} to App Store Connect!"
}

echo "==> 1. Regenerating Curio.xcodeproj via xcodegen..."
xcodegen generate

case "$MODE" in
  --verify)
    echo "==> 2. Verifying Mac App Store Archive (AppStoreRelease with -DCURIO_APP_STORE)..."
    rm -rf build/AppStoreCheck
    xcodebuild -project Curio.xcodeproj \
      -scheme Curio \
      -configuration AppStoreRelease \
      -destination 'generic/platform=macOS' \
      -derivedDataPath build/AppStoreCheck \
      -archivePath build/AppStoreCheck/Curio.xcarchive \
      CODE_SIGN_IDENTITY="-" \
      CODE_SIGNING_REQUIRED=NO \
      CODE_SIGNING_ALLOWED=NO \
      -quiet archive

    echo "==> 3. Verifying iOS App Store Archive (AppStoreRelease with -DCURIO_APP_STORE)..."
    xcodebuild -project Curio.xcodeproj \
      -scheme CurioiOS \
      -configuration AppStoreRelease \
      -destination 'generic/platform=iOS' \
      -derivedDataPath build/AppStoreCheck \
      -archivePath build/AppStoreCheck/CurioiOS.xcarchive \
      CODE_SIGN_IDENTITY="-" \
      CODE_SIGNING_REQUIRED=NO \
      CODE_SIGNING_ALLOWED=NO \
      -quiet archive

    rm -rf build/AppStoreCheck
    echo "==> Verified! Both Curio (macOS) and CurioiOS (iOS/iPadOS) AppStoreRelease archives compiled cleanly."
    echo "    To archive & upload in Xcode: Product -> Archive (uses AppStoreRelease)."
    echo "    Or via ASC API: ASC_KEY_ID=... ASC_ISSUER_ID=... zsh scripts/build_appstore.sh --upload-all"
    ;;
  --upload-ios)
    resolve_asc_auth
    upload_scheme "CurioiOS" "generic/platform=iOS"
    ;;
  --upload-macos)
    resolve_asc_auth
    upload_scheme "Curio" "generic/platform=macOS"
    ;;
  --upload-all)
    resolve_asc_auth
    upload_scheme "CurioiOS" "generic/platform=iOS"
    upload_scheme "Curio" "generic/platform=macOS"
    ;;
  *)
    echo "Usage: $0 [--verify|--upload-ios|--upload-macos|--upload-all]" >&2
    exit 2
    ;;
esac
