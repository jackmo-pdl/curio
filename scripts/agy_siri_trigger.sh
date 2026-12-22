#!/usr/bin/env bash
set -euo pipefail

# Antigravity CLI trigger for macOS Siri / Menu Bar Shortcuts.
#
# Usage:
#   bash scripts/agy_siri_trigger.sh commit-publish [optional note] [--dry-run|--foreground|--interactive]
#   bash scripts/agy_siri_trigger.sh ship-release   [optional note] [--dry-run|--foreground|--interactive]
#   bash scripts/agy_siri_trigger.sh status

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

export PATH="$HOME/.gemini/bin:/opt/homebrew/bin:/usr/local/bin:$HOME/.local/bin:/usr/bin:/bin:/usr/sbin:/sbin:${PATH:-}"

LOG_DIR="$HOME/Library/Logs/CurioAntigravity"
LOCK_FILE="$LOG_DIR/active.lock"
LATEST_LOG="$LOG_DIR/latest.log"
mkdir -p "$LOG_DIR"

notify_macos() {
  local title="$1"
  local subtitle="$2"
  local body="$3"
  local sound="${4:-Glass}"
  /usr/bin/osascript - "$title" "$subtitle" "$body" "$sound" >/dev/null 2>&1 <<'APPLESCRIPT' || true
on run argv
  set notifTitle to item 1 of argv
  set notifSub to item 2 of argv
  set notifBody to item 3 of argv
  set notifSound to item 4 of argv
  display notification notifBody with title notifTitle subtitle notifSub sound name notifSound
end run
APPLESCRIPT
}

resolve_agy_bin() {
  if [[ -n "${AGY_BIN:-}" && -x "${AGY_BIN}" ]]; then
    printf '%s\n' "$AGY_BIN"
    return 0
  fi
  local candidate
  for candidate in \
    "$HOME/.gemini/bin/agy" \
    "$(command -v agy 2>/dev/null || true)" \
    "/opt/homebrew/bin/agy" \
    "/usr/local/bin/agy" \
    "$HOME/.local/bin/agy"; do
    if [[ -n "$candidate" && -x "$candidate" ]]; then
      printf '%s\n' "$candidate"
      return 0
    fi
  done
  return 1
}

ACTION="${1:-}"
if [[ -z "$ACTION" ]]; then
  echo "Usage: $0 <commit-publish|ship-release|status> [note] [--dry-run|--foreground|--interactive]" >&2
  exit 2
fi
shift || true

DRY_RUN=0
RUN_MODE="background"
USER_NOTE=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --dry-run)
      DRY_RUN=1
      ;;
    --foreground)
      RUN_MODE="foreground"
      ;;
    --interactive)
      RUN_MODE="interactive"
      ;;
    *)
      if [[ -z "$USER_NOTE" ]]; then
        USER_NOTE="$1"
      else
        USER_NOTE="$USER_NOTE $1"
      fi
      ;;
  esac
  shift
done

if [[ -z "$USER_NOTE" && ! -t 0 ]]; then
  STDIN_NOTE="$(cat | tr '\n' ' ' | sed -E 's/^[[:space:]]+//; s/[[:space:]]+$//')"
  if [[ -n "$STDIN_NOTE" ]]; then
    USER_NOTE="$STDIN_NOTE"
  fi
fi

check_active_lock() {
  if [[ -f "$LOCK_FILE" ]]; then
    local existing_pid existing_action
    existing_pid="$(awk -F'|' 'NR==1 {print $1}' "$LOCK_FILE" 2>/dev/null || true)"
    existing_action="$(awk -F'|' 'NR==1 {print $2}' "$LOCK_FILE" 2>/dev/null || true)"
    if [[ -n "$existing_pid" && "$existing_pid" =~ ^[0-9]+$ ]] && kill -0 "$existing_pid" 2>/dev/null; then
      echo "Antigravity is already running '${existing_action:-task}' (PID ${existing_pid}). Check: $LATEST_LOG"
      return 0
    fi
    rm -f "$LOCK_FILE"
  fi
  return 1
}

if [[ "$ACTION" == "status" ]]; then
  if active_msg="$(check_active_lock)"; then
    echo "$active_msg"
  else
    echo "Idle (no active Curio Antigravity Shortcut run)."
  fi
  if [[ -f "$LATEST_LOG" ]]; then
    echo "--- Latest Log ($LATEST_LOG) ---"
    tail -n 20 "$LATEST_LOG"
  fi
  exit 0
fi

case "$ACTION" in
  commit-publish|ship-release) ;;
  *)
    echo "Error: Unknown action '$ACTION'. Expected commit-publish, ship-release, or status." >&2
    exit 2
    ;;
esac

AGY_PATH="$(resolve_agy_bin || true)"
if [[ -z "$AGY_PATH" ]]; then
  err_msg="Could not find 'agy' CLI in ~/.gemini/bin or PATH."
  notify_macos "Curio Antigravity Error" "CLI Missing" "$err_msg" "Basso"
  echo "Error: $err_msg" >&2
  exit 1
fi

if active_msg="$(check_active_lock)"; then
  notify_macos "Curio Antigravity Busy" "Run Already Active" "$active_msg" "Purr"
  echo "$active_msg"
  exit 0
fi

NOTE_CLAUSE=""
if [[ -n "$USER_NOTE" ]]; then
  NOTE_CLAUSE=" User note from Siri Shortcut: \"${USER_NOTE}\"."
fi

if [[ "$ACTION" == "commit-publish" ]]; then
  SHORT_TITLE="Commit & Publish Curio"
  START_MSG="Alerted Antigravity: verifying checks, committing changes, and pushing GitHub + website."
  PROMPT="Siri Shortcut alert triggered: COMMIT & PUBLISH CURIO.${NOTE_CLAUSE}
Execute this workflow non-interactively in ${ROOT_DIR}:
1. Inspect \`git status\` and \`git diff --stat\`. If there are no uncommitted tracked/relevant changes and local \`main\` is ahead of \`origin/main\`, push \`HEAD:main\`; if everything is already clean and pushed, report that concisely.
2. Run \`bash scripts/check_constraints.sh --task\` to verify all architectural, security, App Store compliance, and CurioCore tests pass. Do not weaken CONSTRAINTS.md.
3. Update \`CHANGELOG.md\` (under \`## [Unreleased]\`) and \`tasks/todo.md\` if needed so the pending changes are cleanly documented, while leaving untracked secrets or build artifacts untouched.
4. Stage the intended changes cleanly, commit on \`main\` with a clear descriptive commit message, and run \`git push origin HEAD:main\` so GitHub and the Cloudflare Pages \`website/\` deployment are updated.
5. Reply with a single concise 1-2 sentence summary including the pushed commit SHA and what was published."
else
  SHORT_TITLE="Ship Curio Build (ASC + Xcode)"
  START_MSG="Alerted Antigravity: cutting next build, updating GitHub & website, uploading to ASC/TestFlight, and pulling archives into Xcode."
  PROMPT="Siri Shortcut alert triggered: SHIP FULL CURIO BUILD TO ASC, TESTFLIGHT, GITHUB, WEBSITE & XCODE.${NOTE_CLAUSE}
Execute the complete Curio release workflow non-interactively in ${ROOT_DIR} following AGENTS.md and CONSTRAINTS.md:
1. Read \`project.yml\` and recent \`v*-b*\` Git tags to determine \`MARKETING_VERSION\` (keep current version unless user note specifies a new one) and pick the next integer \`BUILD_NUMBER\` strictly higher than both \`CURRENT_PROJECT_VERSION\` and all existing \`v*-b<N>\` tags.
2. Follow the Every New Build Rule in AGENTS.md: promote \`## [Unreleased]\` and update \`CHANGELOG.md\`, \`marketing/changelog-macos.md\`, \`marketing/changelog-ios.md\`, \`marketing/brand-messaging-guide.md\`, \`marketing/app-store-aso-kit.md\`, \`marketing/ios-app-store-aso-kit.md\`, \`README.md\`, \`website/index.html\`, \`website/download.html\`, and \`tasks/todo.md\` to document \`v<VERSION>\` (Build \`<BUILD>\`).
3. Run \`bash scripts/cut_build.sh <VERSION> <BUILD>\` to bump \`project.yml\` and \`scripts/asc_sync_ios.py\`, regenerate \`Curio.xcodeproj\`, pass \`bash scripts/check_constraints.sh --task\`, commit, stamp immutable annotated tag \`v<VERSION>-b<BUILD>\`, and push \`main\` + tag to GitHub (updating GitHub, deploying \`website/\`, and triggering Xcode Cloud).
4. Run \`zsh scripts/build_appstore.sh --upload-all --open-xcode\` to archive both \`CurioiOS\` and \`Curio\` in \`AppStoreRelease\`, copy both signed \`.xcarchive\` bundles into \`~/Library/Developer/Xcode/Archives/<YYYY-MM-DD>/\`, upload both builds to App Store Connect & TestFlight, and open the project + Archives Organizer in Xcode.
5. If \`ASC_ISSUER_ID\` or an \`AuthKey_*.p8\` file in \`~/.appstoreconnect/private_keys\` is present, also run \`python3 scripts/asc_sync_ios.py --platform all --skip-screenshots --build-number <BUILD>\` to sync App Store Connect What's New metadata.
6. Reply with a single concise 1-2 sentence summary stating the shipped version, build number, Git tag, ASC/TestFlight upload status, and Xcode Organizer registration."
fi

SCOPED_SETTINGS="$(cat <<EOF
{"permissions":{"allow":["command(git)","command(bash)","command(zsh)","command(python3)","command(xcodegen)","command(xcodebuild)","command(swift)","command(node)","command(npx)","command(cp)","command(mkdir)","command(ls)","command(rm)","command(open)","command(xed)","command(osascript)","command(plutil)","command(codesign)","read_file($HOME/Library/Developer/Xcode/Archives)","write_file($HOME/Library/Developer/Xcode/Archives)","read_file($HOME/.appstoreconnect)"]}}
EOF
)"

if [[ "$DRY_RUN" -eq 1 ]]; then
  echo "[DRY RUN] Action: $ACTION ($SHORT_TITLE)"
  echo "[DRY RUN] Repository: $ROOT_DIR"
  echo "[DRY RUN] Antigravity CLI: $AGY_PATH ($("$AGY_PATH" --version 2>/dev/null || echo unknown))"
  echo "[DRY RUN] Auth: $("$AGY_PATH" login --status 2>&1 || echo unverified)"
  echo "[DRY RUN] Log directory: $LOG_DIR"
  exit 0
fi

TIMESTAMP="$(date '+%Y%m%d-%H%M%S')"
RUN_LOG="$LOG_DIR/${ACTION}-${TIMESTAMP}.log"

if [[ "$RUN_MODE" == "interactive" ]]; then
  /usr/bin/osascript - "$ROOT_DIR" "$AGY_PATH" "$PROMPT" <<'APPLESCRIPT'
on run argv
  set repoDir to item 1 of argv
  set agyBin to item 2 of argv
  set initPrompt to item 3 of argv
  set shellCmd to "cd " & quoted form of repoDir & " && " & quoted form of agyBin & " -i " & quoted form of initPrompt
  tell application "Terminal"
    activate
    do script shellCmd
  end tell
end run
APPLESCRIPT
  echo "Opened live Antigravity CLI session in Terminal for: $SHORT_TITLE"
  exit 0
fi

run_worker() {
  local worker_pid="$$"
  printf '%s|%s|%s\n' "$worker_pid" "$ACTION" "$TIMESTAMP" > "$LOCK_FILE"
  ln -sf "$RUN_LOG" "$LATEST_LOG"
  trap 'rm -f "$LOCK_FILE"' EXIT

  {
    echo "=== Curio Antigravity Shortcut Trigger ==="
    echo "Started: $(date -Iseconds)"
    echo "Action:  $ACTION ($SHORT_TITLE)"
    echo "Repo:    $ROOT_DIR"
    echo "CLI:     $AGY_PATH"
    [[ -n "$USER_NOTE" ]] && echo "Note:    $USER_NOTE"
    echo "=========================================="
  } >> "$RUN_LOG"

  local raw_json="$LOG_DIR/${ACTION}-${TIMESTAMP}.json"
  local exit_code=0
  "$AGY_PATH" -p "$PROMPT" \
    --settings "$SCOPED_SETTINGS" \
    --output-format json \
    --print-timeout 45m \
    > "$raw_json" 2>> "$RUN_LOG" || exit_code=$?

  local summary=""
  local conv_id=""
  local status_val=""
  if [[ -s "$raw_json" ]]; then
    read -r status_val conv_id summary < <(python3 - "$raw_json" <<'PY' 2>/dev/null || true
import json, pathlib, sys
p = pathlib.Path(sys.argv[1])
try:
    data = json.loads(p.read_text(encoding="utf-8").strip().splitlines()[-1])
    status = str(data.get("status", "UNKNOWN"))
    cid = str(data.get("conversation_id", "-"))
    resp = (data.get("response") or data.get("error") or "").strip().replace("\n", " ")
    if len(resp) > 180:
        resp = resp[:177] + "..."
    print(f"{status}\t{cid}\t{resp}")
except Exception:
    pass
PY
    )
    # Re-parse cleanly with tab delimiter so spaces in summary stay intact
    IFS=$'\t' read -r status_val conv_id summary < <(python3 - "$raw_json" <<'PY' 2>/dev/null || true
import json, pathlib, sys
p = pathlib.Path(sys.argv[1])
try:
    data = json.loads(p.read_text(encoding="utf-8").strip().splitlines()[-1])
    status = str(data.get("status", "UNKNOWN")).replace("\t", " ")
    cid = str(data.get("conversation_id", "-")).replace("\t", " ")
    resp = (data.get("response") or data.get("error") or "").strip().replace("\n", " ").replace("\t", " ")
    if len(resp) > 200:
        resp = resp[:197] + "..."
    print(f"{status}\t{cid}\t{resp}")
except Exception:
    print("UNKNOWN\t-\t")
PY
    )
  fi

  {
    echo ""
    echo "Finished: $(date -Iseconds) (exit=${exit_code}, status=${status_val:-UNKNOWN}, conversation_id=${conv_id:--})"
    [[ -n "$summary" ]] && echo "Summary:  $summary"
    [[ -n "$conv_id" && "$conv_id" != "-" ]] && echo "Resume:   $AGY_PATH -r $conv_id"
  } >> "$RUN_LOG"

  if [[ "$exit_code" -eq 0 && "${status_val:-SUCCESS}" == "SUCCESS" ]]; then
    notify_macos "Curio — ${SHORT_TITLE} Complete" "Antigravity Finished" "${summary:-Completed cleanly. See $LATEST_LOG}" "Glass"
  else
    notify_macos "Curio — ${SHORT_TITLE} Failed" "Check Antigravity Log" "${summary:-Exited with code $exit_code. Log: $RUN_LOG}" "Basso"
    return "${exit_code:-1}"
  fi
}

notify_macos "Antigravity Alert Sent" "$SHORT_TITLE" "$START_MSG" "Hero"

if [[ "$RUN_MODE" == "foreground" ]]; then
  run_worker
else
  (
    run_worker
  ) </dev/null >>"$RUN_LOG" 2>&1 &
  bg_pid="$!"
  disown "$bg_pid" 2>/dev/null || true
  echo "${START_MSG} (PID ${bg_pid} • Log: ~/Library/Logs/CurioAntigravity/latest.log)"
fi
