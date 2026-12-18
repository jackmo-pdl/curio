# Curio for iPhone & iPad — Official Changelog & Release Notes (`v2.9.1`)

> **Product:** Curio for iPhone & iPad (`com.curiodb.app`, Universal `TARGETED_DEVICE_FAMILY: "1,2"` · `https://apps.apple.com/app/curio/id6834726486`)  
> **Latest Version:** `v2.9.1` (Build `26` — synced with Curio 2.9.1 for Mac)  
> **Release Date:** `2026-12-17`  
> **Compatibility:** `iOS 18.0+` & `iPadOS 18.0+` (styled natively in Liquid Glass)  
> **Pricing:** **Curio Free** (`$0` forever — unlimited collections, up to 100 items per collection, all **25 field types** and every feature unlocked) + **Curio Pro** (`$12.99 USD one-time` Universal Purchase `com.curiodb.app.pro.lifetime` — unlocks unlimited items across iPhone, iPad, and Mac with Apple Family Sharing; zero subscriptions)  
> **Companion Changelog:** [Curio for Mac (`marketing/changelog-macos.md`)](changelog-macos.md) · [Unified Index (`../CHANGELOG.md`)](../CHANGELOG.md)

---

## 1. iOS App Store Connect — "What's New in This Version" (`v2.9.1`)

> **Validation:** Plain-text copy-paste block strictly under Apple App Store Connect's `4,000`-character limit (**`1,396 / 4,000` characters** · `1,406` UTF-8 bytes).

```text
Curio 2.9.1 expands Curio on iPhone and iPad to 25 field types with interactive Apple Maps and Code Blocks, adds the Save to Curio Share Sheet for Web Clips, introduces interactive Home Screen and Control Center Widgets plus sub-2 ms Offline Catalog Packs, and hardens backups, sync, Shortcuts, and spreadsheet imports.

• 25 Field Types, Apple Maps & Six Inline Views: Pin locations with the new Address / Map field, store syntax-styled Code Blocks, nest Repeating Group fields with conditional visibility, and switch inline between List, Gallery, Map, Table, Board, and Swift Charts—with 1-tap inline checkboxes, ratings, and in-place editing.
• Web Clips & Interactive Widgets: Clip web pages, images, and CSVs from anywhere in iOS via the Save to Curio Share Sheet, and pin Collection Summary, Chart Pulse, Gallery Slideshow, and Pinned Items widgets to your Home Screen, Lock Screen, and Control Center.
• Offline Catalog Packs: Auto-fill books, films, vinyl, games, artworks, and reference records in under 2 ms completely offline alongside live camera barcode scanning.
• 52 Apple Shortcuts Actions, 62 Formula Functions & Hardened Backups: Automate workflows with blind CUR-XXXX aliases (35 starter shortcuts included), compute exact base-10 Currency totals across 62 built-in formula functions, and restore cross-device encrypted .curioarchive backups with bundled photos and vault keys.
```

---

## 2. Complete iOS & iPadOS Version History

### [2.9.1] — 2026-12-17 (Build 26)

#### Added & Hardened
- **25 Field Types (`Address / Map` + `Code Block`), Six Inline Views & Separated Search Tab:**
  - Added geocoded `Address / Map` fields with interactive Apple Maps previews and collection maps, plus line-numbered syntax-tokenized `Code Block` fields.
  - Promoted `List`, `Gallery`, `Map`, `Table`, `Board`, and `Charts` to inline workspace modes, added Apple Contacts–style in-place item editing with 1-tap inline checkboxes/ratings and `"Deleted • Undo"` recovery toasts, and organized iPhone navigation into `Collections` (housing `Pinned`, `Web Clips`, and `Collections`), `Sync`, `Settings`, and a separated `Search` tab.
- **Save to Curio Share Sheet (`Web Clips`) & Interactive Widgets:**
  - Added `CurioiOSShareExtension` with `AES-256-GCM` App Group spooling, pixel-bomb guards, and post-commit acknowledgement for clipping web pages, images, and CSVs.
  - Added `CurioiOSWidgets` (`Collection Summary`, `Chart Pulse`, `Gallery Slideshow`, `Pinned Items`) and Control Center controls with automatic `.privacySensitive()` redaction for locked collections.
- **Offline Catalog Packs (`LocalCatalogIndex`), 62 Formula Functions & 52 Apple Shortcuts Actions:**
  - Added sub-2 ms offline SQLite FTS5 catalog search backed by SHA-256-verified `.curiocatalog.json.gz` reference packs alongside live `VisionKit` camera barcode scanning.
  - Expanded automation to **52 Apple Shortcuts actions** (`35` bundled starter shortcuts) with blind `CUR-XXXX` aliases and ephemeral headless Face ID auto-relock, paired with **62 built-in formula functions** and exact base-10 `Currency` math.
- **Security, Backup, Sync & Codec Hardening:**
  - Cross-device `.curioarchive` vault DEK rebinding, bounded LZFSE restore (`>25 MB` archives supported), cold-launch StoreKit 2 Pro entitlement verification, revealed secret `@State` scrubbing on auto-lock, streaming `15 MB` `NetworkBoundaryGuard` enforcement, post-delivery CloudKit and per-peer LAN sync cursors, lossless RFC-4180 CSV/TSV/Markdown/Unicode round-trips, and Xcode Enhanced Security v2 (`arm64e` + checked pointer arithmetic) under Swift 6 strict concurrency.

---

### [2.9.0] — 2026-11-23 (Build 19)

#### Added
- **Repeating `Group` Field Type (`FieldKind.group`):**
  - Added `Group` (`square.3.layers.3d`) to `Fields` on iPhone and iPad across 18 item field types in Dynamic (`+ Add`) and Fixed Count (`1–50` slots) modes, with FTS5 indexing, `AES-256-GCM` locked-collection encryption, encrypted `MediaVault` photo sync, and `ITEM_AT`, `JOIN_ITEMS`, and `COUNT_ITEMS` formula functions.
- **Live Conditional Field Visibility (`ConditionalVisibilityRule`):**
  - Added `"Show Only When Conditions Match"` in `Edit field` with multi-clause `AND`/`OR` **Visual Rules** and **Formula** mode, dynamically showing and hiding dependent fields in real time.

---

### [2.8.0] — 2026-11-22 (Build 18)

#### Added & Security
- **1-Click Zero-Knowledge Encrypted iCloud Relay (`ZeroKnowledgeiCloudRelay`):**
  - Added opt-in **Encrypted iCloud Relay** inside `Sync → Sync Transport & Options` alongside **Local Wi-Fi & Hotspot Peer Sync** and **Blind Mailbox Folder**, syncing QR-keyed `XWingMLKEM768X25519` + `HKDF-SHA256` padded `AES-256-GCM` envelopes over Wi-Fi or cellular with zero plaintext metadata and strict Offline Mode enforcement.

---

### [2.7.0] — 2026-11-19 (Build 17)

#### Added & Changed
- **Native Apple Shortcuts, Formulas 2.0 & Touch Swipes:** Brought `CurioAppIntents` with blind `CUR-XXXX` aliases and per-collection Face ID gates to iPhone and iPad, expanded financial/date/text/regex/lookup formula functions with an interactive **Formula Reference Guide**, and added Quick Recipes, full-swipe `Pin / Share / Delete` gestures, and opt-in **Web Image & Brand Logo Search**.

---

### [2.6.0] — 2026-11-14 (Build 16 · Initial Universal Release)

#### Added
- **Curio for iPhone & iPad (`CurioiOS`):**
  - Native Liquid Glass iPhone workspace and three-column iPad `NavigationSplitView` sharing the `CurioCore` SQLite3 + FTS5 database, live `VisionKit` ISBN/EAN/UPC barcode & QR pairing scanner, GPS/EXIF-scrubbed `PhotosPicker` import, Face ID `AES-256-GCM` locked collections (`28-character decryption key` or `600,000-round PBKDF2` memory-only passphrase), 30-second expiring `localOnly` clipboard, App Switcher blur shield, post-quantum `XWingMLKEM768X25519` QR sync (`60-digit Safety Number` + per-field `HLC` Smart Merge), PII-scrubbed local `MetricKit` diagnostics, and one-time **Curio Pro** Universal Purchase (`$12.99` with Family Sharing).
