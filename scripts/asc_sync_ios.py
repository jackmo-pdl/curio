#!/usr/bin/env python3
"""
App Store Connect API v1 automation for Curio (iOS/iPadOS & macOS, v2.9.1).

Syncs standardized version metadata (Description, Promotional Text, Keywords,
What's New, Marketing/Support URLs, Copyright, and App Review Notes) across
IOS and MAC_OS, uploads 7-slide screenshot sets, and attaches processed builds.

Authentication reads from environment variables (never hardcoded):
  ASC_ISSUER_ID   App Store Connect API Issuer UUID (Users and Access -> Integrations -> App Store Connect API)
  ASC_KEY_ID      App Store Connect API Key ID (auto-detected if a single AuthKey_<ID>.p8 is present)
  ASC_KEY_PATH    Path to AuthKey_<KEY_ID>.p8 (optional if in ~/Downloads or ~/.appstoreconnect/private_keys)
"""

from __future__ import annotations

import argparse
import base64
import hashlib
import json
import os
import re
import subprocess
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
from pathlib import Path
from typing import Any

API_BASE = "https://api.appstoreconnect.apple.com"
DEFAULT_APP_ID = "6834726486"
TARGET_VERSION_STRING = "2.9.1"
COPYRIGHT_TEXT = "2026 Curio"
APP_TITLE_EN_US = "Curio: Database & Organizer"
APP_SUBTITLE_EN_US = "Projects, Lists, Maps & Sync"
PRIVACY_POLICY_URL = "https://curiodb.app/privacy.html"
MARKETING_URL = "https://curiodb.app"
SUPPORT_URL = "https://curiodb.app/docs/"

# ============================================================================
# iOS & iPadOS Metadata (Matches marketing/ios-app-store-aso-kit.md & changelog-ios.md)
# ============================================================================

PROMOTIONAL_TEXT_IOS = (
    "Track home items, orders & notes offline on Mac, iPhone, and iPad. Skip fragile "
    "spreadsheets: 26 field types, Barcode Studio, Maps & live Charts. Free up to 100 items."
)

KEYWORDS_IOS_EN_US = (
    "offline,private,vault,collection,inventory,tracker,home,gear,place,subscription,barcode,scanner,book"
)

KEYWORDS_IOS_ES_MX = (
    "catalog,table,board,chart,formula,spreadsheet,csv,budget,bill,warranty,asset,isbn,recipe,widget,note"
)

WHATS_NEW_IOS_2_9_1 = """Curio 2.9.1 introduces Notes & Notebooks, a full-screen Barcode Studio with 14 precision 1D/2D encoders and an offline 20-standard decoder, expands Curio on Mac, iPhone, and iPad to 26 field types with Barcode / QR Code, Apple Maps, and Code Blocks, adds Full-App Face ID Lock and a live 8-step interactive tour, and ships Save to Curio Web Clips, Widgets, Offline Catalog Packs, and 53 Apple Shortcuts actions.

• Notes & Notebooks + Share to Note: Write Quick Notes and custom Notebooks alongside your collections with Markdown, checklists, tags, photos, embedded barcodes, note moving, two-way [[Document]] links, and direct Share-to-Note clipping from Safari or any app.
• Barcode Studio & 26 Field Types: Add the new Barcode / QR Code, Address / Map, and Code Block fields, or open Barcode Studio to scan with live camera, Apple Vision + CoreML, decode 20 standards offline (AAMVA IDs, ISBN/ISSN, GS1, FDA UDI/HIBC, boarding passes, Wi-Fi, vCard, 2FA), generate single or batch codes across 14 formats, and match or save directly to items and notes.
• Six Inline Views, Web Clips & Widgets: Switch inline between List, Gallery, Map, Table, Board, and Swift Charts with 1-tap checkboxes, ratings, and in-place editing, clip web pages via the Save to Curio Share Sheet, and pin Home Screen, Lock Screen, and Control Center widgets.
• Full-App Face ID Lock, Guided Tour & 53 Shortcuts Actions: Shield the entire app with Face ID or Touch ID, back up your 28-character Decryption Key, auto-fill from sub-2 ms Offline Catalog Packs, explore the live 8-step interactive tour in Help, and automate with 53 Apple Shortcuts actions and 62 formula functions."""

DESCRIPTION_IOS_EN_US = """Curio gives everyday people and small businesses one private, local workspace on Mac, iPhone, and iPad to inventory what matters, connect every detail, and see live analytics at a glance. Built to replace scattered notes, fragile spreadsheets, and monthly cloud subscriptions, Curio keeps your items, barcodes, notes, and numbers 100% yours.

FROM EVERYDAY INVENTORY TO SMALL BUSINESS
• Track household gear, warranties, collectibles, saved places, recurring bills, and active projects—or manage shop stock, SKU catalogs, and eBay orders in one native Liquid Glass workspace.
• Clean four-tab layout on iPhone (Collections, Sync, Settings, Search) and a spacious three-column workspace on Regular-width iPad and Mac.

6 INLINE VIEWS & LIVE ANALYTICS
• Switch any collection between 6 inline views—List, Gallery, Map (Apple Maps), Table, Board, and Charts (Swift Charts)—with instant FTS5 search, Pinned items, and 1-tap inline updates.
• Compute profit margins, stock counts, insured values, budgets, and renewal dates automatically with 62 built-in formula functions and live summary totals.

26 FIELD TYPES & CONNECTED NOTES
• Shape collections with 26 field types—including Barcode / QR Code, Currency, Address / Map, Code Block, Encrypted Password, repeating Group fields, relational Document / Documents links, Summary, and Formula—plus conditional field visibility.
• Link items across collections—like eBay orders to inventory SKUs or receipts to home gear—and write Quick Notes and Notebooks with two-way [[Document]] links.

BARCODE STUDIO, SPREADSHEETS & SHORTCUTS
• Point and scan products, books, serials, and shipping labels in full-screen Barcode Studio—paired with sub-2 ms Offline Catalog Packs that work with zero signal.
• Save Web Clips and Share to Note via the Save to Curio Share Sheet, sync two-way with Apple Numbers and Excel, pin interactive Widgets, and automate with 53 Apple Shortcuts actions.
• Import and export open CSV, TSV, Markdown, JSON, and encrypted .curioarchive backups.

OFFLINE BY DEFAULT & ENCRYPTED QR SYNC
• Offline Mode is ON by default (0 outbound packets on launch; Data Not Collected) and strips GPS/EXIF metadata from imported photos.
• Protect sensitive collections on disk with Touch ID and Face ID collection locks (AES-256-GCM), and sync directly across Mac, iPhone, and iPad via account-free Encrypted QR device sync.

SIMPLE ONE-TIME OWNERSHIP
• Curio Free ($0 forever): unlimited collections and notebooks, up to 100 items per collection, every feature unlocked.
• Curio Pro ($12.99 one-time): single Universal Purchase across Mac, iPhone, and iPad with Family Sharing—zero subscriptions."""

REVIEW_NOTES_IOS = """Curio 2.9.1 is a local-first personal database and inventory organizer across Mac, iPhone, and iPad (Universal Purchase under com.curiodb.app). No account, login, or external server is required.

1. Testing Curio Free vs. Curio Pro Universal IAP (com.curiodb.app.pro.lifetime):
   - Starter collections load automatically on first launch so you can test all 26 field types, Barcode Studio, Quick Notes & Notebooks with [[Document]] links, Repeating Groups, Conditional Visibility, 6 inline views (List, Gallery, Map, Table, Board, Charts), and 62 built-in formula functions right away.
   - Curio Free includes unlimited collections and notebooks and up to 100 items per collection with every feature unlocked.
   - To test the StoreKit 2 In-App Purchase screen: open the "Settings" tab -> tap "Curio Pro" -> tap "Unlock Lifetime Pro — $12.99" (or "Restore Purchase").

2. Testing Camera ISBN/Barcode Auto-Fill & Offline Catalog Packs (Including Simulator Fallback):
   - Offline Mode is ON by default (0 outbound connections on launch). Built-in Offline Catalog Packs provide sub-2 ms local catalog lookup even while Offline Mode stays ON; querying online HTTPS catalog APIs prompts for explicit user consent first.
   - Inside any catalog-enabled collection, tap "Collection Options" (•••) -> "Scan Barcode" (or tap "+" on the Collections tab -> "Scan Barcode"). Beneath the live camera card, you can also enter "9780441172719" (Dune) in the manual ISBN/query field without needing a physical barcode.

3. Testing Encrypted QR Device Sync & Local Network Peer Sync (Bonjour _curiosync._tcp):
   - Open the "Sync" tab -> tap "Show Pairing Code" to generate a local pairing QR code, or tap "Scan QR Code" (which includes a manual URI paste fallback).
   - When Local Wi-Fi & Hotspot Peer Sync is enabled in Sync settings, Curio uses Network.framework (NWListener & NWBrowser for _curiosync._tcp) solely for direct end-to-end encrypted sync between the user's own linked Mac, iPhone, and iPad devices on the local network.

4. Face ID, Share Sheet Web Clips, Widgets & Local Diagnostics:
   - Face ID collection locks ("Protect with password / Face ID") are optional. Share Sheet Web Clips and Home Screen / Control Center widgets store data locally inside the App Group container and redact locked collections automatically. Zero telemetry is ever transmitted."""

# Backwards-compatible aliases
PROMOTIONAL_TEXT = PROMOTIONAL_TEXT_IOS
KEYWORDS_EN_US = KEYWORDS_IOS_EN_US
WHATS_NEW_2_9_1 = WHATS_NEW_IOS_2_9_1
DESCRIPTION_EN_US = DESCRIPTION_IOS_EN_US
REVIEW_NOTES = REVIEW_NOTES_IOS

# ============================================================================
# macOS Metadata (Matches marketing/app-store-aso-kit.md & changelog-macos.md)
# ============================================================================

PROMOTIONAL_TEXT_MACOS = (
    "Inventory what matters & see live Charts offline on Mac, iPhone, and iPad. Skip fragile "
    "spreadsheets: 26 field types, Barcode Studio & QR sync. Free up to 100 items."
)

KEYWORDS_MACOS_EN_US = (
    "offline,private,vault,collection,inventory,tracker,home,gear,place,subscription,table,chart,formula"
)

KEYWORDS_MACOS_ES_MX = (
    "catalog,board,spreadsheet,csv,budget,bill,warranty,asset,client,crm,barcode,isbn,book,recipe,widget"
)

WHATS_NEW_MACOS_2_9_1 = """Curio 2.9.1 introduces Notes & Notebooks, a full-screen Barcode Studio with 14 precision 1D/2D encoders and an offline 20-standard decoder, expands Curio to 26 field types with Barcode / QR Code, Apple Maps, and Code Blocks, adds Full-App Touch ID Lock and a live 8-step interactive tour, and ships Save to Curio Web Clips, Desktop Widgets, Offline Catalog Packs, and 53 Apple Shortcuts actions.

• Notes & Notebooks + Share to Note: Write Quick Notes (Option-Command-N) and custom Notebooks right alongside your collections with Markdown, checklists, tags, photos, embedded barcodes, note moving, two-way [[Document]] links, and direct Share-to-Note clipping from Safari.
• Barcode Studio & 26 Field Types: Add the new Barcode / QR Code, Address / Map, and Code Block fields, or open Barcode Studio (Option-Command-B) to scan images via Apple Vision + CoreML, decode 20 standards offline (AAMVA IDs, ISBN/ISSN, GS1, FDA UDI/HIBC, boarding passes, Wi-Fi, vCard, 2FA), generate single or batch codes across 14 formats, and match or save directly to items and notes.
• Six Inline Views, Web Clips & Desktop Widgets: Switch inline between List, Gallery, Map, Table, Board, and Swift Charts with in-place editing (Command-E), clip web pages from the Save to Curio Share Sheet, and pin interactive Desktop widgets with automatic lock redaction.
• Full-App Touch ID Lock, Guided Tour & 53 Shortcuts Actions: Shield the entire app with Touch ID (Control-Shift-Command-L), back up your 28-character Decryption Key, auto-fill from sub-2 ms Offline Catalog Packs, explore the live 8-step interactive walkthrough in Help, and automate with 53 Apple Shortcuts actions and 62 formula functions."""

DESCRIPTION_MACOS_EN_US = """Curio gives everyday people and small businesses one private, local workspace on Mac, iPhone, and iPad to inventory what matters, connect every detail, and see live analytics at a glance. Built to replace scattered notes, fragile spreadsheets, and monthly cloud subscriptions, Curio keeps your items, barcodes, notes, and numbers 100% yours.

FROM EVERYDAY INVENTORY TO SMALL BUSINESS
• Track household gear, warranties, collectibles, saved places, recurring bills, and active projects—or manage shop stock, SKU catalogs, and eBay orders in one native Liquid Glass workspace.
• Spacious three-column workspace on Mac and Regular-width iPad, paired with a clean four-tab layout on iPhone.

6 INLINE VIEWS & LIVE ANALYTICS
• Switch any collection between 6 inline views—List, Gallery, Map (Apple Maps), Table, Board, and Charts (Swift Charts)—with instant FTS5 search, Pinned items, and in-place editing.
• Compute profit margins, stock counts, insured values, budgets, and renewal dates automatically with 62 built-in formula functions and live summary totals.

26 FIELD TYPES & CONNECTED NOTES
• Shape collections with 26 field types—including Barcode / QR Code, Currency, Address / Map, Code Block, Encrypted Password, repeating Group fields, relational Document / Documents links, Summary, and Formula—plus conditional field visibility.
• Link items across collections—like eBay orders to inventory SKUs or receipts to home gear—and write Quick Notes and Notebooks with two-way [[Document]] links.

BARCODE STUDIO, SPREADSHEETS & SHORTCUTS
• Scan, encode, and decode offline in full-screen Barcode Studio, and auto-fill items in under 2 ms with Offline Catalog Packs.
• Save Web Clips and Share to Note via the Save to Curio Share Sheet, sync two-way with Apple Numbers and Excel, pin interactive Widgets, and automate with 53 Apple Shortcuts actions.
• Import and export open CSV, TSV, Markdown, JSON, and encrypted .curioarchive backups.

OFFLINE BY DEFAULT & ENCRYPTED QR SYNC
• Offline Mode is ON by default (0 outbound packets on launch; Data Not Collected) and strips GPS/EXIF metadata from imported photos.
• Protect sensitive collections on disk with Touch ID and Face ID collection locks (AES-256-GCM), and sync directly across Mac, iPhone, and iPad via account-free Encrypted QR device sync.

SIMPLE ONE-TIME OWNERSHIP
• Curio Free ($0 forever): unlimited collections and notebooks, up to 100 items per collection, every feature unlocked.
• Curio Pro ($12.99 one-time): single Universal Purchase across Mac, iPhone, and iPad with Family Sharing—zero subscriptions."""

REVIEW_NOTES_MACOS = """Curio 2.9.1 is a local-first personal database and inventory organizer across Mac, iPhone, and iPad (Universal Purchase under bundle ID com.curiodb.app). No account, login, or external server is required.

1. Testing Curio Free vs. Curio Pro Universal IAP (com.curiodb.app.pro.lifetime):
   - Starter collections load automatically on first launch so you can explore all 26 field types, Barcode Studio, Quick Notes & Notebooks with [[Document]] links, Repeating Groups, Conditional Visibility, 6 inline views (List, Gallery, Map, Table, Board, Charts), and 62 built-in formula functions immediately.
   - Curio Free includes unlimited collections and notebooks and up to 100 items per collection with every feature unlocked.
   - To test the StoreKit 2 In-App Purchase screen immediately: click the Settings gear icon in the top-left toolbar (or press Command-Comma) -> select "Curio Pro" -> click "Unlock Lifetime Pro — $12.99" (or "Restore Purchase").

2. Testing Offline Catalog Packs & Optional Online Catalog Auto-Fill:
   - Offline Mode is ON by default (0 outbound connections on launch).
   - Built-in Offline Catalog Packs allow instant local catalog auto-fill even while Offline Mode stays ON. Invoking online HTTPS catalog providers prompts for explicit user consent first.

3. Testing Local Wi-Fi Peer Sync (Bonjour _curiosync._tcp) & Encrypted Transports:
   - Open Settings -> Privacy & Security -> Linked Devices & QR Sync -> click "Show Pairing Code" to generate a local pairing QR code (or paste a pairing URI).
   - On macOS App Sandbox, com.apple.security.network.server is used solely for Network.framework NWListener (_curiosync._tcp) when the user enables Local Wi-Fi & Hotspot Peer Sync between their own linked Mac, iPhone, and iPad devices.

4. Touch ID Vaults & Local Diagnostics:
   - Touch ID collection locks ("Protect with password / Touch ID") and RAM-only passphrases are completely optional. Local Diagnostics uses Apple MetricKit strictly on-device; zero telemetry is ever uploaded."""

PLATFORM_SPECS: dict[str, dict[str, str]] = {
    "IOS": {
        "label": "iOS & iPadOS",
        "description": DESCRIPTION_IOS_EN_US,
        "promotional_text": PROMOTIONAL_TEXT_IOS,
        "keywords_en_us": KEYWORDS_IOS_EN_US,
        "keywords_es_mx": KEYWORDS_IOS_ES_MX,
        "whats_new": WHATS_NEW_IOS_2_9_1,
        "review_notes": REVIEW_NOTES_IOS,
    },
    "MAC_OS": {
        "label": "macOS",
        "description": DESCRIPTION_MACOS_EN_US,
        "promotional_text": PROMOTIONAL_TEXT_MACOS,
        "keywords_en_us": KEYWORDS_MACOS_EN_US,
        "keywords_es_mx": KEYWORDS_MACOS_ES_MX,
        "whats_new": WHATS_NEW_MACOS_2_9_1,
        "review_notes": REVIEW_NOTES_MACOS,
    },
}


def b64url(data: bytes) -> str:
    return base64.urlsafe_b64encode(data).rstrip(b"=").decode("ascii")


def der_to_raw_ecdsa(der: bytes) -> bytes:
    idx = 2 + (der[1] & 0x7F) if (der[1] & 0x80) else 2
    if der[idx] != 0x02:
        raise ValueError("Unexpected ASN.1 tag for ECDSA r")
    r_len = der[idx + 1]
    r = der[idx + 2 : idx + 2 + r_len].lstrip(b"\x00").rjust(32, b"\x00")
    idx = idx + 2 + r_len
    if der[idx] != 0x02:
        raise ValueError("Unexpected ASN.1 tag for ECDSA s")
    s_len = der[idx + 1]
    s = der[idx + 2 : idx + 2 + s_len].lstrip(b"\x00").rjust(32, b"\x00")
    return r + s


class ASCClient:
    def __init__(self, key_id: str, issuer_id: str, key_path: Path) -> None:
        self.key_id = key_id
        self.issuer_id = issuer_id
        self.key_path = key_path
        self._token: str | None = None
        self._token_exp: int = 0

    def token(self) -> str:
        now = int(time.time())
        if self._token and now < self._token_exp - 60:
            return self._token
        header = {"alg": "ES256", "kid": self.key_id, "typ": "JWT"}
        payload = {
            "iss": self.issuer_id,
            "iat": now - 10,
            "exp": now + 900,
            "aud": "appstoreconnect-v1",
        }
        signing_input = (
            f"{b64url(json.dumps(header, separators=(',', ':')).encode())}."
            f"{b64url(json.dumps(payload, separators=(',', ':')).encode())}"
        )
        proc = subprocess.run(
            ["openssl", "dgst", "-sha256", "-sign", str(self.key_path)],
            input=signing_input.encode("ascii"),
            capture_output=True,
            check=True,
        )
        sig = der_to_raw_ecdsa(proc.stdout)
        self._token = f"{signing_input}.{b64url(sig)}"
        self._token_exp = now + 900
        return self._token

    def request(
        self,
        method: str,
        path_or_url: str,
        body: dict[str, Any] | None = None,
        timeout: int = 30,
    ) -> dict[str, Any]:
        url = path_or_url if path_or_url.startswith("http") else f"{API_BASE}{path_or_url}"
        data = json.dumps(body).encode("utf-8") if body is not None else None
        headers = {
            "Authorization": f"Bearer {self.token()}",
            "Accept": "application/json",
        }
        if data is not None:
            headers["Content-Type"] = "application/json"

        req = urllib.request.Request(url, data=data, headers=headers, method=method)
        try:
            with urllib.request.urlopen(req, timeout=timeout) as resp:
                raw = resp.read()
                if not raw:
                    return {}
                return json.loads(raw.decode("utf-8"))
        except urllib.error.HTTPError as err:
            err_body = err.read().decode("utf-8", errors="replace")
            raise RuntimeError(f"ASC API {method} {path_or_url} failed ({err.code}): {err_body}") from err


def resolve_credentials() -> tuple[str, str, Path]:
    key_id = os.environ.get("ASC_KEY_ID", "").strip()
    issuer_id = os.environ.get("ASC_ISSUER_ID", "").strip()
    key_path_raw = os.environ.get("ASC_KEY_PATH", "").strip()

    if not issuer_id:
        raise SystemExit(
            "Error: ASC_ISSUER_ID environment variable is required "
            "(App Store Connect -> Users and Access -> Integrations -> App Store Connect API -> Issuer ID)."
        )

    if not key_id:
        # Auto-discover if a single AuthKey_<KID>.p8 exists in standard directories
        found_keys: list[tuple[str, Path]] = []
        for search_dir in (
            Path.home() / ".appstoreconnect" / "private_keys",
            Path.home() / "Downloads",
        ):
            if search_dir.is_dir():
                for p8 in sorted(search_dir.glob("AuthKey_*.p8")):
                    m = re.match(r"^AuthKey_([A-Z0-9]+)\.p8$", p8.name)
                    if m:
                        found_keys.append((m.group(1), p8))
        if len(found_keys) == 1:
            key_id, auto_path = found_keys[0]
            return key_id, issuer_id, auto_path
        raise SystemExit("Error: ASC_KEY_ID environment variable is required.")

    candidates: list[Path] = []
    if key_path_raw:
        candidates.append(Path(key_path_raw).expanduser())
    candidates.extend(
        [
            Path.home() / ".appstoreconnect" / "private_keys" / f"AuthKey_{key_id}.p8",
            Path.home() / "Downloads" / f"AuthKey_{key_id}.p8",
        ]
    )
    for candidate in candidates:
        if candidate.is_file():
            return key_id, issuer_id, candidate

    raise SystemExit(f"Error: Could not find AuthKey_{key_id}.p8. Set ASC_KEY_PATH.")


def get_editable_version(client: ASCClient, app_id: str, platform: str, version_string: str) -> dict[str, Any]:
    res = client.request("GET", f"/v1/apps/{app_id}/appStoreVersions?filter[platform]={platform}&limit=10")
    versions = res.get("data", [])
    for ver in versions:
        state = ver.get("attributes", {}).get("appStoreState")
        if state in {"PREPARE_FOR_SUBMISSION", "DEVELOPER_REJECTED", "REJECTED", "METADATA_REJECTED"}:
            return ver
    if versions:
        # Check if READY_FOR_SALE exists so we can create the new editable version
        has_live = any(v.get("attributes", {}).get("appStoreState") == "READY_FOR_SALE" for v in versions)
        if not has_live:
            raise SystemExit(
                f"Found {platform} version(s), but none are editable: {[v['attributes'] for v in versions]}"
            )
    created = client.request(
        "POST",
        "/v1/appStoreVersions",
        {
            "data": {
                "type": "appStoreVersions",
                "attributes": {
                    "platform": platform,
                    "versionString": version_string,
                    "copyright": COPYRIGHT_TEXT,
                    "releaseType": "AFTER_APPROVAL",
                },
                "relationships": {
                    "app": {"data": {"type": "apps", "id": app_id}},
                },
            }
        },
    )
    return created["data"]


def has_prior_ready_for_sale_version(client: ASCClient, app_id: str, platform: str) -> bool:
    res = client.request("GET", f"/v1/apps/{app_id}/appStoreVersions?filter[platform]={platform}&limit=20")
    return any(
        v.get("attributes", {}).get("appStoreState") == "READY_FOR_SALE"
        for v in res.get("data", [])
    )


def sync_app_info(client: ASCClient, app_id: str) -> None:
    infos = client.request("GET", f"/v1/apps/{app_id}/appInfos").get("data", [])
    editable = next(
        (
            i
            for i in infos
            if i.get("attributes", {}).get("appStoreState")
            in {"PREPARE_FOR_SUBMISSION", "DEVELOPER_REJECTED", "REJECTED", "METADATA_REJECTED"}
        ),
        None,
    )
    if editable is None:
        return
    locs = client.request("GET", f"/v1/appInfos/{editable['id']}/appInfoLocalizations").get("data", [])
    en_loc = next((l for l in locs if l.get("attributes", {}).get("locale") == "en-US"), None)
    if en_loc is None:
        return
    print(
        f"==> [Universal App Info] Updating Title='{APP_TITLE_EN_US}' & Subtitle='{APP_SUBTITLE_EN_US}'..."
    )
    client.request(
        "PATCH",
        f"/v1/appInfoLocalizations/{en_loc['id']}",
        {
            "data": {
                "type": "appInfoLocalizations",
                "id": en_loc["id"],
                "attributes": {
                    "name": APP_TITLE_EN_US,
                    "subtitle": APP_SUBTITLE_EN_US,
                    "privacyPolicyUrl": PRIVACY_POLICY_URL,
                },
            }
        },
    )


def sync_platform_metadata(client: ASCClient, app_id: str, platform: str, version_string: str) -> str:
    spec = PLATFORM_SPECS[platform]
    ver = get_editable_version(client, app_id, platform, version_string)
    ver_id = ver["id"]
    print(f"==> [{spec['label']}] Updating AppStoreVersion {ver_id} -> versionString={version_string}...")
    client.request(
        "PATCH",
        f"/v1/appStoreVersions/{ver_id}",
        {
            "data": {
                "type": "appStoreVersions",
                "id": ver_id,
                "attributes": {
                    "versionString": version_string,
                    "copyright": COPYRIGHT_TEXT,
                    "releaseType": "AFTER_APPROVAL",
                },
            }
        },
    )

    locs = client.request("GET", f"/v1/appStoreVersions/{ver_id}/appStoreVersionLocalizations").get(
        "data", []
    )
    en_loc = next((loc for loc in locs if loc["attributes"]["locale"] == "en-US"), None)
    if en_loc is None:
        raise RuntimeError(f"Missing en-US localization on {platform} AppStoreVersion")

    loc_id = en_loc["id"]
    has_live = has_prior_ready_for_sale_version(client, app_id, platform)
    loc_attrs: dict[str, Any] = {
        "description": spec["description"],
        "keywords": spec["keywords_en_us"],
        "promotionalText": spec["promotional_text"],
        "marketingUrl": MARKETING_URL,
        "supportUrl": SUPPORT_URL,
    }
    if has_live:
        loc_attrs["whatsNew"] = spec["whats_new"]

    print(
        f"==> [{spec['label']}] Updating en-US localization {loc_id} "
        f"(description={len(spec['description'])} chars, promo={len(spec['promotional_text'])} chars, "
        f"keywords={len(spec['keywords_en_us'].encode('utf-8'))} bytes, whatsNew={'YES' if has_live else 'INITIAL'})..."
    )
    client.request(
        "PATCH",
        f"/v1/appStoreVersionLocalizations/{loc_id}",
        {
            "data": {
                "type": "appStoreVersionLocalizations",
                "id": loc_id,
                "attributes": loc_attrs,
            }
        },
    )

    es_loc = next((loc for loc in locs if loc["attributes"]["locale"] == "es-MX"), None)
    if es_loc is not None:
        es_id = es_loc["id"]
        print(
            f"==> [{spec['label']}] Updating es-MX secondary keywords ({len(spec['keywords_es_mx'].encode('utf-8'))} bytes)..."
        )
        client.request(
            "PATCH",
            f"/v1/appStoreVersionLocalizations/{es_id}",
            {
                "data": {
                    "type": "appStoreVersionLocalizations",
                    "id": es_id,
                    "attributes": {"keywords": spec["keywords_es_mx"]},
                }
            },
        )

    print(f"==> [{spec['label']}] Updating App Store Review Notes...")
    try:
        rev = client.request("GET", f"/v1/appStoreVersions/{ver_id}/appStoreReviewDetail").get("data")
    except RuntimeError:
        rev = None

    if rev:
        rev_id = rev["id"]
        client.request(
            "PATCH",
            f"/v1/appStoreReviewDetails/{rev_id}",
            {
                "data": {
                    "type": "appStoreReviewDetails",
                    "id": rev_id,
                    "attributes": {
                        "demoAccountRequired": False,
                        "notes": spec["review_notes"],
                    },
                }
            },
        )
    else:
        client.request(
            "POST",
            "/v1/appStoreReviewDetails",
            {
                "data": {
                    "type": "appStoreReviewDetails",
                    "attributes": {
                        "demoAccountRequired": False,
                        "notes": spec["review_notes"],
                    },
                    "relationships": {
                        "appStoreVersion": {"data": {"type": "appStoreVersions", "id": ver_id}},
                    },
                }
            },
        )
    print(f"==> [{spec['label']}] Metadata & App Review Notes synced cleanly!")
    return loc_id


def upload_binary_chunk(url: str, method: str, headers: list[dict[str, str]], payload: bytes) -> None:
    hdr_dict = {h["name"]: h["value"] for h in headers}
    req = urllib.request.Request(url, data=payload, headers=hdr_dict, method=method)
    with urllib.request.urlopen(req, timeout=120) as resp:
        resp.read()


def ensure_empty_screenshot_set(
    client: ASCClient,
    loc_id: str,
    existing_sets: dict[str, str],
    display_type_candidates: list[str],
) -> tuple[str, str]:
    for display_type in display_type_candidates:
        if display_type in existing_sets:
            set_id = existing_sets[display_type]
            shots = client.request("GET", f"/v1/appScreenshotSets/{set_id}/appScreenshots?limit=50").get(
                "data", []
            )
            if shots:
                print(f"    Clearing {len(shots)} existing screenshot(s) in {display_type} ({set_id})...")
                for shot in shots:
                    client.request("DELETE", f"/v1/appScreenshots/{shot['id']}")
            return display_type, set_id

    last_err: Exception | None = None
    for display_type in display_type_candidates:
        try:
            created = client.request(
                "POST",
                "/v1/appScreenshotSets",
                {
                    "data": {
                        "type": "appScreenshotSets",
                        "attributes": {"screenshotDisplayType": display_type},
                        "relationships": {
                            "appStoreVersionLocalization": {
                                "data": {"type": "appStoreVersionLocalizations", "id": loc_id}
                            }
                        },
                    }
                },
            )
            return display_type, created["data"]["id"]
        except RuntimeError as err:
            last_err = err
    raise RuntimeError(f"Could not create screenshot set for {display_type_candidates}: {last_err}")


def upload_screenshots_for_set(
    client: ASCClient,
    set_id: str,
    display_type: str,
    folder: Path,
) -> list[str]:
    # Uploads sorted PNG frames (e.g., 7-slide sets; capped at ASC's 10-screenshot limit)
    files = sorted(p for p in folder.glob("*.png") if p.is_file())
    if not files:
        raise RuntimeError(f"No PNG screenshots found in {folder}")
    if len(files) > 10:
        files = files[:10]

    print(f"==> Uploading {len(files)} screenshot(s) for {display_type} from {folder}...")
    uploaded_ids: list[str] = []

    for idx, img_path in enumerate(files, start=1):
        raw_bytes = img_path.read_bytes()
        md5_hex = hashlib.md5(raw_bytes).hexdigest()
        file_size = len(raw_bytes)

        res = client.request(
            "POST",
            "/v1/appScreenshots",
            {
                "data": {
                    "type": "appScreenshots",
                    "attributes": {
                        "fileName": img_path.name,
                        "fileSize": file_size,
                    },
                    "relationships": {
                        "appScreenshotSet": {
                            "data": {"type": "appScreenshotSets", "id": set_id}
                        }
                    },
                }
            },
        )
        shot_data = res["data"]
        shot_id = shot_data["id"]
        ops = shot_data["attributes"].get("uploadOperations", [])

        for op in ops:
            offset = int(op["offset"])
            length = int(op["length"])
            chunk = raw_bytes[offset : offset + length]
            upload_binary_chunk(op["url"], op["method"], op.get("requestHeaders", []), chunk)

        client.request(
            "PATCH",
            f"/v1/appScreenshots/{shot_id}",
            {
                "data": {
                    "type": "appScreenshots",
                    "id": shot_id,
                    "attributes": {
                        "uploaded": True,
                        "sourceFileChecksum": md5_hex,
                    },
                }
            },
        )
        uploaded_ids.append(shot_id)
        print(f"    [{idx}/{len(files)}] Uploaded & committed {img_path.name} ({shot_id})")

    client.request(
        "PATCH",
        f"/v1/appScreenshotSets/{set_id}/relationships/appScreenshots",
        {"data": [{"type": "appScreenshots", "id": sid} for sid in uploaded_ids]},
    )
    return uploaded_ids


def sync_screenshots(client: ASCClient, repo_root: Path, loc_id: str, platform: str = "IOS") -> None:
    sets_resp = client.request(
        "GET", f"/v1/appStoreVersionLocalizations/{loc_id}/appScreenshotSets?limit=50"
    )
    existing_sets = {
        s["attributes"]["screenshotDisplayType"]: s["id"] for s in sets_resp.get("data", [])
    }

    if platform == "IOS":
        # Remove stale 4-frame APP_IPHONE_61 set and any retired watch screenshot sets
        for dtype in list(existing_sets.keys()):
            if dtype == "APP_IPHONE_61" or "WATCH" in dtype:
                stale_id = existing_sets.pop(dtype)
                print(f"==> Removing retired screenshot set {dtype} ({stale_id})...")
                client.request("DELETE", f"/v1/appScreenshotSets/{stale_id}")

        targets = [
            (
                ["APP_IPHONE_67"],
                repo_root / "AppStoreConnectScreenshots" / "iOS-iPhone-6.9",
            ),
            (
                ["APP_IPAD_PRO_3GEN_129"],
                repo_root / "AppStoreConnectScreenshots" / "iPadOS-iPad-13",
            ),
        ]
    else:
        targets = [
            (
                ["APP_DESKTOP"],
                repo_root / "AppStoreConnectScreenshots" / "macOS-Mac-2880x1800",
            ),
        ]

    all_shot_ids: list[str] = []
    for candidates, folder in targets:
        dtype, set_id = ensure_empty_screenshot_set(client, loc_id, existing_sets, candidates)
        ids = upload_screenshots_for_set(client, set_id, dtype, folder)
        all_shot_ids.extend(ids)

    print(f"==> Waiting for Apple asset delivery verification across {len(all_shot_ids)} screenshots...")
    deadline = time.time() + 180
    pending = set(all_shot_ids)
    while pending and time.time() < deadline:
        done_now: set[str] = set()
        for sid in list(pending):
            info = client.request("GET", f"/v1/appScreenshots/{sid}")["data"]["attributes"]
            state_obj = info.get("assetDeliveryState") or {}
            state = state_obj.get("state")
            if state == "COMPLETE":
                done_now.add(sid)
            elif state == "FAILED":
                raise RuntimeError(f"Screenshot {sid} ({info.get('fileName')}) failed processing: {state_obj}")
        pending -= done_now
        if pending:
            time.sleep(4)

    if pending:
        print(f"    Note: {len(pending)} screenshot(s) still in UPLOAD_COMPLETE/AWAITING_UPLOAD processing.")
    else:
        print(f"==> All {len(all_shot_ids)} screenshots verified COMPLETE in App Store Connect!")


def wait_and_attach_build(
    client: ASCClient,
    app_id: str,
    platform: str,
    build_number: str,
    version_string: str,
    timeout_seconds: int = 900,
) -> str:
    ver = get_editable_version(client, app_id, platform, version_string)
    ver_id = ver["id"]
    print(
        f"==> Polling App Store Connect for {platform} build {build_number} "
        f"(up to {timeout_seconds}s)..."
    )
    deadline = time.time() + timeout_seconds
    while time.time() < deadline:
        uploads = client.request("GET", f"/v1/apps/{app_id}/buildUploads?limit=10").get("data", [])
        for up in uploads:
            attrs = up.get("attributes", {})
            if attrs.get("platform") == platform and str(attrs.get("cfBundleVersion")) == str(build_number):
                st = attrs.get("state") or {}
                if st.get("state") == "FAILED":
                    raise RuntimeError(
                        f"Apple buildUpload FAILED for {platform} build {build_number}: {json.dumps(st, indent=2)}"
                    )

        query = urllib.parse.urlencode(
            {
                "filter[app]": app_id,
                "filter[version]": build_number,
                "filter[preReleaseVersion.platform]": platform,
                "limit": "5",
            }
        )
        builds = client.request("GET", f"/v1/builds?{query}").get("data", [])
        for b in builds:
            b_id = b["id"]
            b_attrs = b["attributes"]
            proc_state = b_attrs.get("processingState")
            print(f"    Found {platform} build {build_number} ({b_id}): processingState={proc_state}")
            if proc_state == "VALID":
                if b_attrs.get("usesNonExemptEncryption") is None:
                    client.request(
                        "PATCH",
                        f"/v1/builds/{b_id}",
                        {
                            "data": {
                                "type": "builds",
                                "id": b_id,
                                "attributes": {"usesNonExemptEncryption": False},
                            }
                        },
                    )
                client.request(
                    "PATCH",
                    f"/v1/appStoreVersions/{ver_id}/relationships/build",
                    {"data": {"type": "builds", "id": b_id}},
                )
                print(f"==> Attached VALID {platform} build {build_number} ({b_id}) to AppStoreVersion {ver_id}!")
                return b_id
            if proc_state in {"FAILED", "INVALID"}:
                raise RuntimeError(f"{platform} build {build_number} ({b_id}) entered processingState={proc_state}")

        time.sleep(15)

    raise TimeoutError(
        f"Timed out after {timeout_seconds}s waiting for {platform} build {build_number} to reach VALID state."
    )


def submit_for_review(client: ASCClient, app_id: str, platform: str, version_string: str) -> None:
    ver = get_editable_version(client, app_id, platform, version_string)
    ver_id = ver["id"]
    print(f"==> Creating reviewSubmission for {platform} AppStoreVersion {ver_id}...")
    sub = client.request(
        "POST",
        "/v1/reviewSubmissions",
        {
            "data": {
                "type": "reviewSubmissions",
                "attributes": {"platform": platform},
                "relationships": {
                    "app": {"data": {"type": "apps", "id": app_id}},
                },
            }
        },
    )["data"]
    sub_id = sub["id"]
    client.request(
        "POST",
        "/v1/reviewSubmissionItems",
        {
            "data": {
                "type": "reviewSubmissionItems",
                "relationships": {
                    "reviewSubmission": {"data": {"type": "reviewSubmissions", "id": sub_id}},
                    "appStoreVersion": {"data": {"type": "appStoreVersions", "id": ver_id}},
                },
            }
        },
    )
    client.request(
        "PATCH",
        f"/v1/reviewSubmissions/{sub_id}",
        {
            "data": {
                "type": "reviewSubmissions",
                "id": sub_id,
                "attributes": {"submitted": True},
            }
        },
    )
    print(f"==> Submitted {platform} AppStoreVersion {ver_id} for App Review (submission {sub_id})!")


def resolve_platforms(choice: str) -> list[str]:
    if choice == "ios":
        return ["IOS"]
    if choice == "macos":
        return ["MAC_OS"]
    return ["IOS", "MAC_OS"]


def main() -> None:
    parser = argparse.ArgumentParser(description="Sync Curio iOS & macOS releases via App Store Connect API.")
    parser.add_argument("--app-id", default=os.environ.get("CURIO_ASC_APP_ID", DEFAULT_APP_ID))
    parser.add_argument("--platform", choices=["ios", "macos", "all"], default="all")
    parser.add_argument("--version-string", default=TARGET_VERSION_STRING)
    parser.add_argument("--build-number", default="38")
    parser.add_argument("--sync-metadata", action="store_true")
    parser.add_argument("--sync-screenshots", action="store_true")
    parser.add_argument("--attach-build", action="store_true")
    parser.add_argument("--submit-for-review", action="store_true")
    args = parser.parse_args()

    if not any([args.sync_metadata, args.sync_screenshots, args.attach_build, args.submit_for_review]):
        parser.error("Specify at least one action (--sync-metadata, --sync-screenshots, --attach-build, --submit-for-review)")

    key_id, issuer_id, key_path = resolve_credentials()
    client = ASCClient(key_id=key_id, issuer_id=issuer_id, key_path=key_path)
    repo_root = Path(__file__).resolve().parent.parent

    if args.sync_metadata:
        sync_app_info(client, args.app_id)

    for platform in resolve_platforms(args.platform):
        loc_id: str | None = None
        if args.sync_metadata:
            loc_id = sync_platform_metadata(client, args.app_id, platform, args.version_string)

        if args.sync_screenshots:
            if loc_id is None:
                ver = get_editable_version(client, args.app_id, platform, args.version_string)
                locs = client.request(
                    "GET", f"/v1/appStoreVersions/{ver['id']}/appStoreVersionLocalizations"
                ).get("data", [])
                loc_id = next(l["id"] for l in locs if l["attributes"]["locale"] == "en-US")
            sync_screenshots(client, repo_root, loc_id, platform=platform)

        if args.attach_build:
            wait_and_attach_build(client, args.app_id, platform, args.build_number, args.version_string)

        if args.submit_for_review:
            submit_for_review(client, args.app_id, platform, args.version_string)


if __name__ == "__main__":
    main()
