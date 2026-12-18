<p align="center">
  <img src="Curio/Assets.xcassets/AppIcon.appiconset/icon_256x256.png" width="96" height="96" alt="Curio App Icon">
</p>

<h1 align="center">Curio</h1>

<p align="center">
  <strong>A personal database to organize collections, projects, and private items locally on Mac, iPhone, and iPad.</strong><br>
  25 field types · 62 formula functions · List, Gallery, Map, Table, Board &amp; Charts · Two-way Numbers &amp; Excel sync · Touch ID &amp; Face ID vaults · Encrypted QR sync · 52 Apple Shortcuts actions &amp; Widgets
</p>

<p align="center">
  <img src="https://img.shields.io/badge/platform-macOS%2015%2B%20%7C%20iOS%2018%2B%20%7C%20iPadOS%2018%2B-0071e3" alt="macOS 15+ | iOS 18+ | iPadOS 18+">
  <img src="https://img.shields.io/badge/swift-6.0-F05138" alt="Swift 6.0">
  <img src="https://img.shields.io/badge/storage-Local%20SQLite%20%2B%20FTS5-1d9a4c" alt="Local SQLite + FTS5">
  <img src="https://img.shields.io/badge/license-GPLv3-5856d6" alt="GPLv3 License">
</p>

<p align="center">
  <img src="website/assets/screens/workspace-overview.png" width="920" alt="Curio three-column macOS workspace">
</p>

---

## Overview

**Curio** keeps client projects, home and studio inventories, places and tasting logs, media libraries, subscriptions, and private vaults structured in one fast local SQLite workspace on **Mac, iPhone, and iPad**—with zero accounts, zero cloud servers, zero telemetry, and zero subscriptions.

### Key Capabilities

- **25 Field Types &amp; Conditional Visibility:** `Text`, `Rich / Long Text`, `Code Block`, `Integer Number`, `Decimal Number`, exact base-10 `Currency`, `Checkbox`, `Rating`, `Date`, `Duration / Time Unit`, `Single-Select`, `Multi-Select`, `URL / Link`, `Email`, `Phone`, `Address / Map` (Apple Maps), `Color Swatch`, `Image`, `Encrypted Password` (`AES-256-GCM`), `Document`, `Documents`, `Inverse Relationship`, `Group` (repeating groups across 18 item types), `Formula`, and `Summary`—plus live `AND`/`OR` visual rules and formula conditions to show or hide dependent fields automatically.
- **62 Built-In Formula Functions &amp; Rollups:** Pure Swift AST formula engine supporting math and finance (`MONTHLY_COST`, `ANNUAL_COST`, `PMT`, `COMPOUND`), date and renewal math (`NEXT_RENEWAL`, `DAYS_UNTIL`, `DATE_DIFF`), text and regex transforms, group functions (`ITEM_AT`, `COUNT_ITEMS`, `JOIN_ITEMS`), cross-collection `{Link.Field}` lookups, and `Summary` rollups (`LINK_SUM`, `LINK_AVG`, `LINK_MIN`, `LINK_MAX`).
- **Six Inline Views:** Switch any collection directly inside the main window between **List**, **Gallery**, interactive **Apple Map**, sortable **Table**, **Board**, and native **Swift Charts**—with in-place item editing (`⌘E`) and instant SQLite FTS5 search.
- **Camera Barcode Scanner &amp; Offline Catalog Packs:** Scan book `ISBN`, vinyl `EAN`, and product `UPC` / `Code-128` barcodes on iPhone and iPad, search built-in and downloadable **Offline Catalog Packs** in under 2 ms completely offline, or query optional HTTPS catalog and web image providers on demand.
- **Web Clips, Spreadsheets, Widgets &amp; 52 Apple Shortcuts Actions:** Save web pages, images, and CSVs from the **Save to Curio** Share Sheet, copy and paste two-way with **Apple Numbers**, **Excel**, and **Google Sheets** (`⇧⌘C` / `⌥⌘V`, updating rows by Short ID without duplicates), pin interactive **Desktop, Home Screen, and Lock Screen widgets** (`Collection Summary`, `Chart Pulse`, `Gallery Slideshow`, `Pinned Items`) plus Control Center controls, and automate workflows with **52 privacy-gated Apple Shortcuts actions** (`35` starter shortcuts included, protected by blind `CUR-XXXX` aliases) and `curio://` links.
- **Encrypted QR Device Sync:** Pair your Mac, iPhone, and iPad by scanning a QR code (verified with a **60-digit Safety Number**) using hybrid post-quantum keys (`XWingMLKEM768X25519` + `Ed25519`), forward-secret `AES-256-GCM` padded envelopes, and per-field HLC Smart Merge over **Local Wi-Fi &amp; Hotspot Peer Sync** (`_curiosync._tcp`), opt-in **Encrypted iCloud Relay**, or a **Blind Mailbox Folder**—or mark any collection **"Keep on this device only"**.
- **Offline by Default &amp; Touch ID / Face ID Vaults:**
  - **Offline Mode ON by default** (`0` outbound connections on launch; `NSPrivacyTracking = false`; App Store Privacy Label: **Data Not Collected**).
  - **Touch ID &amp; Face ID Locked Collections:** Encrypts items and `MediaVault` photos at rest with **AES-256-GCM**, removes locked items from FTS5 search, strips photo GPS/EXIF metadata on import, clears copied secrets after 30 seconds, and saves portable **600,000-round `PBKDF2-HMAC-SHA256`** `.curioarchive` backups (bundling photos and vault keys).

---

## Get Curio

### 1. Apple App Store (Universal Purchase)
- **Download:** [Curio: Database &amp; Organizer on the App Store](https://apps.apple.com/app/curio/id6834726486)
- **Curio Free (\$0 forever):** Unlimited collections and sub-collections with up to **100 items per collection**, with **every feature unlocked** (all 25 field types, 62 formula functions, maps, charts, barcode scanning, Touch ID &amp; Face ID locks, encrypted QR sync, widgets, and Shortcuts).
- **Curio Pro (\$12.99 one-time):** Single Universal Purchase (`com.curiodb.app.pro.lifetime`) unlocking **unlimited items in every collection** and **unlimited CSV &amp; spreadsheet row imports** across **Mac, iPhone, and iPad**, with **Apple Family Sharing** included—zero subscriptions.

### 2. Build from Source
Curio is open source under **GPLv3**. Zero third-party Swift packages or external SDKs are linked (`100%` native Apple frameworks).

```zsh
# 1. Run the core database, formula, spreadsheet, sync & cryptography test suite
swift test --package-path Packages/CurioCore

# 2. Optional: regenerate Curio.xcodeproj from project.yml
xcodegen generate

# 3. Run fast architectural, security & App Store constraint checks
bash scripts/check_constraints.sh --fast

# 4. Build macOS app
xcodebuild -project Curio.xcodeproj \
  -scheme Curio \
  -configuration Debug \
  CODE_SIGN_IDENTITY="-" \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGNING_ALLOWED=NO \
  build
```

---

## Project Architecture

```text
├── Curio/                       # Native SwiftUI + AppKit macOS application
├── CurioiOS/                    # Native SwiftUI + UIKit iPhone & iPad application
├── CurioShareExtension/         # macOS Save to Curio Share Sheet (Web Clips, images & CSVs)
├── CurioiOSShareExtension/      # iOS & iPadOS Save to Curio Share Sheet
├── CurioMacWidgets/             # macOS interactive WidgetKit extension
├── CurioiOSWidgets/             # iOS & iPadOS WidgetKit & Control Center extension
├── Packages/CurioCore/          # Zero-UI-import, zero-dependency Swift 6 core package
│   ├── Sources/CurioCore/
│   │   ├── Automation/          # 52 privacy-gated Apple Shortcuts actions & Quick Recipes
│   │   ├── Catalog/             # Sub-2 ms Offline Catalog Packs (FTS5) & HTTPS providers
│   │   ├── Codecs/              # RFC-4180 CSV/TSV/Markdown/JSON & .curioarchive codecs
│   │   ├── Database/            # SQLite3 WAL + FTS5 + HLC tombstone engine
│   │   ├── Diagnostics/         # Local-only PII-scrubbed MetricKit diagnostics
│   │   ├── Engine/              # 62-function AST formula, chart & rollup engine
│   │   ├── Models/              # Typed schemas, 25 FieldKind definitions & Widget snapshots
│   │   ├── Security/            # AES-256-GCM vault, MediaVault, EXIF stripper & SSRF guard
│   │   ├── Store/               # Unified @Observable CurioVaultSessionStore (<2 ms edits)
│   │   ├── Sync/                # XWingMLKEM768X25519 ratcheted P2P, iCloud & Mailbox sync
│   │   └── WebClips/            # App Group AES-GCM spool queue & HTML metadata parser
│   └── Tests/CurioCoreTests/    # Core unit, stress, sync & audit regression suites
├── CurioTests/                  # macOS app-layer, layout geometry & Shortcuts tests
├── CurioiOSTests/               # iOS & iPadOS unit tests
└── project.yml                  # XcodeGen specification (Enhanced Security v2 + Swift 6)
```

---

## Support &amp; Security

- **Website &amp; Guides:** [curiodb.app](https://curiodb.app) · [Learn Guide](https://curiodb.app/learn/) · [Technical Documentation](https://curiodb.app/docs/)
- **Support &amp; Questions:** [ryanmmcmillen@icloud.com](mailto:ryanmmcmillen@icloud.com)
- **Security Policy:** See [SECURITY.md](SECURITY.md) and [xcode-security-settings.md](xcode-security-settings.md).

---

## License

Copyright © 2026 Ryan McMillen.

Curio is licensed under the **GNU General Public License v3.0 (GPL-3.0)** — see [LICENSE](LICENSE) for the full text.

> **App Store Distribution Notice:** As the original author and copyright holder, Ryan McMillen distributes official signed builds of Curio through the Apple App Store under separate Apple App Store terms. Third-party forks and redistributions must comply with the terms of the GNU General Public License v3.0 and may not use the "Curio" name or app icon for commercial App Store redistribution without written permission.
