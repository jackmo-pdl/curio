<p align="center">
  <img src="Curio/Assets.xcassets/AppIcon.appiconset/icon_256x256.png" width="96" height="96" alt="Curio App Icon">
</p>

<h1 align="center">Curio for Mac</h1>

<p align="center">
  <strong>Structured, local-first database &amp; collection workspace built natively for macOS.</strong><br>
  22 field types · Live AST formulas &amp; rollups · Swift Charts · Two-way CSV/TSV sync · Touch ID &amp; AES-256-GCM encryption · Siri Shortcuts
</p>

<p align="center">
  <img src="https://img.shields.io/badge/platform-macOS%2015%2B-0071e3" alt="macOS 15+">
  <img src="https://img.shields.io/badge/swift-6.0-F05138" alt="Swift 6.0">
  <img src="https://img.shields.io/badge/storage-Local%20SQLite-1d9a4c" alt="Local SQLite">
  <img src="https://img.shields.io/badge/license-GPLv3-5856d6" alt="GPLv3 License">
</p>

<p align="center">
  <img src="website/assets/screens/workspace-overview.png" width="920" alt="Curio 3-column macOS workspace">
</p>

---

## Overview

**Curio** turns client rosters, equipment inventories, project pipelines, vendor directories, and personal libraries into fast, relational collections stored **100% locally on your Mac**—with zero cloud accounts, zero telemetry, and zero recurring subscriptions.

### Key Capabilities

- **22 Native Field Types:** Text, Multiline Text, Integer, Decimal, Currency, Checkbox, Rating, Date, Duration, Select (`List Item`), Multi-Select (`Set`), URL, Email, Phone, Color Swatch, Cover Image, AES-256 `Secret`, Document Link, Multi-Document Link, Inverse Backlinks, Rollup Summary, and Live Formula.
- **Formulas & Relational Rollups:** Pure Swift AST formula engine supporting arithmetic, conditionals (`IF`, `AND`, `OR`), text/date functions, cross-collection dot-notation lookups (`{Client.Hourly Rate}`), and linked rollups (`LINK_SUM`, `LINK_AVG`, `LINK_MIN`, `LINK_MAX`).
- **Four Native Views:** Switch any collection between multi-column **Table**, visual **Gallery**, grouped **Kanban Board**, and interactive **Swift Charts** (Values, Category Breakdown, and Timeline).
- **Two-Way Spreadsheet Sync:** Copy collections directly to **Apple Numbers**, **Excel**, or **Google Sheets** (`⇧⌘C`), paste edited rows back (`⌥⌘V`) to upsert by Short ID or Title without duplicates, or import/export CSV, TSV, Markdown, and JSON.
- **Local-Only Privacy & Encryption:**
  - **Offline Mode ON by default** (`NSPrivacyTracking = false`; App Store Privacy Nutrition Label: **Data Not Collected**).
  - **Touch ID Collection Locks:** Encrypts record payloads and attached media at rest using **AES-256-GCM** (`CryptoKit`), backed by macOS `LocalAuthentication` and Keychain (`kSecAttrAccessibleWhenUnlockedThisDeviceOnly`).
  - **Zero-Knowledge Backups:** Export portable `.curioarchive` bundles encrypted with AES-256-GCM + 600,000-round `PBKDF2-HMAC-SHA256`.
- **12 Siri & Apple Shortcuts Actions:** Built-in `AppIntents` and `curio://` deep links for quick capture, structured queries, and automated CSV exports.

---

## Get Curio

### 1. Mac App Store (Recommended)
Support ongoing development and get automatic macOS updates, App Sandbox isolation, and Apple Family Sharing:
- **Free Tier:** Unlimited collections & sub-collections with up to **100 documents per collection**, including all 22 field types, formulas, charts, Touch ID locks, and Shortcuts.
- **Curio Pro - Lifetime (\$12.99 once):** Single one-time Non-Consumable In-App Purchase (`com.curiodb.app.pro.lifetime`) unlocking unlimited documents in every collection forever—no subscriptions.

### 2. Build from Source
Curio is open source under **GPLv3**. Requirements: **macOS 15.0+** and **Xcode 16.0+** (plus [XcodeGen](https://github.com/yonaskolb/XcodeGen) if regenerating `Curio.xcodeproj`).

```zsh
# 1. Run the core database, formula, spreadsheet & cryptography test suite
swift test --package-path Packages/CurioCore

# 2. Optional: regenerate Curio.xcodeproj from project.yml (set your own Team ID or "-" for ad-hoc local signing)
xcodegen generate

# 3. Build & run in Xcode (or via xcodebuild)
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
│   ├── App/                     # Entry point, menu commands, curio:// deep links
│   ├── DesignSystem/            # Translucent materials, typography, accessibility tokens
│   ├── Intents/                 # 12 Siri & Apple Shortcuts AppIntents + Data Bridge
│   ├── Store/                   # StoreKit 2 (Curio Pro - Lifetime) entitlement manager
│   ├── ViewModels/              # Observable WorkspaceStore & undo/session state
│   └── Views/                   # 3-column workspace, Inspector, Charts, Schema & Settings sheets
├── Packages/CurioCore/          # Zero-third-party-dependency Swift 6 core package
│   ├── Sources/CurioCore/
│   │   ├── Catalog/             # Ephemeral HTTPS catalog auto-fill providers
│   │   ├── Codecs/              # CSV/TSV/Markdown/JSON & .curioarchive codecs
│   │   ├── Database/            # SQLite3 WAL + FTS5 full-text index engine
│   │   ├── Engine/              # Deterministic AST formula & relational rollup engine
│   │   ├── Models/              # Typed schemas, 22 FieldKind definitions & Saved Views
│   │   └── Security/            # AES-256-GCM vault, EXIF stripper, SSRF guard & Keychain store
│   └── Tests/CurioCoreTests/    # Unit & cryptographic verification tests
├── CurioTests/                  # App-level & StoreKit / snapshot tests
└── project.yml                  # XcodeGen specification
```

Zero third-party Swift packages or external SDKs are linked—Curio uses 100% native Apple system frameworks (`SwiftUI`, `AppKit`, `Charts`, `CryptoKit`, `LocalAuthentication`, `StoreKit`, `AppIntents`, and `SQLite3`).

---

## Support & Security

- **Support & Questions:** [ryanmmcmillen@icloud.com](mailto:ryanmmcmillen@icloud.com)
- **Security Policy:** See [SECURITY.md](SECURITY.md) for cryptographic details and vulnerability reporting.

---

## License

Copyright © 2026 Ryan McMillen.

Curio is licensed under the **GNU General Public License v3.0 (GPL-3.0)** — see [LICENSE](LICENSE) for the full text.

> **App Store Distribution Notice:** As the original author and copyright holder, Ryan McMillen distributes official signed builds of Curio through the Apple Mac App Store under separate Apple App Store terms. Third-party forks and redistributions must comply with the terms of the GNU General Public License v3.0 and may not use the "Curio" name or app icon for commercial App Store redistribution without written permission.
