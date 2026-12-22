#!/usr/bin/env bash
set -euo pipefail

# Xcode Cloud runs ci_scripts with CWD = <repo>/ci_scripts; always jump to the repo root.
REPO_ROOT="${CI_PRIMARY_REPOSITORY_PATH:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
cd "$REPO_ROOT"

echo "==> [Xcode Cloud] ci_post_clone.sh starting in ${REPO_ROOT}"
echo "    Xcode version: $(xcodebuild -version | tr '\n' ' ')"

# 1. Ensure Enhanced Security v2 arm64e SwiftPM workspace settings exist on clean clones.
WS_SETTINGS="Curio.xcodeproj/project.xcworkspace/xcshareddata/WorkspaceSettings.xcsettings"
if [[ ! -f "$WS_SETTINGS" ]]; then
  echo "==> Writing missing ${WS_SETTINGS}..."
  mkdir -p "$(dirname "$WS_SETTINGS")"
  cat > "$WS_SETTINGS" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>iOSPackagesShouldBuildARM64e</key>
	<true/>
	<key>macOSPackagesShouldBuildARM64e</key>
	<true/>
</dict>
</plist>
EOF
fi

# 2. Run Curio architectural, security, privacy manifest, and App Store compliance guardrails.
if command -v node >/dev/null 2>&1; then
  echo "==> Running full fast constraint suite (including floor-guard)..."
  bash scripts/check_constraints.sh --fast
else
  echo "==> Running native macOS architectural, security, and App Store compliance checks..."
  for check_flag in \
    --secrets \
    --arch \
    --deps \
    --privacy-manifests \
    --file-size \
    --focus-rings \
    --known-issues \
    --xcode-security \
    --watch-privacy \
    --appstore-compliance; do
    bash scripts/check_constraints.sh "$check_flag"
  done
fi

# 3. Only run full CurioCore tests in post-clone when Node.js is available on the host
# (CURIO-026 validates web-image-worker.js via Node; stock Xcode Cloud VMs omit Node).
if command -v node >/dev/null 2>&1 && [[ "${CURIO_RUN_POST_CLONE_CORE_TESTS:-0}" == "1" ]]; then
  echo "==> Running CurioCore Swift 6 package test gate..."
  swift test --package-path Packages/CurioCore
fi

echo "==> [Xcode Cloud] ci_post_clone.sh passed cleanly."
