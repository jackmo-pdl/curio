#!/usr/bin/env python3
"""
Generates and Apple-signs (.shortcut AEA1 format via /usr/bin/shortcuts sign)
starter Shortcut files for all 12 Curio AppIntents so users can click "+ Add"
inside Curio Settings to create a new Shortcut pre-populated with any action.
"""

import os
import plistlib
import subprocess
import tempfile

BUNDLE_ID = "com.curiodb.app"
APP_NAME = "Curio"
TEAM_ID = "52ZFU5Q53N"

# (intent_identifier, friendly_shortcut_name, start_color_int)
SHORTCUT_SPECS = [
    ("CurioAddDocumentIntent", "Add Document in Curio", 463140863),
    ("CurioUpdateDocumentIntent", "Update Document in Curio", 463140863),
    ("CurioAutoFillCatalogIntent", "Auto-Fill from Catalog in Curio", 4292093695),
    ("CurioDeleteDocumentIntent", "Delete Document in Curio", 4282601983),
    ("CurioFindDocumentsIntent", "Find Documents in Curio", 946986751),
    ("CurioGetDocumentValueIntent", "Get Document Field in Curio", 946986751),
    ("CurioCalculateSummaryIntent", "Calculate Summary in Curio", 4271458815),
    ("CurioSyncSpreadsheetIntent", "Sync Spreadsheet into Curio", 1440408063),
    ("CurioExportSpreadsheetIntent", "Export Spreadsheet from Curio", 1440408063),
    ("CurioCreateCollectionIntent", "Create Collection in Curio", 463140863),
    ("CurioOpenCollectionIntent", "Open Collection in Curio", 2071128575),
    ("CurioOpenDocumentIntent", "Open Document in Curio", 2071128575),
]


def main() -> None:
    repo_root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    out_dir = os.path.join(repo_root, "Curio", "Resources", "StarterShortcuts")
    os.makedirs(out_dir, exist_ok=True)

    with tempfile.TemporaryDirectory() as tmp:
        for intent_id, shortcut_title, color_int in SHORTCUT_SPECS:
            unsigned_file = os.path.join(tmp, f"{shortcut_title}.shortcut")
            signed_file = os.path.join(out_dir, f"{shortcut_title}.shortcut")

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
                "WFWorkflowTypes": ["NCWidget", "Watch"],
                "WFWorkflowInputContentItemClasses": [
                    "WFStringContentItem",
                    "WFURLContentItem",
                ],
                "WFWorkflowActions": [
                    {
                        "WFWorkflowActionIdentifier": f"{BUNDLE_ID}.{intent_id}",
                        "WFWorkflowActionParameters": {
                            "AppIntentDescriptor": {
                                "AppIntentIdentifier": intent_id,
                                "BundleIdentifier": BUNDLE_ID,
                                "Name": APP_NAME,
                                "TeamIdentifier": TEAM_ID,
                            }
                        },
                    }
                ],
            }

            with open(unsigned_file, "wb") as f:
                plistlib.dump(workflow, f, fmt=plistlib.FMT_BINARY)

            subprocess.run(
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
                check=True,
            )
            print(f"Signed: {signed_file} ({os.path.getsize(signed_file)} bytes)")


if __name__ == "__main__":
    main()
