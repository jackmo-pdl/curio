<p align="center">
  <img src="Curio/Assets.xcassets/AppIcon.appiconset/icon_256x256.png" width="96" height="96" alt="Curio App Icon">
</p>

<h1 align="center">Curio</h1>

<p align="center">
  <strong>A personal database to organize collections, projects, notes, and private items locally on Mac, iPhone, and iPad.</strong><br>
  27 field types · On-Device AI Schemas, Formulas &amp; Receipt Scan · Notes &amp; Live <code>[[Embeds]]</code> · Storage Bins, Lending &amp; Avery QR Labels · Barcode Studio · 62 formula functions · List, Gallery, Map, Table, Board, Calendar &amp; Charts · Zero-QR Encrypted Sync · 53 Apple Shortcuts actions, Widgets &amp; Local MCP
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

**Curio** gives everyday people and small businesses one private, local workspace on **Mac, iPhone, and iPad** to inventory what matters, connect every detail, and see live analytics at a glance. Built to replace scattered notes, fragile spreadsheets, and monthly cloud subscriptions, Curio keeps your items, PDFs, barcodes, notes, and numbers `100%` yours—with zero accounts, zero cloud servers, and zero telemetry.

### Key Capabilities

**27 Field Types**
- `Short Text`
- `Long Text` (automatic rich-text Markdown, interactive checklists & `[[Document]]` links)
- `Code Block`
- `Barcode / QR Code`
- `Integer Number`
- `Decimal Number`
- `Currency`
- `Checkbox`
- `Rating`
- `Date` (with local Expiry Reminders & Apple Reminders integration)
- `Duration / Time Unit`
- `Single-Select`
- `Multi-Select`
- `URL / Link`
- `Email`
- `Phone`
- `Address / Map` (Apple Maps)
- `Color Swatch`
- `Image`
- `File / PDF Attachment` (with offline Vision OCR indexing into SQLite FTS5)
- `Encrypted Password` (`AES-256-GCM`)
- `Document`
- `Documents`
- `Inverse Relationship`
- `Group` (repeating groups across 21 item types)
- `Formula`
- `Summary`

**100% On-Device Intelligence (`FoundationModels` + Apple Vision)**
- **Describe Collection → Auto-Generate Schema:** Describe any tracker in plain English to generate typed fields, picklists, summaries, and formulas locally
- **Natural-Language Formula Assistant:** Draft verified Curio AST formulas from plain-English prompts
- **Live Camera, Photo & PDF Receipt / Shelf Scan:** Auto-fill prices, dates, serials, barcodes, and titles on-device with zero cloud uploads

**Conditional Visibility**
- Live `AND`/`OR` rules
- Formula conditions to show or hide dependent fields automatically

**Block-Based Notes, Unified Linked Notes & Live Database `[[Embeds]]`**
- Every structured collection item includes a unified **Linked Notes** section directly beneath its fields with a searchable **Link Existing…** picker, inline rich-text composer, and interactive checklists
- Built-in **Quick Notes** (`⌥⌘N`) and custom **Notebooks** feature a Craft / Notion–style **block-based `/` Slash editor** (`13` block types, `18` commands) with:
  - automatic titles, empty-note cleanup, and 100% lossless Markdown storage
  - headings, checklists, collapsible toggles, 5-tone callouts, quotes, syntax code blocks, dividers, tags, photos & inline barcodes
  - live two-way `[[Document]]` links, rich `[[card:...]]` item preview cards, and filtered `[[view:...]]` collection embeds
  - 1-click **Turn Note Selection into Document** promotion
  - direct **Share to Note** & offline-readable **Web Clips** from the **Save to Curio** Share Sheet

**62 Built-In Formula Functions &amp; Rollups:**
- Pure Swift AST formula engine supporting:
  - math and finance (`MONTHLY_COST`, `ANNUAL_COST`, `PMT`, `COMPOUND`)
  - date and renewal math (`NEXT_RENEWAL`, `DAYS_UNTIL`, `DATE_DIFF`)
  - text/regex transforms and group functions (`ITEM_AT`, `COUNT_ITEMS`, `JOIN_ITEMS`)
  - cross-collection `{Link.Field}` lookups & `Summary` rollups (`LINK_SUM`, `LINK_AVG`, `LINK_MIN`, `LINK_MAX`)

**Seven Views + Spatial Storage, Lending &amp; Avery QR Box Labels:**
- Switch any collection directly inside the main window between **List**, **Gallery**, interactive **Apple Map**, sortable &amp; groupable **Table**, **Kanban Board**, **Calendar &amp; Timeline** (`⇧⌘5`), **Inline Dashboard**, and native **Swift Charts**
- Open **Storage, Lending &amp; QR Box Labels** (`⌥⌘L`) to map nested `Room → Shelf → Box → Item` locations, track loaned items with due-back alerts, and print multi-up Avery (`5160`, `5163`, `22806`, `L7163` A4) `curio://` QR box sticker sheets

**Barcode Studio, Vision/CoreML Scanner & Offline Catalog Packs**
- Open **Barcode Studio** (`⌥⌘B`) to scan across 24 formats via a 2-stage Apple Vision Revision 4 + on-device CoreML region detector
- Decode **20 structured standards offline** (`ISBN/ISSN`, `GS1-128 & GS1 Digital Link`, `FDA UDI/HIBC/ISBT 128`, `IATA boarding passes`, `Structured PDF417`, `EMVCo/SEPA`, `Matter/HomeKit`, `Wi-Fi`, `vCard`, `iCalendar`, `otpauth://`, and `curio://` deep links)
- Generate single or batch codes across **14 precision ISO 1D/2D encoders** (`QR`, `DataMatrix ECC 200`, `PDF417`, `Aztec`, `Code 128`, `GS1-128`, `EAN-13/8`, `UPC-A/E`, `ITF-14`, `Code 39/93`, `Codabar`)
- Search **Offline Catalog Packs** in under 2 ms completely offline

**Spreadsheets, Notion Import, Widgets, 53 Shortcuts Actions &amp; Local MCP:**
- Copy and paste two-way with **Apple Numbers**, **Excel**, and **Google Sheets** (`⇧⌘C` / `⌥⌘V`, updating rows by Short ID without duplicates), or import **Notion ZIP** archives, CSVs, and Markdown tables
- Pin interactive **Desktop, Home Screen, and Lock Screen widgets** (`Workspace Home`, `Rediscover Spotlight`, `Collection Summary`, `Chart Pulse`, `Gallery Slideshow`, `Pinned Items`) + Control Center controls
- Automate workflows with **53 privacy-gated Apple Shortcuts actions** (`35` starter shortcuts included) and `curio://` links
- Opt-in **Local macOS MCP Server** (`127.0.0.1` only, Keychain Bearer auth, `SEC-01` App Lock & `SEC-20` secret redaction) for Claude Desktop and Cursor

**Zero-QR Same-Apple-ID Encrypted Sync + P2P QR Sync:**
- Devices signed into the same Apple Account discover and bootstrap end-to-end encrypted sync automatically via `NSUbiquitousKeyValueStore` + iCloud Drive using hybrid post-quantum keys (`XWingMLKEM768X25519` + `Ed25519`) and `AES-256-GCM` padded envelopes
- Optional QR code pairing (verified with a **60-digit Safety Number**) for **Local Wi-Fi & Hotspot Peer Sync** (`_curiosync._tcp`), separate Apple Accounts, or a **Blind Mailbox Folder**
- Mark any collection **"Keep on this device only"**

**Full-App Biometric Lock & Touch ID / Face ID Vaults:**
- Optional one-toggle **Offline Mode** (`NSPrivacyTracking = false`, zero analytics or telemetry)
- **Touch ID & Face ID App Lock & Locked Collections:** Shield the entire app behind Touch ID or Face ID (`⌃⇧⌘L`)
- Encrypt locked collection items, `MediaVault` photos, and `File / PDF` attachments at rest with **AES-256-GCM** and purge locked items from FTS5 search & notifications
- Strip photo GPS/EXIF metadata on import and clear copied secrets after 30 seconds
- Save portable **600,000-round `PBKDF2-HMAC-SHA256`** `.curioarchive` backups

---

## Get Curio

### 1. Apple App Store (Universal Purchase)
- **Download:** [Curio: Database &amp; Organizer on the App Store](https://apps.apple.com/app/curio/id6834726486)
- **Curio Free (\$0 forever):** Unlimited collections, sub-collections, and notebooks with up to **100 items per collection**, with **every feature unlocked** (all 27 field types, On-Device AI Studio, Notes &amp; Notebooks, Storage &amp; QR Labels, Barcode Studio, 62 formula functions, maps, calendar, charts, Touch ID &amp; Face ID App Lock &amp; collection vaults, encrypted sync, widgets, Shortcuts, and Local MCP).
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
│   │   ├── Automation/          # 53 privacy-gated Shortcuts actions, Quick Recipes & Local MCP
│   │   ├── Barcodes/            # 14 ISO 1D/2D encoders, Vision+CoreML detector & 20-standard parser
│   │   ├── Catalog/             # Sub-2 ms Offline Catalog Packs (FTS5) & HTTPS providers
│   │   ├── Codecs/              # RFC-4180 CSV/TSV/Markdown/JSON, Notion ZIP & .curioarchive codecs
│   │   ├── Database/            # SQLite3 WAL + FTS5 + HLC tombstone engine
│   │   ├── Diagnostics/         # Local-only PII-scrubbed MetricKit diagnostics
│   │   ├── Engine/              # 62-function AST formula, On-Device AI, Spatial Storage & Calendar
│   │   ├── Models/              # Typed schemas, 27 FieldKind definitions & Widget snapshots
│   │   ├── Notes/               # Quick Notes, Notebooks, [[card:...]] / [[view:...]] embeds
│   │   ├── Onboarding/          # First-open welcome, Getting Started guides & TipKit/Help FAQs
│   │   ├── Security/            # AES-256-GCM vault, App Lock, MediaVault, EXIF stripper & SSRF guard
│   │   ├── Store/               # Unified @Observable CurioVaultSessionStore (<2 ms edits)
│   │   ├── Sync/                # Zero-QR Same-Apple-ID iCloud + XWingMLKEM768X25519 P2P sync
│   │   └── WebClips/            # App Group AES-GCM spool queue & offline article readability
│   └── Tests/CurioCoreTests/    # Core unit, stress, sync, AI, MCP & audit regression suites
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
