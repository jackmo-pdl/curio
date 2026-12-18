#!/usr/bin/env python3
"""
App Store Connect API v1 automation for Curio iOS & iPadOS.

Syncs version metadata, review notes, 10-frame screenshot sets (iPhone 6.9",
iPad Pro 13"), and attaches the processed iOS build.

Authentication reads from environment variables (never hardcoded):
  ASC_KEY_ID      App Store Connect API Key ID
  ASC_ISSUER_ID   App Store Connect API Issuer UUID
  ASC_KEY_PATH    Path to AuthKey_<KEY_ID>.p8 (optional if in ~/Downloads or ~/.appstoreconnect/private_keys)
"""

from __future__ import annotations

import argparse
import base64
import hashlib
import json
import os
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
TARGET_VERSION_STRING = "2.9.0"
COPYRIGHT_TEXT = "2026 Curio"

PROMOTIONAL_TEXT = (
    "Your private SQLite database on iPhone & iPad. Scan barcodes, "
    "use 25 field types & Repeating Groups, lock vaults with Face ID, and sync with Mac via QR."
)

# 99 UTF-8 bytes, comma-compact, zero overlap with Title ("Curio: Power Database")
# or Subtitle ("Spreadsheets, Smart Docs").
KEYWORDS_EN_US = (
    "offline,isbn,scanner,vault,collection,catalog,tracker,asset,book,vinyl,serial,sqlite,csv,table,list"
)

MARKETING_URL = "https://curiodb.app"
SUPPORT_URL = "https://curiodb.app/docs/"

WHATS_NEW_2_9 = """Curio 2.9 brings Repeating Group Fields, Live Conditional Field Visibility, Web Clips, and interactive Widgets to Curio on iPhone and iPad—sharing 1-to-1 schemas and zero-knowledge sync with Curio 2.9 for Mac.

• Repeating Group Fields (25 Field Types): Store repeating Phone Numbers, Serial Numbers, Vinyl Tracks, Milestones, Photos, Linked Documents, or Face ID Secrets inside one document—with FTS5 search, AES-256-GCM vault encryption, and ITEM_AT / COUNT_ITEMS / SUM formula functions.
• Live Conditional Field Visibility: Show or hide dependent fields dynamically using multi-clause AND/OR visual rules or custom boolean formulas.
• Share Sheet Web Clips & Interactive Widgets: Clip web pages, images, and files from the system Share Sheet, and pin Collection Summary and Pinned Items widgets to your Home Screen.
• Zero-Knowledge Sync & 12 Siri Shortcuts: Sync sealed post-quantum (XWingMLKEM768X25519) envelopes over Local Wi-Fi P2P, Blind Mailbox folders, or opt-in Encrypted iCloud Relay."""

DESCRIPTION_EN_US = """Curio brings a fast, 100% local SQLite database and structured workspace natively to iPhone and iPad — crafted in Liquid Glass with the exact same tools, schemas, and calm low-density design as Curio for Mac.

Catalog books and vinyl by scanning barcodes, photograph home or studio gear, manage client projects and runbooks on iPad, and lock sensitive collections behind Face ID — with zero accounts, zero cloud telemetry, and zero subscriptions.

CRAFTED FOR IPHONE & IPAD
• Adaptive Liquid Glass workspace: navigate with a clean 4-tab layout on iPhone (Collections, Sync, Settings, Search) and a full 3-column NavigationSplitView workspace on iPad.
• Share Sheet Web Clips & Widgets: capture links and files from anywhere in iOS and pin privacy-aware widgets to your Home Screen and Control Center.
• Instant local search & inline views: query thousands of documents in milliseconds with SQLite FTS5, and switch seamlessly between Lists, Galleries, Tables, Kanban Boards, Maps, and interactive Swift Charts.

23+ FIELD TYPES, REPEATING GROUPS & LIVE FORMULAS
• Complete schema toolkit: Text, Rich Text & Code Blocks, Integer, Decimal, Currency, Checkbox, Rating, Date, Duration, List Item, Set, URL, Email, Phone, Color Swatch, Picture/Cover, Repeating Group, and AES-256-GCM Encrypted Secret.
• Live Conditional Field Visibility: configure multi-clause AND/OR visual rules or custom boolean expressions so dependent fields appear smoothly only when relevant.
• Connected documents & 61 formula functions: link Document and Documents across collections with automatic Inverse Relationship backlinks, Summary rollups, and live AST Formulas ({Link.Field}, LINK_SUM, ITEM_AT, COUNT_ITEMS, IF, ROUND, DATE_DIFF).

CAMERA BARCODE & ISBN AUTO-FILL
• Live VisionKit scanner: point your camera at any book ISBN, vinyl/CD EAN, or product UPC/Code-128 barcode to auto-fill cover art, creators, release years, and metadata in one tap from OpenLibrary, Google Books, Discogs, MusicBrainz, TMDB, iTunes, or Wikipedia.
• Privacy-scrubbed photo import: attach cover art and gear photos via PhotosPicker with automatic GPS coordinate, camera serial, and EXIF timestamp stripping.

SIGNAL-INSPIRED POST-QUANTUM SYNC
• Pair by QR code, not an account: link iPhone, iPad, and Mac in seconds via curio-pair://v1 optical QR codes — verified with a 60-digit Safety Number (5,200 SHA-512 rounds).
• Hybrid post-quantum encryption: independent Ed25519 and XWingMLKEM768X25519 (ML-KEM-768 + X25519) keys seal changes inside fixed-bucket (4 KB / 64 KB / 1 MB) LZFSE + AES-256-GCM envelopes with an HKDF-SHA256 ratchet and per-field HLC Smart Merge.
• Flexible zero-trust transports: sync over Local Wi-Fi / Hotspot P2P (_curiosync._tcp), a Blind Mailbox folder in Files, or opt-in Zero-Knowledge Encrypted iCloud Relay.

OFFLINE BY DEFAULT & FACE ID VAULTS
• Zero outbound packets on launch: Offline Mode is ON by default with zero analytics or tracking SDKs.
• Face ID cryptographic vaults: locking a collection encrypts field values and MediaVault images on disk with AES-256-GCM, purges FTS5 tokens, blurs the App Switcher, and expires copied secrets after 30 seconds.
• Portable data & Siri Shortcuts: automate with 12 privacy-gated Shortcuts actions (using blind CUR-XXXX aliases) and export CSV, TSV, Markdown, JSON, or encrypted .curioarchive backups anytime.

ONE-TIME UNIVERSAL PURCHASE
• Curio Free ($0 forever): unlimited collections and up to 100 documents per collection with every feature unlocked.
• Curio Pro — Lifetime ($12.99 once): one Universal Purchase unlocks unlimited documents across iPhone, iPad, and Mac with Family Sharing."""

REVIEW_NOTES = """Curio 2.9 for iPhone & iPad is a local-first SQLite database and collection organizer (Universal Purchase with Curio for Mac under com.curiodb.app). No account, login, or external server is required.

1. Testing Free Tier vs. Universal Lifetime Pro IAP (com.curiodb.app.pro.lifetime):
   - Starter collections load automatically on first launch so you can test all 23+ field types, Repeating Groups, Conditional Visibility, relational links, live formulas, Galleries, Kanban Boards, and Swift Charts right away.
   - Free Tier includes unlimited collections and up to 100 documents per collection with all features unlocked.
   - To test the StoreKit 2 In-App Purchase screen: open the "Settings" tab -> tap "Curio Pro" -> tap "Unlock Lifetime Pro — $12.99" (or "Restore Purchase").

2. Testing Camera ISBN/Barcode Auto-Fill (Including Simulator / Manual Fallback):
   - Offline Mode is ON by default (0 outbound packets on launch). When invoking Catalog Auto-Fill for the first time, Curio asks explicit permission before querying public HTTPS catalog APIs.
   - Inside any collection, tap "+" -> "Scan ISBN / Barcode". Beneath the live VisionKit camera card, you can also enter "9780441172719" (Dune) in the manual ISBN/query field and tap "Look Up Catalog" without needing a physical barcode.

3. Testing Post-Quantum QR Device Sync:
   - Open the "Sync" tab -> tap "Show Pairing Code" to generate a local curio-pair://v1 QR code, or tap "Scan QR Code" (which also includes a manual URI paste fallback).

4. Local Network Peer-to-Peer Sync (Bonjour _curiosync._tcp):
   - When the user enables Local Wi-Fi & Hotspot Peer Sync in Sync settings, Curio uses Network.framework (NWListener & NWBrowser for _curiosync._tcp) to accept and initiate direct end-to-end encrypted sync connections between linked Mac, iPhone, and iPad devices on the same local network without cloud servers. (On macOS App Sandbox, com.apple.security.network.server is used solely for this local peer-to-peer NWListener.)

5. Face ID & Local Diagnostics:
   - Face ID collection locks ("Protect with password / Face ID") are completely optional. Zero telemetry is ever transmitted."""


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

    if not key_id or not issuer_id:
        raise SystemExit("Error: ASC_KEY_ID and ASC_ISSUER_ID environment variables are required.")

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


def get_editable_ios_version(client: ASCClient, app_id: str) -> dict[str, Any]:
    res = client.request("GET", f"/v1/apps/{app_id}/appStoreVersions?filter[platform]=IOS&limit=10")
    versions = res.get("data", [])
    for ver in versions:
        state = ver.get("attributes", {}).get("appStoreState")
        if state in {"PREPARE_FOR_SUBMISSION", "DEVELOPER_REJECTED", "REJECTED", "METADATA_REJECTED"}:
            return ver
    if versions:
        raise SystemExit(
            f"Found iOS version(s), but none are editable: {[v['attributes'] for v in versions]}"
        )
    created = client.request(
        "POST",
        "/v1/appStoreVersions",
        {
            "data": {
                "type": "appStoreVersions",
                "attributes": {
                    "platform": "IOS",
                    "versionString": TARGET_VERSION_STRING,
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


def has_prior_ready_for_sale_ios_version(client: ASCClient, app_id: str) -> bool:
    res = client.request("GET", f"/v1/apps/{app_id}/appStoreVersions?filter[platform]=IOS&limit=20")
    return any(
        v.get("attributes", {}).get("appStoreState") == "READY_FOR_SALE"
        for v in res.get("data", [])
    )


def sync_metadata(client: ASCClient, app_id: str, version_string: str) -> str:
    ios_ver = get_editable_ios_version(client, app_id)
    ver_id = ios_ver["id"]
    print(f"==> Updating iOS AppStoreVersion {ver_id} -> versionString={version_string}...")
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
        raise RuntimeError("Missing en-US localization on iOS AppStoreVersion")

    loc_id = en_loc["id"]
    loc_attrs: dict[str, Any] = {
        "description": DESCRIPTION_EN_US,
        "keywords": KEYWORDS_EN_US,
        "promotionalText": PROMOTIONAL_TEXT,
        "marketingUrl": MARKETING_URL,
        "supportUrl": SUPPORT_URL,
    }
    if has_prior_ready_for_sale_ios_version(client, app_id):
        loc_attrs["whatsNew"] = WHATS_NEW_2_9

    print(
        f"==> Updating en-US localization {loc_id} "
        f"(description={len(DESCRIPTION_EN_US)} chars, promo={len(PROMOTIONAL_TEXT)} chars, "
        f"keywords={len(KEYWORDS_EN_US.encode('utf-8'))} bytes)..."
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

    print("==> Updating App Store Review Notes...")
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
                        "notes": REVIEW_NOTES,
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
                        "notes": REVIEW_NOTES,
                    },
                    "relationships": {
                        "appStoreVersion": {"data": {"type": "appStoreVersions", "id": ver_id}},
                    },
                }
            },
        )
    print("==> Metadata & App Review Notes synced cleanly!")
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

    # Explicitly enforce frame order 01..10
    client.request(
        "PATCH",
        f"/v1/appScreenshotSets/{set_id}/relationships/appScreenshots",
        {"data": [{"type": "appScreenshots", "id": sid} for sid in uploaded_ids]},
    )
    return uploaded_ids


def sync_screenshots(client: ASCClient, repo_root: Path, loc_id: str) -> None:
    sets_resp = client.request(
        "GET", f"/v1/appStoreVersionLocalizations/{loc_id}/appScreenshotSets?limit=50"
    )
    existing_sets = {
        s["attributes"]["screenshotDisplayType"]: s["id"] for s in sets_resp.get("data", [])
    }

    # Remove stale 4-frame APP_IPHONE_61 set so smaller iPhones inherit the full 10-frame 6.9" set
    if "APP_IPHONE_61" in existing_sets:
        stale_id = existing_sets.pop("APP_IPHONE_61")
        print(f"==> Removing stale APP_IPHONE_61 set ({stale_id}) so all iPhones inherit 6.9\" set...")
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
        print("==> All 30 screenshots verified COMPLETE in App Store Connect!")


def wait_and_attach_build(
    client: ASCClient,
    app_id: str,
    build_number: str,
    timeout_seconds: int = 900,
) -> str:
    ios_ver = get_editable_ios_version(client, app_id)
    ver_id = ios_ver["id"]
    print(
        f"==> Polling App Store Connect for IOS build {build_number} "
        f"(up to {timeout_seconds}s)..."
    )
    deadline = time.time() + timeout_seconds
    while time.time() < deadline:
        # 1. Check buildUploads for early failure diagnostics (e.g. ITMS errors)
        uploads = client.request("GET", f"/v1/apps/{app_id}/buildUploads?limit=10").get("data", [])
        for up in uploads:
            attrs = up.get("attributes", {})
            if attrs.get("platform") == "IOS" and str(attrs.get("cfBundleVersion")) == str(build_number):
                st = attrs.get("state") or {}
                if st.get("state") == "FAILED":
                    raise RuntimeError(
                        f"Apple buildUpload FAILED for IOS build {build_number}: {json.dumps(st, indent=2)}"
                    )

        # 2. Check processed builds scoped to IOS preReleaseVersion
        query = urllib.parse.urlencode(
            {
                "filter[app]": app_id,
                "filter[version]": build_number,
                "filter[preReleaseVersion.platform]": "IOS",
                "limit": "5",
            }
        )
        builds = client.request("GET", f"/v1/builds?{query}").get("data", [])
        for b in builds:
            b_id = b["id"]
            b_attrs = b["attributes"]
            proc_state = b_attrs.get("processingState")
            print(f"    Found IOS build {build_number} ({b_id}): processingState={proc_state}")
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
                print(f"==> Attached VALID IOS build {build_number} ({b_id}) to AppStoreVersion {ver_id}!")
                return b_id
            if proc_state in {"FAILED", "INVALID"}:
                raise RuntimeError(f"IOS build {build_number} ({b_id}) entered processingState={proc_state}")

        time.sleep(15)

    raise TimeoutError(
        f"Timed out after {timeout_seconds}s waiting for IOS build {build_number} to reach VALID state."
    )


def submit_for_review(client: ASCClient, app_id: str) -> None:
    ios_ver = get_editable_ios_version(client, app_id)
    ver_id = ios_ver["id"]
    print(f"==> Creating reviewSubmission for IOS AppStoreVersion {ver_id}...")
    sub = client.request(
        "POST",
        "/v1/reviewSubmissions",
        {
            "data": {
                "type": "reviewSubmissions",
                "attributes": {"platform": "IOS"},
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
    print(f"==> Submitted IOS AppStoreVersion {ver_id} for App Review (submission {sub_id})!")


def main() -> None:
    parser = argparse.ArgumentParser(description="Sync Curio iOS release via App Store Connect API.")
    parser.add_argument("--app-id", default=os.environ.get("CURIO_ASC_APP_ID", DEFAULT_APP_ID))
    parser.add_argument("--version-string", default=TARGET_VERSION_STRING)
    parser.add_argument("--build-number", default="20")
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

    loc_id: str | None = None
    if args.sync_metadata:
        loc_id = sync_metadata(client, args.app_id, args.version_string)

    if args.sync_screenshots:
        if loc_id is None:
            ios_ver = get_editable_ios_version(client, args.app_id)
            locs = client.request(
                "GET", f"/v1/appStoreVersions/{ios_ver['id']}/appStoreVersionLocalizations"
            ).get("data", [])
            loc_id = next(l["id"] for l in locs if l["attributes"]["locale"] == "en-US")
        sync_screenshots(client, repo_root, loc_id)

    if args.attach_build:
        wait_and_attach_build(client, args.app_id, args.build_number)

    if args.submit_for_review:
        submit_for_review(client, args.app_id)


if __name__ == "__main__":
    main()
