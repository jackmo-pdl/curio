#!/usr/bin/env python3
"""
Generates and Apple-signs (.shortcut AEA1 format via /usr/bin/shortcuts sign)
two developer Siri & Menu Bar Shortcuts on macOS that alert Antigravity CLI (`agy`)
to commit/publish Curio changes or ship a full App Store Connect + TestFlight +
GitHub + Website + Xcode Organizer release.

Output directory:
  scripts/dev-shortcuts/
    - Commit and Publish Curio.shortcut
    - Ship Curio Build.shortcut
"""

from __future__ import annotations

import os
import plistlib
import subprocess
import tempfile
import time
import uuid


def det_uuid(seed: str) -> str:
    return str(uuid.uuid5(uuid.NAMESPACE_DNS, f"com.curiodb.devshortcuts.{seed}")).upper()


def action_output_token(out_uuid: str, out_name: str) -> dict:
    return {
        "Type": "ActionOutput",
        "OutputUUID": out_uuid,
        "OutputName": out_name,
    }


def build_token_string(parts: list) -> dict:
    out_chars: list[str] = []
    attachments: dict[str, dict] = {}
    utf16_pos = 0
    for part in parts:
        if isinstance(part, str):
            out_chars.append(part)
            utf16_pos += len(part.encode("utf-16-le")) // 2
        elif isinstance(part, dict):
            attachments[f"{{{utf16_pos}, 1}}"] = part
            out_chars.append("\ufffc")
            utf16_pos += 1
    return {
        "Value": {
            "string": "".join(out_chars),
            "attachmentsByRange": attachments,
        },
        "WFSerializationType": "WFTextTokenString",
    }


def comment_action(text: str) -> dict:
    return {
        "WFWorkflowActionIdentifier": "is.workflow.actions.comment",
        "WFWorkflowActionParameters": {
            "WFCommentActionText": text,
        },
    }


def shell_shortcut_actions(
    seed: str,
    comment_text: str,
    script_body: str,
    notif_title: str,
) -> list[dict]:
    shell_uuid = det_uuid(f"{seed}.shell")
    return [
        comment_action(comment_text),
        {
            "WFWorkflowActionIdentifier": "is.workflow.actions.runshellscript",
            "WFWorkflowActionParameters": {
                "Script": script_body,
                "Shell": "/bin/zsh",
                "InputMode": "to stdin",
                "RunAsRoot": False,
                "UUID": shell_uuid,
            },
        },
        {
            "WFWorkflowActionIdentifier": "is.workflow.actions.notification",
            "WFWorkflowActionParameters": {
                "WFNotificationActionTitle": notif_title,
                "WFNotificationActionBody": build_token_string([
                    action_output_token(shell_uuid, "Shell Script Result"),
                ]),
                "WFNotificationActionSound": True,
            },
        },
    ]


def sign_workflow(unsigned_file: str, signed_file: str, shortcut_title: str) -> None:
    for attempt in range(4):
        res = subprocess.run(
            [
                "/usr/bin/shortcuts",
                "sign",
                "--mode",
                "anyone",
                "--input",
                unsigned_file,
                "--output",
                signed_file,
            ],
            capture_output=True,
            text=True,
        )
        if res.returncode == 0 and os.path.exists(signed_file) and os.path.getsize(signed_file) > 1000:
            print(f"Signed: {signed_file} ({os.path.getsize(signed_file)} bytes)")
            return
        time.sleep(1.5 * (attempt + 1))
    raise RuntimeError(f"Failed to sign '{shortcut_title}': {res.stderr.strip()}")


def main() -> None:
    repo_root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    out_dir = os.path.join(repo_root, "scripts", "dev-shortcuts")
    os.makedirs(out_dir, exist_ok=True)

    specs = [
        (
            "Commit and Publish Curio",
            463140863,   # Green
            59746,       # Checkmark / bolt glyph
            shell_shortcut_actions(
                seed="commit_publish",
                comment_text=(
                    "Siri / Menu Bar Shortcut -> Alerts Antigravity CLI (agy) to run "
                    "check_constraints.sh --task, update CHANGELOG.md [Unreleased] & tasks/todo.md, "
                    "commit cleanly on main, and push to GitHub + curiodb.app website. "
                    "Optional: set CUSTOM_NOTE below if you want to include a specific note."
                ),
                script_body=(
                    'CUSTOM_NOTE=""\n'
                    '"$HOME/Projects/CollectionsReview/scripts/agy_siri_trigger.sh" commit-publish "$CUSTOM_NOTE"'
                ),
                notif_title="Antigravity — Commit & Publish",
            ),
        ),
        (
            "Ship Curio Build",
            2071128575,  # Indigo / Purple
            59511,       # Rocket / spark glyph
            shell_shortcut_actions(
                seed="ship_release",
                comment_text=(
                    "Siri / Menu Bar Shortcut -> Alerts Antigravity CLI (agy) to bump the next build, "
                    "sync all 9 changelog/ASO/website docs, run cut_build.sh (GitHub tag + website + Xcode Cloud), "
                    "archive & upload macOS + iOS to App Store Connect & TestFlight, and pull both signed "
                    ".xcarchive builds directly into Xcode Organizer."
                ),
                script_body=(
                    'CUSTOM_NOTE=""\n'
                    '"$HOME/Projects/CollectionsReview/scripts/agy_siri_trigger.sh" ship-release "$CUSTOM_NOTE"'
                ),
                notif_title="Antigravity — Ship Curio Build",
            ),
        ),
    ]

    with tempfile.TemporaryDirectory() as tmp:
        for title, color_int, glyph_int, actions in specs:
            unsigned_path = os.path.join(tmp, f"{title}.shortcut")
            signed_path = os.path.join(out_dir, f"{title}.shortcut")

            workflow = {
                "WFWorkflowMinimumClientVersionString": "900",
                "WFWorkflowMinimumClientVersion": 900,
                "WFWorkflowClientVersion": "2600.0.1",
                "WFWorkflowName": title,
                "WFWorkflowIcon": {
                    "WFWorkflowIconStartColor": color_int,
                    "WFWorkflowIconGlyphNumber": glyph_int,
                },
                "WFWorkflowImportQuestions": [],
                "WFWorkflowTypes": ["MenuBar", "QuickActions", "NCWidget"],
                "WFWorkflowInputContentItemClasses": ["WFStringContentItem"],
                "WFWorkflowActions": actions,
            }

            with open(unsigned_path, "wb") as f:
                plistlib.dump(workflow, f, fmt=plistlib.FMT_BINARY)

            sign_workflow(unsigned_path, signed_path, title)


if __name__ == "__main__":
    main()
