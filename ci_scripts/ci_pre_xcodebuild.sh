#!/usr/bin/env bash
set -euo pipefail

# Xcode Cloud runs ci_scripts with CWD = <repo>/ci_scripts; always jump to the repo root.
REPO_ROOT="${CI_PRIMARY_REPOSITORY_PATH:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
cd "$REPO_ROOT"

echo "==> [Xcode Cloud] ci_pre_xcodebuild.sh"
echo "    Scheme: ${CI_XCODE_SCHEME:-local} | Action: ${CI_XCODEBUILD_ACTION:-local} | CI_BUILD_NUMBER: ${CI_BUILD_NUMBER:-unset} | CI_TAG: ${CI_TAG:-none}"

# Resolve the highest build number across CI_BUILD_NUMBER, CI_TAG (vX.Y.Z-b<N>), and project.yml
# so Xcode Cloud never stamps a CFBundleVersion lower than the already-uploaded App Store floor,
# and synchronizes all 6 app + Share/Widget extension targets to prevent ITMS-90473 mismatches.
if [[ -n "${CI_BUILD_NUMBER:-}" || -n "${CI_TAG:-}" ]]; then
  python3 - "${CI_BUILD_NUMBER:-0}" "${CI_TAG:-}" <<'PY'
import pathlib, re, sys

ci_num_raw, ci_tag = sys.argv[1], sys.argv[2]
ci_num = int(ci_num_raw) if ci_num_raw.isdigit() else 0

tag_num = 0
m_tag = re.search(r"-b([0-9]+)$", ci_tag)
if m_tag:
    tag_num = int(m_tag.group(1))

pbxproj = pathlib.Path("Curio.xcodeproj/project.pbxproj")
yml = pathlib.Path("project.yml")

repo_num = 0
if yml.is_file():
    m_yml = re.search(r'CURRENT_PROJECT_VERSION:\s*"([0-9]+)"', yml.read_text(encoding="utf-8"))
    if m_yml:
        repo_num = int(m_yml.group(1))

effective_build = max(ci_num, tag_num, repo_num, 1)

pbx_text = pbxproj.read_text(encoding="utf-8")
pbx_updated, pbx_count = re.subn(
    r"CURRENT_PROJECT_VERSION = [0-9]+;",
    f"CURRENT_PROJECT_VERSION = {effective_build};",
    pbx_text,
)
if pbx_count == 0:
    raise SystemExit("Error: No CURRENT_PROJECT_VERSION entries found in Curio.xcodeproj/project.pbxproj")
pbxproj.write_text(pbx_updated, encoding="utf-8")

if yml.is_file():
    yml_text = yml.read_text(encoding="utf-8")
    yml_updated = re.sub(
        r'CURRENT_PROJECT_VERSION:\s*"[0-9]+"',
        f'CURRENT_PROJECT_VERSION: "{effective_build}"',
        yml_text,
    )
    yml.write_text(yml_updated, encoding="utf-8")

print(
    f"==> Synchronized {pbx_count} CURRENT_PROJECT_VERSION entries to {effective_build} "
    f"(ci={ci_num}, tag={tag_num}, repo={repo_num})."
)
PY
fi

echo "==> [Xcode Cloud] ci_pre_xcodebuild.sh complete."
