#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

MODE="${1:---fast}"

check_secrets() {
  # Redacted secret scan across tracked and untracked Swift/YAML/Plist/JS files (never prints matched secret text!)
  local hits=0
  while IFS= read -r -d '' file; do
    case "$file" in
      scripts/floor-guard.mjs|scripts/check_constraints.sh|CONSTRAINTS.md) continue ;;
    esac
    if grep -Iq . "$file" 2>/dev/null; then
      if grep -nE '(sk_live_[0-9a-zA-Z]{16,}|ghp_[0-9a-zA-Z]{20,}|AIza[0-9A-Za-z\-_]{32,}|-----BEGIN (RSA |EC |OPENSSH )?PRIVATE KEY-----)' "$file" | grep -vE '(ghp_Example|sk_live_Example|AIzaExample)' >/dev/null 2>&1; then
        local lines
        lines=$(grep -nE '(sk_live_[0-9a-zA-Z]{16,}|ghp_[0-9a-zA-Z]{20,}|AIza[0-9A-Za-z\-_]{32,}|-----BEGIN (RSA |EC |OPENSSH )?PRIVATE KEY-----)' "$file" | grep -vE '(ghp_Example|sk_live_Example|AIzaExample)' | cut -d: -f1 | tr '\n' ',' | sed 's/,$//')
        echo "check_constraints [secrets]: REDACTED match in ${file}:${lines}" >&2
        hits=$((hits + 1))
      fi
    fi
  done < <(git ls-files -z --cached --others --exclude-standard)

  # Ratchet: zero obfuscated XOR / [UInt8] hex byte-array credentials in production Swift sources
  while IFS= read -r -d '' sfile; do
    if grep -nE '(obfuscated[A-Za-z0-9_]*\s*:\s*\[UInt8\]|0x[0-9A-Fa-f]{2},\s*0x[0-9A-Fa-f]{2},\s*0x[0-9A-Fa-f]{2},\s*0x[0-9A-Fa-f]{2})' "$sfile" >/dev/null 2>&1; then
      local slines
      slines=$(grep -nE '(obfuscated[A-Za-z0-9_]*\s*:\s*\[UInt8\]|0x[0-9A-Fa-f]{2},\s*0x[0-9A-Fa-f]{2},\s*0x[0-9A-Fa-f]{2},\s*0x[0-9A-Fa-f]{2})' "$sfile" | cut -d: -f1 | tr '\n' ',' | sed 's/,$//')
      echo "check_constraints [secrets]: REDACTED obfuscated byte-array match in ${sfile}:${slines}" >&2
      hits=$((hits + 1))
    fi
  done < <(find Curio CurioiOS CurioWidgetsShared CurioiOSWidgets CurioMacWidgets CurioShareExtension CurioiOSShareExtension Packages/CurioCore/Sources -name '*.swift' -print0)

  if [[ "$hits" -gt 0 ]]; then
    echo "check_constraints [secrets]: FAILED ($hits file(s) matched secret or obfuscated credential pattern)" >&2
    return 1
  fi
  echo "check_constraints [secrets]: clean (0 plaintext or obfuscated credentials)"
}

check_arch() {
  # CurioCore must remain 100% free of AppKit, UIKit, and WatchKit imports
  if grep -rnE '^\s*import\s+(AppKit|UIKit|WatchKit)\b' Packages/CurioCore/Sources >/dev/null 2>&1; then
    echo "check_constraints [arch]: FAILED — UI framework import found in Packages/CurioCore/Sources:" >&2
    grep -rnE '^\s*import\s+(AppKit|UIKit|WatchKit)\b' Packages/CurioCore/Sources >&2
    return 1
  fi
  echo "check_constraints [arch]: clean (0 UI framework imports in CurioCore)"
}

check_deps() {
  # Zero remote third-party Swift packages allowed
  if grep -nE '\.package\s*\(\s*url:' Packages/CurioCore/Package.swift >/dev/null 2>&1 || grep -nE '^\s*url:\s*https?://' project.yml >/dev/null 2>&1; then
    echo "check_constraints [deps]: FAILED — remote third-party dependency detected" >&2
    return 1
  fi
  echo "check_constraints [deps]: clean (0 third-party dependencies)"
}

check_privacy_manifests() {
  if [[ ! -f "Curio/PrivacyInfo.xcprivacy" ]] || [[ ! -f "Packages/CurioCore/Sources/CurioCore/PrivacyInfo.xcprivacy" ]]; then
    echo "check_constraints [privacy-manifests]: FAILED — missing PrivacyInfo.xcprivacy file" >&2
    return 1
  fi
  plutil -lint "Curio/PrivacyInfo.xcprivacy" "Packages/CurioCore/Sources/CurioCore/PrivacyInfo.xcprivacy" >/dev/null
  if ! grep -q 'PrivacyInfo\.xcprivacy' Packages/CurioCore/Package.swift; then
    echo "check_constraints [privacy-manifests]: FAILED — CurioCore Package.swift does not bundle PrivacyInfo.xcprivacy" >&2
    return 1
  fi
  local yml_refs
  yml_refs=$(grep -c 'Curio/PrivacyInfo\.xcprivacy' project.yml || true)
  if [[ "$yml_refs" -lt 5 ]]; then
    echo "check_constraints [privacy-manifests]: FAILED — expected Curio/PrivacyInfo.xcprivacy wired across all non-Mac-host targets in project.yml (found $yml_refs, expected >= 5)" >&2
    return 1
  fi
  echo "check_constraints [privacy-manifests]: clean (all 7 targets carry PrivacyInfo.xcprivacy)"
}

check_file_size() {
  local max_lines=2500
  local violations=0
  while IFS= read -r -d '' sfile; do
    local lines
    lines=$(wc -l < "$sfile" | tr -d ' ')
    if [[ "$lines" -ge "$max_lines" ]]; then
      echo "check_constraints [file-size]: FAILED — ${sfile} has ${lines} lines (must be < ${max_lines})" >&2
      violations=$((violations + 1))
    fi
  done < <(find Curio CurioiOS CurioWidgetsShared CurioiOSWidgets CurioMacWidgets CurioShareExtension CurioiOSShareExtension Packages/CurioCore/Sources -name '*.swift' -print0)

  if [[ "$violations" -gt 0 ]]; then
    return 1
  fi
  echo "check_constraints [file-size]: clean (all production .swift files < ${max_lines} lines)"
}

check_focus_rings() {
  if grep -rn 'focusEffectDisabled' Curio CurioiOS CurioWidgetsShared CurioiOSWidgets CurioMacWidgets CurioShareExtension CurioiOSShareExtension >/dev/null 2>&1; then
    echo "check_constraints [focus-rings]: FAILED — .focusEffectDisabled() regression detected:" >&2
    grep -rn 'focusEffectDisabled' Curio CurioiOS CurioWidgetsShared CurioiOSWidgets CurioMacWidgets CurioShareExtension CurioiOSShareExtension >&2
    return 1
  fi
  echo "check_constraints [focus-rings]: clean (0 .focusEffectDisabled() calls)"
}

check_known_issues() {
  if grep -rn 'withKnownIssue' Packages/CurioCore/Tests CurioTests CurioiOSTests 2>/dev/null; then
    echo "check_constraints [known-issues]: FAILED — withKnownIssue block detected in test suites" >&2
    return 1
  fi
  echo "check_constraints [known-issues]: clean (0 withKnownIssue blocks)"
}

check_xcode_security() {
  if ! grep -qE '^\s*ENABLE_ENHANCED_SECURITY:\s*YES\b' project.yml || ! grep -qE '^\s*SWIFT_STRICT_CONCURRENCY:\s*complete\b' project.yml || ! grep -qE '^\s*DEAD_CODE_STRIPPING:\s*YES\b' project.yml; then
    echo "check_constraints [xcode-security]: FAILED — project.yml must enable ENABLE_ENHANCED_SECURITY, SWIFT_STRICT_CONCURRENCY=complete, and DEAD_CODE_STRIPPING" >&2
    return 1
  fi
  local ws_settings="Curio.xcodeproj/project.xcworkspace/xcshareddata/WorkspaceSettings.xcsettings"
  if [[ ! -f "$ws_settings" ]]; then
    echo "check_constraints [xcode-security]: FAILED — missing $ws_settings" >&2
    return 1
  fi
  plutil -lint "$ws_settings" >/dev/null
  for ent in Curio/Curio.entitlements Curio/CurioAppStore.entitlements CurioiOS/CurioiOSAppStore.entitlements CurioiOSWidgets/CurioiOSWidgets.entitlements CurioMacWidgets/CurioMacWidgets.entitlements CurioMacWidgets/CurioMacWidgetsAppStore.entitlements CurioShareExtension/CurioShareExtension.entitlements CurioShareExtension/CurioShareExtensionAppStore.entitlements CurioiOSShareExtension/CurioiOSShareExtension.entitlements; do
    plutil -lint "$ent" >/dev/null
    if ! grep -q 'com.apple.security.hardened-process' "$ent"; then
      echo "check_constraints [xcode-security]: FAILED — $ent is missing com.apple.security.hardened-process" >&2
      return 1
    fi
  done
  # Direct macOS Developer ID / ad-hoc builds do not embed a provisioning profile; profile-only entitlements
  # (keychain-access-groups), unexpanded $(...) macros, or unprefixed group.* identifiers trigger AMFI -413 or TCC rejections.
  for direct_mac_ent in Curio/Curio.entitlements CurioShareExtension/CurioShareExtension.entitlements CurioMacWidgets/CurioMacWidgets.entitlements; do
    plutil -lint "$direct_mac_ent" >/dev/null
    if grep -q 'keychain-access-groups' "$direct_mac_ent" || grep -q '\$(' "$direct_mac_ent"; then
      echo "check_constraints [xcode-security]: FAILED — $direct_mac_ent contains profile-restricted keychain-access-groups or unexpanded \$(...) macro (causes AMFI -413 'Curio can’t be opened' in Direct builds)" >&2
      return 1
    fi
    if ! grep -q '52ZFU5Q53N\.group\.com\.curiodb\.app' "$direct_mac_ent"; then
      echo "check_constraints [xcode-security]: FAILED — $direct_mac_ent must use team-prefixed 52ZFU5Q53N.group.com.curiodb.app on macOS" >&2
      return 1
    fi
  done
  echo "check_constraints [xcode-security]: clean (Enhanced Security v2 + Direct macOS AMFI/AppGroup invariants + strict concurrency active)"
}

check_watch_privacy() {
  # 1. Never call plaintext dictionary sendMessage(_:replyHandler:) across app targets,
  #    and enforce .privacySensitive() redaction in Widget views.
  if grep -rnE '\.sendMessage\s*\(\s*\[' Curio CurioiOS 2>/dev/null; then
    echo "check_constraints [watch-privacy]: FAILED — plaintext dictionary sendMessage([...) is forbidden" >&2
    return 1
  fi
  if ! grep -rq 'privacySensitive' CurioWidgetsShared CurioMacWidgets CurioiOSWidgets 2>/dev/null; then
    echo "check_constraints [watch-privacy]: FAILED — Widget views must include .privacySensitive() redaction" >&2
    return 1
  fi
  echo "check_constraints [watch-privacy]: clean"
}

check_appstore_compliance() {
  # 1. ITMS-90626: No "apple", "siri", or "itunes" inside App Intents / Widget string literals (excluding comments)
  local siri_hits
  siri_hits=$(python3 -c '
import glob, re, sys
hits = []
for pattern in ("Curio/Intents/*.swift", "CurioWidgetsShared/*.swift"):
    for path in sorted(glob.glob(pattern)):
        for lineno, raw in enumerate(open(path, encoding="utf-8"), 1):
            stripped = raw.strip()
            if stripped.startswith("//"):
                continue
            code = raw.split("//")[0]
            for s in re.findall(r"\"([^\"]*)\"", code):
                if re.search(r"\b(apple|siri|itunes)\b", s, re.I):
                    hits.append(f"{path}:{lineno}: {s}")
if hits:
    print("\n".join(hits))
    sys.exit(1)
' 2>&1) || {
    echo "check_constraints [appstore-compliance]: FAILED — ITMS-90626 forbidden word (apple/siri/itunes) in App Intents/Widget string literals:" >&2
    echo "$siri_hits" >&2
    return 1
  }

  # 2. Naming: Ensure Curio Review / .review bundle overrides never leak into project.yml
  if grep -nE '(Curio Review|com\.curiodb\.app\.review|_curiosyncrev)' project.yml >/dev/null 2>&1; then
    echo "check_constraints [appstore-compliance]: FAILED — Curio Review / .review identifier found in project.yml" >&2
    return 1
  fi

  # 3. ITMS-90502 (arm64 UIRequiredDeviceCapabilities) & ITMS-90592 (Export Compliance)
  for ios_plist in CurioiOS/Info.plist CurioiOSShareExtension/Info.plist CurioiOSWidgets/Info.plist; do
    if ! plutil -p "$ios_plist" | grep -q '"arm64"'; then
      echo "check_constraints [appstore-compliance]: FAILED — $ios_plist missing UIRequiredDeviceCapabilities arm64 (ITMS-90502)" >&2
      return 1
    fi
  done
  for plist in Curio/Info.plist CurioiOS/Info.plist CurioShareExtension/Info.plist CurioiOSShareExtension/Info.plist CurioMacWidgets/Info.plist CurioiOSWidgets/Info.plist; do
    if plutil -p "$plist" | grep -q '"ITSAppUsesNonExemptEncryption" => true'; then
      echo "check_constraints [appstore-compliance]: FAILED — $plist sets ITSAppUsesNonExemptEncryption=true without export compliance code (ITMS-90592)" >&2
      return 1
    fi
  done
  local uniq_versions
  uniq_versions=$(grep -E '^\s*MARKETING_VERSION:' project.yml | awk -F'"' '{print $2}' | sort -u | wc -l | tr -d ' ')
  if [[ "$uniq_versions" -ne 1 ]]; then
    echo "check_constraints [appstore-compliance]: FAILED — MARKETING_VERSION mismatch between app and extensions in project.yml" >&2
    return 1
  fi

  echo "check_constraints [appstore-compliance]: clean (ITMS-90626/90502/90592, version parity & Curio naming verified)"
}

check_core_tests() {
  local min_tests=239
  local test_out
  test_out="$(mktemp /tmp/curio_core_tests.XXXXXX)"
  if ! swift test --no-parallel --package-path Packages/CurioCore 2>&1 | tee "$test_out"; then
    rm -f "$test_out"
    return 1
  fi
  if grep -Eq 'with [0-9]+ known issue' "$test_out"; then
    echo "check_constraints [core-tests]: FAILED — CurioCore tests recorded known issues" >&2
    rm -f "$test_out"
    return 1
  fi
  local passed_count
  passed_count=$(sed -nE 's/.*Test run with ([0-9]+) tests in [0-9]+ suites passed.*/\1/p' "$test_out" | tail -n 1)
  rm -f "$test_out"
  if [[ -z "$passed_count" ]] || [[ "$passed_count" -lt "$min_tests" ]]; then
    echo "check_constraints [core-tests]: FAILED — expected >= ${min_tests} passing CurioCore tests, got '${passed_count:-0}'" >&2
    return 1
  fi
  echo "check_constraints [core-tests]: clean (${passed_count} >= ${min_tests} CurioCore tests passed, 0 known issues)"
}

check_builds() {
  echo "check_constraints [builds]: Building Curio (macOS)..."
  xcodebuild -project Curio.xcodeproj -scheme Curio -configuration Debug -destination 'platform=macOS' CODE_SIGN_IDENTITY="-" CODE_SIGNING_REQUIRED=NO CODE_SIGNING_ALLOWED=NO -quiet build

  echo "check_constraints [builds]: Building CurioiOS (iOS Simulator)..."
  xcodebuild -project Curio.xcodeproj -scheme CurioiOS -configuration Debug -destination 'generic/platform=iOS Simulator' CODE_SIGN_IDENTITY="-" CODE_SIGNING_REQUIRED=NO CODE_SIGNING_ALLOWED=NO -quiet build
  echo "check_constraints [builds]: clean"
}

case "$MODE" in
  --secrets) check_secrets ;;
  --arch) check_arch ;;
  --deps) check_deps ;;
  --privacy-manifests) check_privacy_manifests ;;
  --file-size) check_file_size ;;
  --focus-rings) check_focus_rings ;;
  --known-issues) check_known_issues ;;
  --xcode-security) check_xcode_security ;;
  --watch-privacy) check_watch_privacy ;;
  --appstore-compliance) check_appstore_compliance ;;
  --builds) check_builds ;;
  --fast)
    BASE_SHA="a2de259eb2821d2a04962eca5ec9c9a568d346c8"
    if ! git cat-file -e "${BASE_SHA}^{commit}" 2>/dev/null; then
      BASE_SHA="$(git rev-list --max-parents=0 HEAD | head -n 1)"
    fi
    node scripts/floor-guard.mjs --base "$BASE_SHA"
    check_secrets
    check_arch
    check_deps
    check_privacy_manifests
    check_file_size
    check_focus_rings
    check_known_issues
    check_xcode_security
    check_watch_privacy
    check_appstore_compliance
    ;;
  --task)
    "$0" --fast
    check_core_tests
    ;;
  --full)
    "$0" --task
    check_builds
    ;;
  *)
    echo "Usage: $0 [--secrets|--arch|--deps|--privacy-manifests|--file-size|--focus-rings|--xcode-security|--watch-privacy|--builds|--fast|--task|--full]" >&2
    exit 2
    ;;
esac
