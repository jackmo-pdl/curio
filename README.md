<p align="center">
  <img src="Curio/Assets.xcassets/AppIcon.appiconset/icon_256x256.png" width="96" height="96" alt="Curio App Icon">
</p>

<h1 align="center">Curio</h1>

<p align="center">
  <strong>A personal database to organize collections, projects, notes, and private items locally on Mac, iPhone, and iPad.</strong><br>
  26 field types · Notes &amp; Notebooks · Barcode Studio · 62 formula functions · List, Gallery, Map, Table, Board &amp; Charts · Two-way Numbers &amp; Excel sync · Touch ID &amp; Face ID locks · Encrypted QR sync · 53 Apple Shortcuts actions &amp; Widgets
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

**Curio** gives everyday people and small businesses one private, local workspace on **Mac, iPhone, and iPad** to inventory what matters, connect every detail, and see live analytics at a glance. Built to replace scattered notes, fragile spreadsheets, and monthly cloud subscriptions, Curio keeps your items, barcodes, notes, and numbers `100%` yours—with zero accounts, zero cloud servers, and zero telemetry.

### Key Capabilities

**26 Field Types** 
- `Text`
- `Rich / Long Text`
- `Code Block`
- `Barcode / QR Code`
- `Integer Number`
- `Decimal Number`
- `Currency`
- `Checkbox`
- `Rating'
- `Date`
- `Duration / Time Unit`
- `Single-Select`
- `Multi-Select`
- `URL / Link`
- `Email`
- `Phone`
- `Address / Map` (Apple Maps)
- `Color Swatch`
- `Image`
- `Encrypted Password` (`AES-256-GCM`)
- `Document`
- `Documents`
- `Inverse Relationship`
- `Group` (repeating groups across 21 item types)
- `Formula`
- `Summary`

**Conditional Visibility**
- Live `AND`/`OR` rules
- Formula conditions to show or hide dependent fields automatically

**Notes &amp; Notebooks**
- Built-in **Quick Notes** (`⌥⌘N`) and custom **Notebooks** alongside structured collections with:
  - automatic titles
  - empty-note cleanup
  - Markdown &amp; interactive checklists
  - tags
  - photos
  - inline embedded barcodes
  - cross-notebook note moving
  - live two-way `[[Document]]` links with reciprocal backlinks
  - direct **Share to Note** clipping from the **Save to Curio** Share Sheet

**62 Built-In Formula Functions &amp; Rollups:**
- Pure Swift AST formula engine supporting:
  - math and finance
    - `MONTHLY_COST`
    - `ANNUAL_COST`
    - `PMT`
    - `COMPOUND`
  - date and renewal math
    - `NEXT_RENEWAL`
    - `DAYS_UNTIL`
    - `DATE_DIFF`
  - text/regex transforms and group functions
    - `ITEM_AT`
    - `COUNT_ITEMS`
    - `JOIN_ITEMS`)
  - cross-collection: `{Link.Field}` lookups
  - `Summary` rollups
    - `LINK_SUM`
    - `LINK_AVG`
    - `LINK_MIN`
    - `LINK_MAX`).

**Six Inline Views:**
- Switch any collection directly inside the main window between **List**, **Gallery**, interactive **Apple Map**, sortable &amp; groupable **Table** (with Single-Select sections and inline barcode cells), **Board**, and native

**Swift Charts**—with in-place item editing (`⌘E`) and instant SQLite FTS5 search.

**Barcode Studio, Vision/CoreML Scanner & Offline Catalog Packs**
- Open **Barcode Studio** (`⌥⌘B`) to scan across 24 formats via a 2-stage Apple Vision Revision 4 + on-device CoreML region detector
- Decode **20 structured standards offline**
  - AAMVA Driver's Licenses & IDs
  - ISBN/ISSN
  - GS1-128 & GS1 Digital Link
  - FDA UDI/HIBC/ISBT 128
  - IATA boarding passes
  - EMVCo/SEPA payment QRs
  - Matter/HomeKit
  - Wi-Fi
  - vCard
  - iCalendar
  - `otpauth://`, and `curio://` workspace deep links
- Generate single or batch codes across **14 precision ISO 1D/2D encoders**
  - `QR`
  - `DataMatrix ECC 200`
  - `PDF417`
  - `Aztec`
  - `Code 128`
  - `GS1-128`
  - `EAN-13/8`
  - `UPC-A/E`
  - `ITF-14`
  - `Code 39/93`
  - `Codabar`
- Automatically sync document barcodes into Barcode Studio's saved library under each item's title
- Search **Offline Catalog Packs** in under 2 ms completely offline

**Web Clips, Spreadsheets, Widgets & 53 Apple Shortcuts Actions:**
- Save web pages, images, notes, and CSVs from the **Save to Curio** Share Sheet
- Copy and paste two-way with **Apple Numbers**, **Excel**, and **Google Sheets** (`⇧⌘C` / `⌥⌘V`, updating rows by Short ID without duplicates)
- Pin interactive **Desktop, Home Screen, and Lock Screen widgets**
  - `Collection Summary`
  - `Chart Pulse`
  - `Gallery Slideshow`
  - `Pinned Items`
  - Control Center controls
  - Automate workflows with **53 privacy-gated Apple Shortcuts actions** (`35` starter shortcuts included, protected by blind `CUR-XXXX` aliases) and `curio://` links

**Encrypted QR Device Sync:**
  - Pair your Mac, iPhone, and iPad by scanning a QR code (verified with a **60-digit Safety Number**) using hybrid post-quantum keys (`XWingMLKEM768X25519` + `Ed25519`)
  - Forward-secret `AES-256-GCM` padded envelopes
  - Per-field HLC Smart Merge over **Local Wi-Fi & Hotspot Peer Sync** (`_curiosync._tcp`)
  - Opt-in **Encrypted iCloud Relay** or a **Blind Mailbox Folder**
  - Mark any collection **"Keep on this device only"**

**Offline by Default, Full-App Biometric Lock & Touch ID / Face ID Vaults:**
- **Offline Mode ON by default** (`0` outbound connections on launch; `NSPrivacyTracking = false`)
- **Touch ID & Face ID App Lock & Locked Collections:** Shield the entire app behind Touch ID or Face ID (`⌃⇧⌘L`)
- Encrypt locked collection items and `MediaVault` photos at rest with **AES-256-GCM**
- Purge locked items from FTS5 search
- Verify your 28-character recovery key on first lock
- Strip photo GPS/EXIF metadata on import
- Clear copied secrets after 30 seconds
- Save portable **600,000-round `PBKDF2-HMAC-SHA256`** `.curioarchive` backups (bundling photos and vault keys)

---

## Get Curio

### 1. Apple App Store (Universal Purchase)
- **Download:** [Curio: Database &amp; Organizer on the App Store](https://apps.apple.com/app/curio/id6834726486)
- **Curio Free (\$0 forever):** Unlimited collections, sub-collections, and notebooks with up to **100 items per collection**, with **every feature unlocked** (all 26 field types, Notes &amp; Notebooks, Barcode Studio, 62 formula functions, maps, charts, Touch ID &amp; Face ID App Lock &amp; collection vaults, encrypted QR sync, widgets, and Shortcuts).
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
│   │   ├── Automation/          # 53 privacy-gated Apple Shortcuts actions & Quick Recipes
│   │   ├── Barcodes/            # 14 ISO 1D/2D encoders, Vision+CoreML detector & 20-standard parser
│   │   ├── Catalog/             # Sub-2 ms Offline Catalog Packs (FTS5) & HTTPS providers
│   │   ├── Codecs/              # RFC-4180 CSV/TSV/Markdown/JSON & .curioarchive codecs
│   │   ├── Database/            # SQLite3 WAL + FTS5 + HLC tombstone engine
│   │   ├── Diagnostics/         # Local-only PII-scrubbed MetricKit diagnostics
│   │   ├── Engine/              # 62-function AST formula, chart & rollup engine
│   │   ├── Models/              # Typed schemas, 26 FieldKind definitions & Widget snapshots
│   │   ├── Notes/               # Quick Notes, Notebooks, [[Document]] links & embedded barcodes
│   │   ├── Onboarding/          # First-open welcome, Sneaker tutorial seeder & live 8-step real-UI tour
│   │   ├── Security/            # AES-256-GCM vault, App Lock, MediaVault, EXIF stripper & SSRF guard
│   │   ├── Store/               # Unified @Observable CurioVaultSessionStore (<2 ms edits)
│   │   ├── Sync/                # XWingMLKEM768X25519 ratcheted P2P, iCloud & Mailbox sync
│   │   └── WebClips/            # App Group AES-GCM spool queue (Web Clips & Share-to-Note)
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
