# Curio for iPhone & iPad — Official Changelog & Release Notes (`v2.9.1`)

> **Product:** Curio for iPhone & iPad (`com.curiodb.app`, Universal `TARGETED_DEVICE_FAMILY: "1,2"` · `https://apps.apple.com/app/curio/id6834726486`)  
> **Latest Version:** `v2.9.1` (Build `38` — synced with Curio 2.9.1 for Mac)  
> **Release Date:** `2026-12-22`  
> **Compatibility:** `iOS 18.0+` & `iPadOS 18.0+` (styled natively in Liquid Glass)  
> **Pricing:** **Curio Free** (`$0` forever — unlimited collections & notebooks, up to 100 items per collection, all **26 field types** and every feature unlocked) + **Curio Pro** (`$12.99 USD one-time` Universal Purchase `com.curiodb.app.pro.lifetime` — unlocks unlimited items across iPhone, iPad, and Mac with Apple Family Sharing; zero subscriptions)  
> **Companion Changelog:** [Curio for Mac (`marketing/changelog-macos.md`)](changelog-macos.md) · [Unified Index (`../CHANGELOG.md`)](../CHANGELOG.md)

---

## 1. iOS App Store Connect — "What's New in This Version" (`v2.9.1`)

> **Validation:** Plain-text copy-paste block strictly under Apple App Store Connect's `4,000`-character limit (**`1,748 / 4,000` characters** · `1,756` UTF-8 bytes).

```text
Curio 2.9.1 introduces Notes & Notebooks, a full-screen Barcode Studio with 14 precision 1D/2D encoders and an offline 20-standard decoder, expands Curio on iPhone and iPad to 26 field types with Barcode / QR Code, Apple Maps, and Code Blocks, adds Full-App Face ID Lock and a live 8-step interactive tour, and ships Save to Curio Web Clips, Widgets, Offline Catalog Packs, and 53 Apple Shortcuts actions.

• Notes & Notebooks + Share to Note: Write Quick Notes and custom Notebooks alongside your collections with Markdown, checklists, tags, photos, embedded barcodes, note moving, two-way [[Document]] links, and direct Share-to-Note clipping from Safari or any app.
• Barcode Studio & 26 Field Types: Add the new Barcode / QR Code, Address / Map, and Code Block fields, or open Barcode Studio to scan with live camera, Apple Vision + CoreML, decode 20 standards offline (AAMVA IDs, ISBN/ISSN, GS1, FDA UDI/HIBC, boarding passes, Wi-Fi, vCard, 2FA), generate single or batch codes across 14 formats (QR, DataMatrix ECC 200, PDF417, Aztec, Code 128, GS1-128, EAN/UPC, ITF-14, Code 39/93, Codabar), and match or save directly to documents and notes.
• Six Inline Views, Web Clips & Widgets: Switch inline between List, Gallery, Map, Table, Board, and Swift Charts with 1-tap checkboxes, ratings, and in-place editing, clip web pages via the Save to Curio Share Sheet, and pin Home Screen, Lock Screen, and Control Center widgets.
• Full-App Face ID Lock, Guided Tour & 53 Shortcuts Actions: Shield the entire app with Face ID or Touch ID, back up your 28-character Decryption Key, auto-fill from sub-2 ms Offline Catalog Packs, explore the live 8-step interactive tour in Help, and automate with 53 Apple Shortcuts actions and 62 formula functions.
```

---

## 2. Complete iOS & iPadOS Version History

### [2.9.1] — 2026-12-22 (Build 38)

#### Added & Refined (Builds 27–38)
- **Liquid Glass Tutorial Cards, Unified Pulsing Glow & Document → Barcode Studio Library Sync (Build 38):**
  - Upgraded tutorial target highlights on iPhone and iPad to a unified, size-preserving rotating/pulsing soft gradient light and contour outline across all buttons, cards, and input boxes, paired with compact, larger-text translucent Liquid Glass tutorial cards, localized feathered dark/blurry perimeter halos, direct checkmark prompts, and bottom-docked placement so collection items and live Summary totals stay completely unobstructed.
  - Automatically sync document barcodes into Barcode Studio's `Saved` library titled with each document's primary title, enlarged the document barcode `i` button and redesigned its encoded-data popover (icon-only Copy button + pronounced blue text-only `Open in Barcode Studio` button), and cleaned up Barcode Studio previews so only the barcode type appears beneath the image and encoded data lives solely in `Content`.
- **Hands-On Real-UI Sneaker Collection Interactive Tutorial & Grouped Table Views (Build 37):**
  - Replaced mock tutorial stage cards on iPhone and iPad with a 100% real-UI interactive **Sneaker Collection** tour (`SneakerTutorialWorkspaceSeeder`) featuring pulsing glowing button highlights and modal-sheet guide banners—walking through pre-filled `Model Name` / `Designer` / `Cost` fields, `Condition` single-select + `Photo` + `Total Value` summary setup, live `$630 → $930` summary updates on a 3rd sneaker, **`Condition`-grouped Table** sections and live **Charts**, two-way `[[Document]]` **New Linked Note** creation, and printable `Code 128` shoebox barcode generation rendered in both item details and Table rows.
  - Added Single-Select `Group By` sections and scannable mini barcode cells in Table view on iPhone and iPad, plus one-tap **`Generate Barcode…`** buttons on empty barcode fields and **`Collection Summary Totals…`** shortcuts inside Fields.
- **First-Open Welcome Card, `OnboardingTourCoordinator` & Dynamic Spotlight Walkthrough (Build 36):**
  - Added a bullet-only **First-Open Welcome Card** (`Offline Mode ON · Zero accounts required`) and event-driven **`OnboardingTourCoordinator`** state machine connecting **`Make a Collection → Modify Fields & Lists`** into one hands-on flow, anchoring non-blocking Liquid Glass callouts via `Anchor<CGRect>` preferences across iPhone Compact and iPad Regular layouts, and unlocking instant `Next` / `Done` progression on self-explanatory overview stages.
- **Full-Screen Barcode Studio, `Barcode / QR Code` Field Type & Vision/CoreML Scanner:**
  - Added `Barcode / QR Code` (`FieldKind.barcode`, **26 field types** total) rendering scannable 1D/2D codes on items with configurable format, card display size (`Compact`, `Standard`, `Large`), live camera/photo scanning, and 1-tap PNG share/export.
  - Added full-screen **Barcode Studio** (`Scan`, `Create`, `Saved`) with **14 concrete ISO 1D/2D precision encoders** (pure-Swift `DataMatrix ECC 200` across all 30 symbol sizes, pure-Swift `PDF417` & Compact PDF417 with column/row/EC/compaction controls, `QR Code`, `Aztec`, `Code 128` Auto A/B/C, `GS1-128`, `EAN-13` + 2/5-digit add-ons, `EAN-8`, `UPC-A`, `UPC-E`, `ITF-14`, `Code 39`, `Code 93`, `Codabar`), batch multi-line generation, and a byte-exact **AAMVA Driver's License / ID** credential builder.
  - Upgraded live camera and photo barcode detection with 2-stage `BarcodeVisionDetector` (`VNDetectBarcodesRequestRevision4` across 24 symbologies + on-device `CurioBarcodeRegionDetector` CoreML pre-detector with rectangle crop enhancement + multi-frame consensus), **20-standard offline structured payload decoding**, instant workspace document/deep-link matching, minimalist destination pickers for saving to Documents or Notes, and the `Open Barcode Studio` Apple Shortcut (**53 Apple Shortcuts actions** total).
- **Notes & Notebooks, Two-Way `[[Document]]` Links, Share-to-Note & Note Moving:**
  - Added **Quick Notes** and custom **Notebooks** in `Collections` with Apple Notes–style first-line titles, automatic empty-note discard on exit, Markdown, checklists, tags, cover banners & `PhotosPicker` attachments, inline embedded barcodes (`Image Only`, `Data Only`, `Image & Data`), **Move Note** across notebooks, and live `@` / `[[Document]]` links with reciprocal backlinks on referenced items.
  - Upgraded `CurioiOSShareExtension` (**Save to Curio**) to clip links, quotes, text, and photos directly into a **New Note** or **Existing Note** (`ShareSheetNoteBridge` binary v2 `AES-256-GCM` spooling) alongside Web Clips and collection items.
- **Full-App Face ID / Touch ID Lock, First-Time Decryption Key Prompt, Live 8-Step Walkthrough & HIG Polish:**
  - Added optional workspace-wide **Face ID / Touch ID App Lock** (`MobileAppLockOverlayView`) on launch and background auto-lock timeout, plus a guided first-time **28-character Decryption Key** copy/save prompt.
  - Replaced static onboarding modal with a live, directional **8-step interactive workspace walkthrough** (`Make a Collection` through `How It All Connects`) adapted to compact iPhone and regular iPad layouts and replayable anytime in `Settings → Help`, added sectioned Search across Collections, Notes, and Web Clips, bundled real showcase photos, and fixed collection-deletion state cleanup.

#### Added & Hardened (Build 26 · 2026-12-17)
- **Address / Map, Code Block, Six Inline Views & Separated Search Tab:**
  - Added geocoded `Address / Map` fields with interactive Apple Maps previews and collection maps, plus line-numbered syntax-tokenized `Code Block` fields.
  - Promoted `List`, `Gallery`, `Map`, `Table`, `Board`, and `Charts` to inline workspace modes, added Apple Contacts–style in-place item editing with 1-tap inline checkboxes/ratings and `"Deleted • Undo"` recovery toasts, and organized iPhone navigation into `Collections`, `Sync`, `Settings`, and a separated `Search` tab.
- **Save to Curio Share Sheet (`Web Clips`) & Interactive Widgets:**
  - Added `CurioiOSShareExtension` with `AES-256-GCM` App Group spooling, pixel-bomb guards, and post-commit acknowledgement for clipping web pages, images, and CSVs.
  - Added `CurioiOSWidgets` (`Collection Summary`, `Chart Pulse`, `Gallery Slideshow`, `Pinned Items`) and Control Center controls with automatic `.privacySensitive()` redaction for locked collections.
- **Offline Catalog Packs (`LocalCatalogIndex`), 62 Formula Functions & Apple Shortcuts Suite:**
  - Added sub-2 ms offline SQLite FTS5 catalog search backed by SHA-256-verified `.curiocatalog.json.gz` reference packs alongside live `VisionKit` camera barcode scanning.
  - Expanded automation with `35` bundled starter shortcuts, blind `CUR-XXXX` aliases, and ephemeral headless Face ID auto-relock, paired with **62 built-in formula functions** and exact base-10 `Currency` math.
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
