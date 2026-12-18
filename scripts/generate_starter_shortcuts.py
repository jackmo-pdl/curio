#!/usr/bin/env python3
"""
Generates and Apple-signs (.shortcut AEA1 format via /usr/bin/shortcuts sign)
starter Shortcut files for Curio's modular AppIntents categories plus 8 multi-step
Showcase Workflows & cross-app iPhone Personal Automation recipes.
"""

import os
import plistlib
import subprocess
import tempfile
import time
import uuid

BUNDLE_ID = "com.curiodb.app"
APP_NAME = "Curio"
TEAM_ID = "52ZFU5Q53N"

# (intent_identifier, friendly_shortcut_name, start_color_int)
SHORTCUT_SPECS = [
    ("CurioFindCollectionsIntent", "Find Collections in Curio", 946986751),
    ("CurioFindDocumentsIntent", "Find Documents in Curio", 946986751),
    ("CurioFindListsIntent", "Find Lists in Curio", 946986751),
    ("CurioFindSummariesIntent", "Find Summaries in Curio", 4271458815),
    ("CurioFindViewsIntent", "Find Views in Curio", 946986751),
    ("CurioCreateCollectionIntent", "Create Collection in Curio", 463140863),
    ("CurioUpsertCollectionFieldIntent", "Add or Configure Field in Curio", 463140863),
    ("CurioAddDocumentIntent", "Add Document in Curio", 463140863),
    ("CurioAutoFillCatalogIntent", "Auto-Fill from Catalog in Curio", 4292093695),
    ("CurioGetDocumentsByViewIntent", "Get Documents by View in Curio", 946986751),
    ("CurioDeleteDocumentIntent", "Delete Document in Curio", 4282601983),
    ("CurioAddListIntent", "Add List in Curio", 2071128575),
    ("CurioGetDocumentValueIntent", "Get Document Field in Curio", 946986751),
    ("CurioGetDateValueIntent", "Get Date Value in Curio", 946986751),
    ("CurioGetDecimalValueIntent", "Get Decimal Value in Curio", 946986751),
    ("CurioGetImageOrFileValueIntent", "Get Image Value in Curio", 946986751),
    ("CurioGetLocationValueIntent", "Get Location in Curio", 1440408063),
    ("CurioUpdateDocumentIntent", "Update Document in Curio", 463140863),
    ("CurioUpdateValuesWithDictionaryIntent", "Update Values with Dictionary in Curio", 463140863),
    ("CurioAttachImageValueIntent", "Set Image Field in Curio", 4292093695),
    ("CurioCalculateSummaryIntent", "Calculate Summary in Curio", 4271458815),
    ("CurioSyncSpreadsheetIntent", "Sync Spreadsheet into Curio", 1440408063),
    ("CurioExportSpreadsheetIntent", "Export Spreadsheet from Curio", 1440408063),
    ("CurioOpenCollectionIntent", "Open Collection in Curio", 2071128575),
    ("CurioOpenCollectionMapIntent", "Open Collection Map in Curio", 1440408063),
    ("CurioOpenDocumentFormIntent", "Open New Document Form in Curio", 463140863),
    ("CurioOpenDocumentIntent", "Open Document in Curio", 2071128575),
]


def det_uuid(seed: str) -> str:
    return str(uuid.uuid5(uuid.NAMESPACE_DNS, f"com.curiodb.shortcuts.{seed}")).upper()


def action_output_token(out_uuid: str, out_name: str, aggrandizements: list = None) -> dict:
    tok = {
        "Type": "ActionOutput",
        "OutputUUID": out_uuid,
        "OutputName": out_name,
    }
    if aggrandizements:
        tok["Aggrandizements"] = aggrandizements
    return tok


def current_date_token() -> dict:
    return {
        "Type": "CurrentDate",
        "Aggrandizements": [
            {
                "Type": "WFDateFormatVariableAggrandizement",
                "WFDateFormatStyle": "ISO 8601",
                "WFISO8601IncludeTime": False,
            }
        ],
    }


def shortcut_input_token() -> dict:
    return {"Type": "ExtensionInput"}


def build_token_string(parts: list) -> dict:
    out_chars = []
    attachments = {}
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


def token_attachment(out_uuid: str, out_name: str, aggrandizements: list = None) -> dict:
    return {
        "Value": action_output_token(out_uuid, out_name, aggrandizements),
        "WFSerializationType": "WFTextTokenAttachment",
    }


def curio_action(intent_id: str, extra_params: dict = None, action_uuid: str = None) -> dict:
    params = {
        "AppIntentDescriptor": {
            "AppIntentIdentifier": intent_id,
            "BundleIdentifier": BUNDLE_ID,
            "Name": APP_NAME,
            "TeamIdentifier": TEAM_ID,
        }
    }
    if extra_params:
        params.update(extra_params)
    if action_uuid:
        params["UUID"] = action_uuid
    return {
        "WFWorkflowActionIdentifier": f"{BUNDLE_ID}.{intent_id}",
        "WFWorkflowActionParameters": params,
    }


def comment_action(text: str) -> dict:
    return {
        "WFWorkflowActionIdentifier": "is.workflow.actions.comment",
        "WFWorkflowActionParameters": {
            "WFCommentActionText": text,
        },
    }


def build_showcase_workflows() -> list[tuple[str, int, list[dict], list[str]]]:
    """Returns (shortcut_title, color_int, actions, workflow_types) for the 8 Showcase Workflows."""
    workflows = []

    # 1. Water Habit Tracker in Curio
    w_list_id = det_uuid("water.list")
    w_pick_id = det_uuid("water.pick")
    w_add_id = det_uuid("water.add")
    w_sum_id = det_uuid("water.sum")
    workflows.append((
        "Water Habit Tracker in Curio",
        463140863,
        [
            comment_action(
                "Water Habit Tracker: Create 'Water & Habit Log' in Curio, then tap Collection in steps 4 & 5 once to connect it. Tip: You can also drop Apple Health's 'Log Health Sample (Dietary Water)' right after step 4 using Chosen Item."
            ),
            {
                "WFWorkflowActionIdentifier": "is.workflow.actions.list",
                "WFWorkflowActionParameters": {
                    "WFItems": ["8", "12", "16", "24", "32"],
                    "UUID": w_list_id,
                },
            },
            {
                "WFWorkflowActionIdentifier": "is.workflow.actions.choosefromlist",
                "WFWorkflowActionParameters": {
                    "WFChooseFromListActionPrompt": "How many ounces of water?",
                    "WFInput": token_attachment(w_list_id, "List"),
                    "UUID": w_pick_id,
                },
            },
            curio_action(
                "CurioAddDocumentIntent",
                {
                    "title": build_token_string([
                        "Water (",
                        action_output_token(w_pick_id, "Chosen Item"),
                        " oz)",
                    ]),
                    "fieldsInput": build_token_string([
                        "Amount (oz) = ",
                        action_output_token(w_pick_id, "Chosen Item"),
                        "\nBeverage = Water\nLogged At = ",
                        current_date_token(),
                        "\nSource = Apple Shortcuts",
                    ]),
                },
                w_add_id,
            ),
            curio_action(
                "CurioCalculateSummaryIntent",
                {
                    "metric": "sum",
                    "fieldName": "Amount (oz)",
                },
                w_sum_id,
            ),
            {
                "WFWorkflowActionIdentifier": "is.workflow.actions.notification",
                "WFWorkflowActionParameters": {
                    "WFNotificationActionTitle": "Hydration Logged in Curio",
                    "WFNotificationActionBody": build_token_string([
                        "+",
                        action_output_token(w_pick_id, "Chosen Item"),
                        " oz logged • Total Intake: ",
                        action_output_token(w_sum_id, "Result"),
                        " oz",
                    ]),
                },
            },
        ],
        ["NCWidget", "Watch"],
    ))

    # 2. Smart Home Away & Vault Lock in Curio
    sh_lock_id = det_uuid("smarthome.lock")
    sh_add_id = det_uuid("smarthome.add")
    workflows.append((
        "Smart Home Away & Vault Lock in Curio",
        1440408063,
        [
            comment_action(
                "Smart Home Away & Vault Lock: Pair with iPhone Automation -> 'When I Leave Home' or 'Wind Down Begins' (Run Immediately). Optional: add Apple Home's 'Control My Home' scene right below this note."
            ),
            curio_action("CurioLockVaultsIntent", action_uuid=sh_lock_id),
            curio_action(
                "CurioAddDocumentIntent",
                {
                    "title": "Home Away & Vaults Locked",
                    "fieldsInput": build_token_string([
                        "Date = ",
                        current_date_token(),
                        "\nBody = Protected Curio collections locked via Smart Home Away workflow.",
                    ]),
                },
                sh_add_id,
            ),
            {
                "WFWorkflowActionIdentifier": "is.workflow.actions.notification",
                "WFWorkflowActionParameters": {
                    "WFNotificationActionTitle": "Smart Home Away Armed",
                    "WFNotificationActionBody": "Protected Curio vaults locked and departure event logged.",
                },
            },
        ],
        ["NCWidget", "Watch"],
    ))

    # 3. Smart Home Battery & Matter Lookup in Curio (uses precision Update Field Value)
    bat_find_id = det_uuid("battery.find")
    bat_pick_id = det_uuid("battery.pick")
    bat_upd_id = det_uuid("battery.update")
    workflows.append((
        "Smart Home Battery & Matter Lookup in Curio",
        4292093695,
        [
            comment_action(
                "Smart Home Battery & Matter Code Lookup: Tap Collection in step 2 once to pick 'Smart Home & Matter'. Stamps Last Battery Swap to today (resetting Days Since Battery Swap & Battery Health to Good) and opens the card for QR & encrypted Matter PIN."
            ),
            curio_action(
                "CurioFindDocumentsIntent",
                {"limit": 50},
                bat_find_id,
            ),
            {
                "WFWorkflowActionIdentifier": "is.workflow.actions.choosefromlist",
                "WFWorkflowActionParameters": {
                    "WFChooseFromListActionPrompt": "Which Smart Home / Matter device?",
                    "WFInput": token_attachment(bat_find_id, "Documents"),
                    "UUID": bat_pick_id,
                },
            },
            curio_action(
                "CurioSetSingleFieldValueIntent",
                {
                    "document": token_attachment(bat_pick_id, "Chosen Item"),
                    "fieldName": "Last Battery Swap",
                    "value": build_token_string([current_date_token()]),
                },
                bat_upd_id,
            ),
            curio_action(
                "CurioOpenDocumentIntent",
                {
                    "document": token_attachment(bat_upd_id, "Document"),
                },
            ),
        ],
        ["NCWidget", "Watch"],
    ))

    # 4. Save Matter QR Sticker Photo to Curio (Photos -> Set Image Field or Cover)
    qr_find_id = det_uuid("qr.find")
    qr_pick_id = det_uuid("qr.pick")
    qr_photo_id = det_uuid("qr.photo")
    qr_attach_id = det_uuid("qr.attach")
    workflows.append((
        "Save Matter QR Sticker Photo to Curio",
        463140863,
        [
            comment_action(
                "Save Matter QR Sticker Photo: Tap Collection in step 2 once to select 'Smart Home & Matter'. Picks a device, chooses your QR sticker photo from Photos, scrubs EXIF location metadata, and saves it offline to 'Setup Sticker / QR Photo'."
            ),
            curio_action(
                "CurioFindDocumentsIntent",
                {"limit": 50},
                qr_find_id,
            ),
            {
                "WFWorkflowActionIdentifier": "is.workflow.actions.choosefromlist",
                "WFWorkflowActionParameters": {
                    "WFChooseFromListActionPrompt": "Attach Matter QR sticker to which device?",
                    "WFInput": token_attachment(qr_find_id, "Documents"),
                    "UUID": qr_pick_id,
                },
            },
            {
                "WFWorkflowActionIdentifier": "is.workflow.actions.selectphoto",
                "WFWorkflowActionParameters": {
                    "WFSelectMultiplePhotos": False,
                    "UUID": qr_photo_id,
                },
            },
            curio_action(
                "CurioAttachImageValueIntent",
                {
                    "document": token_attachment(qr_pick_id, "Chosen Item"),
                    "imageFile": token_attachment(qr_photo_id, "Photos"),
                    "fieldName": "Setup Sticker / QR Photo",
                },
                qr_attach_id,
            ),
            curio_action(
                "CurioOpenDocumentIntent",
                {
                    "document": token_attachment(qr_attach_id, "Document"),
                },
            ),
        ],
        ["NCWidget", "ActionExtension"],
    ))

    # 5. Auto-Log iPhone Trigger Event to Curio
    trig_add_id = det_uuid("trigger.add")
    trig_sum_id = det_uuid("trigger.sum")
    workflows.append((
        "Auto-Log iPhone Trigger Event to Curio",
        4271458815,
        [
            comment_action(
                "Universal iPhone Trigger Logger: In Shortcuts -> Automation, pick Transaction (Apple Pay), Message/Email containing 'Receipt' or 'Order', NFC, CarPlay, Focus, or Charger -> 'Run Immediately' -> choose this Shortcut. Tap Collection in steps 2 & 3 once to pick your target Curio collection."
            ),
            curio_action(
                "CurioAddDocumentIntent",
                {
                    "title": build_token_string([
                        "iPhone Trigger ",
                        shortcut_input_token(),
                    ]),
                    "fieldsInput": build_token_string([
                        "Date = ",
                        current_date_token(),
                        "\nCategory = Software",
                    ]),
                },
                trig_add_id,
            ),
            curio_action(
                "CurioCalculateSummaryIntent",
                {"metric": "overview"},
                trig_sum_id,
            ),
            {
                "WFWorkflowActionIdentifier": "is.workflow.actions.notification",
                "WFWorkflowActionParameters": {
                    "WFNotificationActionTitle": "Auto-Logged to Curio",
                    "WFNotificationActionBody": build_token_string([
                        action_output_token(trig_sum_id, "Result"),
                    ]),
                },
            },
        ],
        ["NCWidget", "ActionExtension", "Watch"],
    ))

    # 6. Instant Media & ISBN Lookup into Curio
    cat_ask_id = det_uuid("catalog.ask")
    cat_fill_id = det_uuid("catalog.fill")
    workflows.append((
        "Instant Media & ISBN Lookup into Curio",
        2071128575,
        [
            comment_action(
                "Instant Catalog Lookup: Tap Collection in step 3 once to select your Books, Music & Vinyl, Movies & TV, or Video Games collection. Fetches metadata & offline cover art, then opens the card."
            ),
            {
                "WFWorkflowActionIdentifier": "is.workflow.actions.ask",
                "WFWorkflowActionParameters": {
                    "WFAskActionPrompt": "Book Title, 13-digit ISBN, Album, or Film:",
                    "WFInputType": "Text",
                    "UUID": cat_ask_id,
                },
            },
            curio_action(
                "CurioAutoFillCatalogIntent",
                {
                    "searchQuery": build_token_string([
                        action_output_token(cat_ask_id, "Provided Input"),
                    ]),
                },
                cat_fill_id,
            ),
            curio_action(
                "CurioOpenDocumentIntent",
                {
                    "document": token_attachment(cat_fill_id, "Document"),
                },
            ),
        ],
        ["NCWidget", "ActionExtension", "Watch"],
    ))

    # 7. Morning Briefing & Pinned Digest from Curio (clean comma-joined Pinned list!)
    morn_sum_id = det_uuid("morning.sum")
    morn_pin_id = det_uuid("morning.pinned")
    morn_join_id = det_uuid("morning.join")
    workflows.append((
        "Morning Briefing & Pinned Digest from Curio",
        4282601983,
        [
            comment_action(
                "Morning Briefing: Pair with iPhone Automation -> Alarm -> 'When My Wake-Up Alarm Is Stopped' (Run Immediately). Tap Collection in step 2 once to pick which collection to summarize."
            ),
            curio_action(
                "CurioCalculateSummaryIntent",
                {"metric": "overview"},
                morn_sum_id,
            ),
            curio_action(
                "CurioFindDocumentsIntent",
                {
                    "pinnedOnly": True,
                    "limit": 5,
                },
                morn_pin_id,
            ),
            {
                "WFWorkflowActionIdentifier": "is.workflow.actions.text.combine",
                "WFWorkflowActionParameters": {
                    "WFTextSeparator": "Custom",
                    "WFTextCustomSeparator": ", ",
                    "text": token_attachment(morn_pin_id, "Documents"),
                    "UUID": morn_join_id,
                },
            },
            {
                "WFWorkflowActionIdentifier": "is.workflow.actions.notification",
                "WFWorkflowActionParameters": {
                    "WFNotificationActionTitle": "Curio Morning Briefing",
                    "WFNotificationActionBody": build_token_string([
                        action_output_token(morn_sum_id, "Result"),
                        "\nPinned: ",
                        action_output_token(morn_join_id, "Combined Text"),
                    ]),
                },
            },
        ],
        ["NCWidget", "Watch"],
    ))

    # 8. Navigate to Curio Address in Apple Maps (Typed Get Location -> Apple Maps Directions!)
    map_find_id = det_uuid("maps.find")
    map_pick_id = det_uuid("maps.pick")
    map_loc_id = det_uuid("maps.loc")
    workflows.append((
        "Navigate to Curio Address in Apple Maps",
        1440408063,
        [
            comment_action(
                "Curio -> Apple Maps Directions: Tap Collection in step 2 once to choose a collection with an Address / Map field (e.g. Contacts, Venues, or Clients). Extracts the typed Directions URL and opens turn-by-turn navigation in Apple Maps."
            ),
            curio_action(
                "CurioFindDocumentsIntent",
                {"limit": 50},
                map_find_id,
            ),
            {
                "WFWorkflowActionIdentifier": "is.workflow.actions.choosefromlist",
                "WFWorkflowActionParameters": {
                    "WFChooseFromListActionPrompt": "Navigate to which saved place?",
                    "WFInput": token_attachment(map_find_id, "Documents"),
                    "UUID": map_pick_id,
                },
            },
            curio_action(
                "CurioGetLocationValueIntent",
                {
                    "document": token_attachment(map_pick_id, "Chosen Item"),
                },
                map_loc_id,
            ),
            {
                "WFWorkflowActionIdentifier": "is.workflow.actions.openurl",
                "WFWorkflowActionParameters": {
                    "WFInput": token_attachment(
                        map_loc_id,
                        "Location",
                        [
                            {
                                "Type": "WFPropertyVariableAggrandizement",
                                "PropertyName": "Directions URL",
                                "PropertyUserInfo": "directionsURL",
                            }
                        ],
                    ),
                },
            },
        ],
        ["NCWidget", "Watch"],
    ))

    return workflows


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
    raise RuntimeError(f"Failed to sign {shortcut_title}")


def main() -> None:
    repo_root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    out_dir = os.path.join(repo_root, "Curio", "Resources", "StarterShortcuts")
    os.makedirs(out_dir, exist_ok=True)

    all_jobs: list[tuple[str, int, list[dict], list[str], bool]] = []
    for intent_id, shortcut_title, color_int in SHORTCUT_SPECS:
        all_jobs.append((
            shortcut_title,
            color_int,
            [curio_action(intent_id)],
            ["NCWidget", "Watch"],
            False,
        ))

    for shortcut_title, color_int, actions, wf_types in build_showcase_workflows():
        all_jobs.append((shortcut_title, color_int, actions, wf_types, True))

    with tempfile.TemporaryDirectory() as tmp:
        for shortcut_title, color_int, actions, wf_types, force_resign in all_jobs:
            unsigned_file = os.path.join(tmp, f"{shortcut_title}.shortcut")
            signed_file = os.path.join(out_dir, f"{shortcut_title}.shortcut")

            if not force_resign and os.path.exists(signed_file) and os.path.getsize(signed_file) > 1000:
                print(f"Already signed: {signed_file} ({os.path.getsize(signed_file)} bytes)")
                continue

            workflow = {
                "WFWorkflowMinimumClientVersionString": "900",
                "WFWorkflowMinimumClientVersion": 900,
                "WFWorkflowClientVersion": "2600.0.1",
                "WFWorkflowName": shortcut_title,
                "WFWorkflowIcon": {
                    "WFWorkflowIconStartColor": color_int,
                    "WFWorkflowIconGlyphNumber": 59511,
                },
                "WFWorkflowImportQuestions": [],
                "WFWorkflowTypes": wf_types,
                "WFWorkflowInputContentItemClasses": [
                    "WFStringContentItem",
                    "WFURLContentItem",
                ],
                "WFWorkflowActions": actions,
            }

            with open(unsigned_file, "wb") as f:
                plistlib.dump(workflow, f, fmt=plistlib.FMT_BINARY)

            sign_workflow(unsigned_file, signed_file, shortcut_title)


if __name__ == "__main__":
    main()
