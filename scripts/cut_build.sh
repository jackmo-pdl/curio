#!/usr/bin/env bash
set -euo pipefail

# One-command release cutter for Curio:
#   bash scripts/cut_build.sh <MARKETING_VERSION> <BUILD_NUMBER>
# Example:
#   bash scripts/cut_build.sh 2.9.1 37

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

if [[ $# -lt 2 ]]; then
  echo "Usage: bash scripts/cut_build.sh <MARKETING_VERSION> <BUILD_NUMBER>" >&2
  echo "Example: bash scripts/cut_build.sh 2.9.1 37" >&2
  exit 2
fi

VERSION="$1"
BUILD="$2"
TAG="v${VERSION}-b${BUILD}"

if [[ ! "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
  echo "Error: MARKETING_VERSION ('$VERSION') must match X.Y.Z (e.g. 2.9.1)." >&2
  exit 1
fi

if [[ ! "$BUILD" =~ ^[0-9]+$ ]]; then
  echo "Error: BUILD_NUMBER ('$BUILD') must be a positive integer." >&2
  exit 1
fi

if git rev-parse "$TAG" >/dev/null 2>&1; then
  echo "Error: Git tag '$TAG' already exists. Pick a higher build number." >&2
  exit 1
fi

echo "==> 1. Verifying changelogs & marketing docs reference Build ${BUILD}..."
missing_docs=()
for doc in CHANGELOG.md marketing/changelog-macos.md marketing/changelog-ios.md marketing/brand-messaging-guide.md; do
  if ! grep -q "Build \`${BUILD}\`" "$doc" && ! grep -q "Build ${BUILD}" "$doc"; then
    missing_docs+=("$doc")
  fi
done

if [[ ${#missing_docs[@]} -gt 0 ]]; then
  echo "Error: Update these files to document Build ${BUILD} before cutting the release:" >&2
  printf '  - %s\n' "${missing_docs[@]}" >&2
  exit 1
fi

echo "==> 2. Updating MARKETING_VERSION=${VERSION} and CURRENT_PROJECT_VERSION=${BUILD} in project.yml..."
python3 - "$VERSION" "$BUILD" <<'PY'
import pathlib, re, sys

ver, build = sys.argv[1], sys.argv[2]
yml = pathlib.Path("project.yml")
txt = yml.read_text(encoding="utf-8")
txt = re.sub(r'MARKETING_VERSION:\s*"[^"]+"', f'MARKETING_VERSION: "{ver}"', txt)
txt = re.sub(r'CURRENT_PROJECT_VERSION:\s*"[0-9]+"', f'CURRENT_PROJECT_VERSION: "{build}"', txt)
yml.write_text(txt, encoding="utf-8")

asc = pathlib.Path("scripts/asc_sync_ios.py")
if asc.is_file():
    atxt = asc.read_text(encoding="utf-8")
    atxt = re.sub(r'TARGET_VERSION_STRING\s*=\s*"[^"]+"', f'TARGET_VERSION_STRING = "{ver}"', atxt)
    atxt = re.sub(r'parser\.add_argument\("--build-number",\s*default="[0-9]+"\)', f'parser.add_argument("--build-number", default="{build}")', atxt)
    asc.write_text(atxt, encoding="utf-8")
PY

echo "==> 3. Regenerating Curio.xcodeproj via xcodegen..."
xcodegen generate

echo "==> 4. Running full constraint & CurioCore test suite..."
bash scripts/check_constraints.sh --task

echo "==> 5. Committing, stamping immutable Git tag ${TAG}, and pushing to GitHub..."
git add -A
if ! git diff --cached --quiet; then
  git commit -m "Release v${VERSION} (Build ${BUILD}): sync changelogs, website, docs & Xcode project"
fi
git tag -a "$TAG" -m "Curio v${VERSION} (Build ${BUILD})"
git push origin HEAD:main
git push origin "$TAG"

echo "==> Done! Curio v${VERSION} (Build ${BUILD}) is pushed to origin/main and permanently tagged as ${TAG}."
