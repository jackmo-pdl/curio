# Curio for Mac — Official Changelog & Release Notes (`v2.9.1`)

> **Product:** Curio for Mac (`com.curiodb.app` · `https://apps.apple.com/app/curio/id6834726486`)  
> **Latest Version:** `v2.9.1` (Build `26`) — Released `2026-12-17`  
> **Compatibility:** `macOS 15.0` Sequoia or later (styled natively in macOS Liquid Glass)  
> **Pricing:** **Curio Free** (`$0` forever — unlimited collections, up to 100 items per collection, all **25 field types** and every feature unlocked) + **Curio Pro** (`$12.99 USD one-time` Universal Purchase `com.curiodb.app.pro.lifetime` — unlocks unlimited items across Mac, iPhone, and iPad with Apple Family Sharing; zero subscriptions)  
> **Companion Changelog:** [Curio for iPhone & iPad (`marketing/changelog-ios.md`)](changelog-ios.md) · [Unified Index (`../CHANGELOG.md`)](../CHANGELOG.md)

---

## 1. Mac App Store Connect — "What's New in This Version" (`v2.9.1`)

> **Validation:** Plain-text copy-paste block strictly under Apple App Store Connect's `4,000`-character limit (**`1,412 / 4,000` characters** · `1,422` UTF-8 bytes).

```text
Curio 2.9.1 expands Curio to 25 field types with interactive Apple Maps and Code Blocks, adds the Save to Curio Share Sheet for Web Clips, introduces interactive Desktop Widgets and sub-2 ms Offline Catalog Packs, and hardens backups, sync, Shortcuts, and spreadsheet imports across Mac, iPhone, and iPad.

• 25 Field Types, Apple Maps & Six Inline Views: Pin locations with the new Address / Map field, store syntax-styled Code Blocks, nest Repeating Group fields with conditional visibility, and switch inline between List, Gallery, Map, Table, Board, and Swift Charts—plus in-place item editing (Command-E).
• Web Clips & Interactive Desktop Widgets: Save web pages, images, and CSVs straight from Safari or Finder via the Save to Curio Share Sheet, and pin Collection Summary, Chart Pulse, Gallery Slideshow, and Pinned Items widgets to your Mac Desktop with automatic lock redaction.
• Offline Catalog Packs: Auto-fill books, films, vinyl, games, artworks, and reference records in under 2 ms completely offline using local SQLite FTS5 catalog packs.
• 52 Apple Shortcuts Actions, 62 Formula Functions & Hardened Backups: Automate items, fields, lists, views, and exports with blind CUR-XXXX aliases (35 starter shortcuts included), compute exact base-10 Currency totals across 62 built-in formula functions, and restore large cross-device encrypted .curioarchive backups with bundled photos and vault keys.
```

---

## 2. Website & GitHub Release Summary (`v2.9.1`, Build `26`)

Use this concise summary on `download.html`, GitHub Releases, and announcements:

- **Release:** **Curio 2.9.1** (Build `26`) · Released `2026-12-17`
- **Distribution:** Apple App Store Universal Purchase (`https://apps.apple.com/app/curio/id6834726486`) & Open Source (`GPLv3`)
- **System Requirements:** `macOS 15.0+` · `iOS 18.0+` · `iPadOS 18.0+`
- **Highlights in 2.9.1:**
  - **25 Field Types & Six Inline Views:** Added `Address / Map` (interactive Apple Maps) and `Code Block` alongside `Group` repeating fields and conditional field visibility, with inline `List`, `Gallery`, `Map`, `Table`, `Board`, and `Charts` views and in-place editing (`⌘E`).
  - **Web Clips & Interactive Widgets:** Clip pages, images, and CSVs from the **Save to Curio** Share Sheet, and pin `Collection Summary`, `Chart Pulse`, `Gallery Slideshow`, and `Pinned Items` widgets with automatic lock redaction.
  - **Offline Catalog Packs & Hardened `.curioarchive` Backups:** Search local SQLite FTS5 reference packs in under 2 ms offline, automate workflows with **52 Apple Shortcuts actions** and **62 built-in formula functions**, and restore cross-device encrypted `.curioarchive` backups with bundled photos.
  - **Simple One-Time Pricing:** **Curio Free** (`$0` forever, up to 100 items per collection, every feature unlocked) + **Curio Pro** (`$12.99` one-time Universal Purchase across Mac, iPhone, and iPad with Family Sharing).

---

## 3. Complete macOS Version History

### [2.9.1] — 2026-12-17 (Build 26)

#### Added & Hardened
- **25 Field Types (`Address / Map` + `Code Block`) & Six Inline Views:**
  - Added geocoded `Address / Map` fields with per-item and multi-pin interactive Apple Maps views, plus line-numbered syntax-tokenized `Code Block` fields.
  - Promoted `List`, `Gallery`, `Map`, `Table`, `Board`, and `Charts` to inline workspace views in the main window and upgraded the Detail Inspector to Apple Contacts–style in-place editing (`⌘E`) with `⌘Z` Undo and destructive confirmation guards.
- **Save to Curio Share Sheet (`Web Clips`) & Interactive Desktop Widgets:**
  - Added `CurioShareExtension` (`Save to Curio`) with `AES-256-GCM` App Group spooling and non-destructive post-commit acknowledgement for capturing web pages, images, and CSVs.
  - Added `CurioMacWidgets` (`Collection Summary`, `Chart Pulse`, `Gallery Slideshow`, `Pinned Items`) with `.privacySensitive()` redaction for locked collections.
- **Offline Catalog Packs (`LocalCatalogIndex`), 62 Formula Functions & 52 Apple Shortcuts Actions:**
  - Added sub-2 ms air-gapped SQLite FTS5 catalog auto-fill backed by SHA-256-verified `.curiocatalog.json.gz` reference packs.
  - Expanded automation to **52 Apple Shortcuts actions** (`35` bundled starter shortcuts) with production blind `CUR-XXXX` aliases and ephemeral headless biometric auto-relock, paired with **62 built-in formula functions** and exact base-10 `Decimal` `Currency` math.
- **Security, Backup, Sync & Spreadsheet Hardening:**
  - Cross-device `.curioarchive` vault DEK rebinding, bounded LZFSE restore (`>25 MB` archives supported), fail-closed locked-vault backup guards, `MediaVault` pixel-bomb & fail-closed GPS/EXIF stripping, streaming `15 MB` `NetworkBoundaryGuard.secureFetch` enforcement, post-delivery CloudKit and per-peer LAN sync cursors, lossless RFC-4180 CSV/TSV/Markdown/Unicode round-trips, and Xcode Enhanced Security v2 under Swift 6 strict concurrency.

---

### [2.9.0] — 2026-11-23 (Build 19)

#### Added
- **Repeating `Group` Field Type (`FieldKind.group`):**
  - Added `Group` (`square.3.layers.3d`) to `Fields`, supporting 18 item field types in both `User Can Add Any Number` (`+ Add`) and `Fixed Number of Fields` (`1–50` slots) modes, with full FTS5 indexing, `AES-256-GCM` locked-collection encryption, encrypted `MediaVault` image sync, and `ITEM_AT`, `JOIN_ITEMS`, and `COUNT_ITEMS` formula functions.
- **Live Conditional Field Visibility (`ConditionalVisibilityRule`):**
  - Added `"Show Only When Conditions Match"` in `Edit field` with both a multi-clause `AND`/`OR` **Visual Rule Builder** and **Formula** mode, dynamically showing and hiding fields in real time while editing and viewing items.

---

### [2.8.0] — 2026-11-22 (Build 18)

#### Added & Security
- **1-Click Zero-Knowledge Encrypted iCloud Relay (`ZeroKnowledgeiCloudRelay`):**
  - Added opt-in **Encrypted iCloud Relay** alongside **Local Wi-Fi & Hotspot Peer Sync** and **Blind Mailbox Folder**, exchanging QR-keyed `XWingMLKEM768X25519` + `HKDF-SHA256` forward-secret padded `AES-256-GCM` envelopes inside the user's private CloudKit zone (`CurioZeroKnowledgeZone`) with zero plaintext metadata, debounced automatic sync, and strict Offline Mode enforcement.

---

### [2.7.0] — 2026-11-19 (Build 17)

#### Added & Changed
- **Formulas 2.0 & Cursor-Aware Editor:** Expanded financial, date, text, regex, logic, and linked-lookup functions with clickable `{Field}` tokens and an interactive **Formula Reference Guide**.
- **Shortcuts iCloud Privacy Protections & Quick Recipes:** Added blind `CUR-XXXX` aliases (`"Hide Names in iCloud Shortcuts"`), per-collection Shortcuts permissions (`Allowed`, `Require Touch ID`, `Hidden`), **Quick Recipes** (`⌥⌘R`), cross-collection **Move** and **Duplicate**, unified scoped Search, two-finger trackpad swipes, and opt-in **Web Image & Brand Logo Search**.

---

### [2.6.0] — 2026-11-14 (Build 16)

#### Added
- **Universal Launch with iPhone & iPad + Signal-Inspired Post-Quantum Sync (`SignalSyncEngine`):**
  - Per-device `Ed25519` and hybrid `XWingMLKEM768X25519` (`ML-KEM-768` + `X25519`) keys in `ThisDeviceOnly` Keychain, QR pairing verified by **60-digit Safety Numbers** (`5,200` `SHA-512` rounds), fixed-bucket (`4 KB` / `64 KB` / `1 MB`) `LZFSE` + `AES-256-GCM` padded envelopes, per-field Hybrid Logical Clock (`HLC`) Smart Merge, `"Keep on this device only"` collection isolation, PII-scrubbed local `MetricKit` diagnostics, and Universal Purchase continuity across Mac, iPhone, and iPad.

---

### [2.4.0] — 2026-11-12 (Build 14)

#### Added & Security
- **Offline Mode ON by Default & True At-Rest Vaults:** Enforced zero outbound connections on launch, `AES-256-GCM` + AAD encryption of locked collection values and `MediaVault` images, FTS5 token purging on lock, **28-character Crockford decryption keys**, **600,000-round `PBKDF2-HMAC-SHA256`** memory-only passphrases, `.curioarchive` encrypted backups, SQLite `PRAGMA secure_delete = ON`, automatic GPS/EXIF photo stripping, and 30-second expiring concealed clipboard copies.

---

### [2.0.0 – 2.3.7] — 2026-11-12 (Builds 3–13)

#### Added & Changed
- **Three-Column Liquid Glass Workspace, Swift Charts & Automation:** Introduced the three-column Master–List–Detail layout, slide-in Fields Manager edit mode, Apple Liquid Glass toolbar and grouped content cards, native Swift Charts, Apple Shortcuts `AppIntents` with `curio://` deep links, and two-way Numbers & Excel spreadsheet copy/paste sync (`⇧⌘C` / `⌥⌘V`).

---

### [1.0.0 – 1.1.0] — 2026-11-11 to 2026-11-12 (Builds 1–2)

#### Added
- **Initial Release of Curio for Mac:** Clean-room Swift 6 + SQLite3/FTS5 personal database (`CurioCore`), relational links & inverse backlinks, AST Formula & Summary engine, content-addressed `MediaVault`, online catalog auto-fill connectors, Touch ID locks, `AES-256-GCM` `Encrypted Password` fields, `Pinned` items, and StoreKit 2 Free + one-time Pro licensing.
