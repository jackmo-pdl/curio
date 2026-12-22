#!/usr/bin/env bash
set -euo pipefail

# Xcode Cloud runs ci_scripts with CWD = <repo>/ci_scripts; always jump to the repo root.
REPO_ROOT="${CI_PRIMARY_REPOSITORY_PATH:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
cd "$REPO_ROOT"

echo "==> [Xcode Cloud] ci_pre_xcodebuild.sh"
echo "    Scheme: ${CI_XCODE_SCHEME:-local} | Action: ${CI_XCODEBUILD_ACTION:-local} | CI_BUILD_NUMBER: ${CI_BUILD_NUMBER:-unset}"

# Stamp CI_BUILD_NUMBER across Curio, CurioiOS, and all 4 embedded Share/Widget extensions
# in lockstep so App Store Connect never rejects an archive with ITMS-90473 CFBundleVersion mismatch.
if [[ -n "${CI_BUILD_NUMBER:-}" ]]; then
  if [[ ! "${CI_BUILD_NUMBER}" =~ ^[0-9]+$ ]]; then
    echo "Error: CI_BUILD_NUMBER ('${CI_BUILD_NUMBER}') is not a positive integer." >&2
    exit 1
  fi

  echo "==> Synchronizing CURRENT_PROJECT_VERSION = ${CI_BUILD_NUMBER} across all 6 app & extension targets..."
  python3 - "${CI_BUILD_NUMBER}" <<'PY'
import pathlib, re, sys

build_num = sys.argv[1]
pbxproj = pathlib.Path("Curio.xcodeproj/project.pbxproj")
yml = pathlib.Path("project.yml")

pbx_text = pbxproj.read_text(encoding="utf-8")
pbx_updated, pbx_count = re.subn(
    r"CURRENT_PROJECT_VERSION = [0-9]+;",
    f"CURRENT_PROJECT_VERSION = {build_num};",
    pbx_text,
)
if pbx_count == 0:
    raise SystemExit("Error: No CURRENT_PROJECT_VERSION entries found in Curio.xcodeproj/project.pbxproj")
pbxproj.write_text(pbx_updated, encoding="utf-8")

if yml.is_file():
    yml_text = yml.read_text(encoding="utf-8")
    yml_updated = re.sub(
        r'CURRENT_PROJECT_VERSION:\s*"[0-9]+"',
        f'CURRENT_PROJECT_VERSION: "{build_num}"',
        yml_text,
    )
    yml.write_text(yml_updated, encoding="utf-8")

print(f"    Updated {pbx_count} CURRENT_PROJECT_VERSION entries to {build_num}.")
PY
fi

echo "==> [Xcode Cloud] ci_pre_xcodebuild.sh complete."
