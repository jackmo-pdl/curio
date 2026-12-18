<p align="center">
  <img src="Curio/Assets.xcassets/AppIcon.appiconset/icon_256x256.png" width="96" height="96" alt="Curio App Icon">
</p>

<h1 align="center">Curio</h1>

<p align="center">
  <strong>Structured, local-first personal database &amp; collection workspace for Mac, iPhone &amp; iPad.</strong><br>
  25 field types · Live AST formulas &amp; rollups · Apple Maps &amp; Swift Charts · Two-way CSV/TSV sync · Touch ID / Face ID &amp; AES-256-GCM vaults · Post-Quantum QR Sync · Shortcuts &amp; Widgets
</p>

<p align="center">
  <img src="https://img.shields.io/badge/platform-macOS%2015%2B%20%7C%20iOS%2018%2B-0071e3" alt="macOS 15+ | iOS 18+">
  <img src="https://img.shields.io/badge/swift-6.0-F05138" alt="Swift 6.0">
  <img src="https://img.shields.io/badge/storage-Local%20SQLite%20%2B%20FTS5-1d9a4c" alt="Local SQLite + FTS5">
  <img src="https://img.shields.io/badge/license-GPLv3-5856d6" alt="GPLv3 License">
</p>

<p align="center">
  <img src="website/assets/screens/workspace-overview.png" width="920" alt="Curio 3-column macOS workspace">
</p>

---

## Overview

**Curio** turns client rosters, equipment inventories, places &amp; tasting logs, project pipelines, and personal libraries into fast, relational collections stored **100% locally on your Apple devices**—with zero cloud accounts, zero telemetry, and zero recurring subscriptions.

### Key Capabilities

- **25 Native Field Types:** Text, Rich/Long Text, Code Block, Integer, Decimal, exact `Decimal` Currency, Checkbox, Rating, Date, Duration, Select (`List Item`), Multi-Select (`Set`), URL, Email, Phone, Address (Apple Maps), Color Swatch, Cover/Picture Image, AES-256-GCM `Secret`, Document Link, Multi-Document Link, Inverse Backlinks, Repeating `Group` (18 item types + conditional visibility), Rollup Summary, and Live Formula.
- **61-Function AST Formula &amp; Rollup Engine:** Pure Swift formula evaluator supporting financial math (`MONTHLY_COST`, `ANNUAL_COST`, `PMT`, `COMPOUND`), date calculations, regex/text transforms, group aggregations (`ITEM_AT`, `COUNT_ITEMS`, `JOIN_ITEMS`), cross-collection dot-notation lookups (`{Client.Hourly Rate}`), and linked rollups (`LINK_SUM`, `LINK_AVG`, `LINK_MIN`, `LINK_MAX`).
- **Flexible Workspace Views:** Browse any collection as a **List**, visual **Gallery**, interactive **Apple Map**, multi-column **Table**, **Kanban Board**, or interactive **Swift Charts** breakdown.
- **Offline FTS5 Catalog Auto-Fill &amp; Barcode Scanner:** Sub-2 ms air-gapped SQLite FTS5 catalog search backed by SHA-256-verified `.curiocatalog.json.gz` domain packs, optional HTTPS auto-fill providers, and live `VisionKit` ISBN/EAN/UPC barcode scanning on iPhone and iPad.
- **Share Sheet Web Clips &amp; Interactive Widgets:** Capture web pages, images, and CSVs from Safari or Finder via native macOS/iOS Share Extensions, and pin interactive Desktop &amp; Home Screen widgets with automatic vault redaction.
- **Signal-Inspired Post-Quantum Sync:** Link Mac, iPhone, and iPad optically via QR code using hybrid `XWingMLKEM768X25519` (`ML-KEM-768` + `X25519`) + `Ed25519` ratchets and per-field HLC Smart Merge over Local Wi-Fi P2P (`_curiosync._tcp`), a Blind Mailbox folder, or opt-in Zero-Knowledge Encrypted iCloud Relay.
- **Fail-Closed Privacy &amp; Cryptographic Vaults:**
  - **Offline Mode ON by default** (`0` outbound packets on launch; `NSPrivacyTracking = false`).
  - **Touch ID / Face ID Vaults &amp; RAM-Only Passphrases:** Encrypts record payloads and `MediaVault` files at rest with **AES-256-GCM**, purges FTS5 tokens when locked, and supports portable **600,000-round `PBKDF2-HMAC-SHA256`** `.curioarchive` backups.

---

## Get Curio

### 1. Apple App Store (Universal Purchase)
- **App Store:** [Download Curio for Mac, iPhone &amp; iPad](https://apps.apple.com/app/curio/id6834726486)
- **Free Tier:** Unlimited collections &amp; sub-collections with up to **100 documents per collection**, including all 25 field types, formulas, maps, charts, biometric vaults, sync, widgets, and Shortcuts.
- **Curio Pro — Lifetime (\$12.99 once):** Single one-time Universal Purchase (`com.curiodb.app.pro.lifetime`) unlocking unlimited documents across Mac, iPhone, and iPad with Apple Family Sharing—zero subscriptions.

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
├── CurioShareExtension/         # macOS Share Sheet Web Clip & file importer
├── CurioiOSShareExtension/      # iOS/iPadOS Share Sheet Web Clip & file importer
├── CurioMacWidgets/             # macOS interactive WidgetKit extension
├── CurioiOSWidgets/             # iOS/iPadOS WidgetKit & Control Center extension
├── Packages/CurioCore/          # Zero-UI-import, zero-dependency Swift 6 core package
│   ├── Sources/CurioCore/
│   │   ├── Automation/          # Privacy-gated Shortcuts bridge & Quick Recipes
│   │   ├── Catalog/             # Sub-2ms local FTS5 catalog index & HTTPS providers
│   │   ├── Codecs/              # RFC-4180 CSV/TSV/Markdown/JSON & .curioarchive codecs
│   │   ├── Database/            # SQLite3 WAL + FTS5 + HLC tombstone engine
│   │   ├── Diagnostics/         # Local-only PII-scrubbed MetricKit diagnostics
│   │   ├── Engine/              # 61-function AST formula, chart & rollup engine
│   │   ├── Models/              # Typed schemas, 25 FieldKind definitions & Widget snapshots
│   │   ├── Security/            # AES-256-GCM vault, MediaVault, EXIF stripper & SSRF guard
│   │   ├── Store/               # Unified @Observable CurioVaultSessionStore (<2ms incremental edits)
│   │   ├── Sync/                # XWingMLKEM768X25519 ratcheted P2P, Mailbox & iCloud sync
│   │   └── WebClips/            # App Group AES-GCM spool queue & HTML metadata parser
│   └── Tests/CurioCoreTests/    # Core unit, stress, sync & audit regression suites
├── CurioTests/                  # macOS app-layer, layout geometry & Shortcuts tests
└── project.yml                  # XcodeGen specification (Enhanced Security v2 + Swift 6)
```

---

## Support &amp; Security

- **Support &amp; Questions:** [ryanmmcmillen@icloud.com](mailto:ryanmmcmillen@icloud.com)
- **Security Policy:** See [SECURITY.md](SECURITY.md) and [xcode-security-settings.md](xcode-security-settings.md).

---

## License

Copyright © 2026 Ryan McMillen.

Curio is licensed under the **GNU General Public License v3.0 (GPL-3.0)** — see [LICENSE](LICENSE) for the full text.

> **App Store Distribution Notice:** As the original author and copyright holder, Ryan McMillen distributes official signed builds of Curio through the Apple App Store under separate Apple App Store terms. Third-party forks and redistributions must comply with the terms of the GNU General Public License v3.0 and may not use the "Curio" name or app icon for commercial App Store redistribution without written permission.
