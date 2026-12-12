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

  if [[ "$hits" -gt 0 ]]; then
    echo "check_constraints [secrets]: FAILED ($hits file(s) matched secret pattern)" >&2
    return 1
  fi
  echo "check_constraints [secrets]: clean"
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

check_watch_privacy() {
  # 1. Never call plaintext WCSession sendMessage(_:replyHandler:) / transferUserInfo([String: Any]) with raw model dicts;
  #    enforce binary/envelope framing in Watch session bridges if CurioWatch exists.
  if [[ -d "CurioWatch" ]]; then
    if grep -rnE '\.sendMessage\s*\(\s*\[' CurioWatch CurioiOS 2>/dev/null; then
      echo "check_constraints [watch-privacy]: FAILED — plaintext dictionary WCSession.sendMessage([...) is forbidden; use sealed Data frames" >&2
      return 1
    fi
    if ! grep -rq 'privacySensitive' CurioWatch CurioWatchWidgets 2>/dev/null; then
      echo "check_constraints [watch-privacy]: FAILED — CurioWatch/CurioWatchWidgets must include .privacySensitive() redaction" >&2
      return 1
    fi
  fi
  echo "check_constraints [watch-privacy]: clean"
}

check_builds() {
  echo "check_constraints [builds]: Building Curio (macOS)..."
  xcodebuild -project Curio.xcodeproj -scheme Curio -configuration Debug -destination 'platform=macOS' CODE_SIGN_IDENTITY="-" CODE_SIGNING_REQUIRED=NO CODE_SIGNING_ALLOWED=NO -quiet build

  echo "check_constraints [builds]: Building CurioiOS (iOS Simulator)..."
  xcodebuild -project Curio.xcodeproj -scheme CurioiOS -configuration Debug -destination 'generic/platform=iOS Simulator' CODE_SIGN_IDENTITY="-" CODE_SIGNING_REQUIRED=NO CODE_SIGNING_ALLOWED=NO -quiet build

  if xcodebuild -project Curio.xcodeproj -list | grep -q "CurioWatch"; then
    echo "check_constraints [builds]: Building CurioWatch (watchOS Simulator + device)..."
    xcodebuild -project Curio.xcodeproj -scheme CurioWatch -configuration Debug -destination 'generic/platform=watchOS Simulator' CODE_SIGN_IDENTITY="-" CODE_SIGNING_REQUIRED=NO CODE_SIGNING_ALLOWED=NO -quiet build
    xcodebuild -project Curio.xcodeproj -scheme CurioWatch -configuration Debug -destination 'generic/platform=watchOS' CODE_SIGN_IDENTITY="-" CODE_SIGNING_REQUIRED=NO CODE_SIGNING_ALLOWED=NO -quiet build
  fi
  echo "check_constraints [builds]: clean"
}

case "$MODE" in
  --secrets) check_secrets ;;
  --arch) check_arch ;;
  --deps) check_deps ;;
  --watch-privacy) check_watch_privacy ;;
  --builds) check_builds ;;
  --fast)
    node scripts/floor-guard.mjs --base a2de259eb2821d2a04962eca5ec9c9a568d346c8
    check_secrets
    check_arch
    check_deps
    check_watch_privacy
    ;;
  --task)
    "$0" --fast
    swift test --package-path Packages/CurioCore
    ;;
  --full)
    "$0" --task
    check_builds
    ;;
  *)
    echo "Usage: $0 [--secrets|--arch|--deps|--watch-privacy|--builds|--fast|--task|--full]" >&2
    exit 2
    ;;
esac
