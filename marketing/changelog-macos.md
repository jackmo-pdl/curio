# Curio for Mac — Official Changelog & Release Notes (`v2.9.1`)

> **Product:** Curio for Mac (`com.curiodb.app` · `https://apps.apple.com/app/curio/id6834726486`)  
> **Latest Version:** `v2.9.1` (Build `38`) — Released `2026-12-22`  
> **Compatibility:** `macOS 15.0` Sequoia or later (styled natively in macOS Liquid Glass)  
> **Pricing:** **Curio Free** (`$0` forever — unlimited collections & notebooks, up to 100 items per collection, all **26 field types** and every feature unlocked) + **Curio Pro** (`$12.99 USD one-time` Universal Purchase `com.curiodb.app.pro.lifetime` — unlocks unlimited items across Mac, iPhone, and iPad with Apple Family Sharing; zero subscriptions)  
> **Companion Changelog:** [Curio for iPhone & iPad (`marketing/changelog-ios.md`)](changelog-ios.md) · [Unified Index (`../CHANGELOG.md`)](../CHANGELOG.md)

---

## 1. Mac App Store Connect — "What's New in This Version" (`v2.9.1`)

> **Validation:** Plain-text copy-paste block strictly under Apple App Store Connect's `4,000`-character limit (**`1,782 / 4,000` characters** · `1,790` UTF-8 bytes).

```text
Curio 2.9.1 introduces Notes & Notebooks, a full-screen Barcode Studio with 14 precision 1D/2D encoders and an offline 20-standard decoder, expands Curio to 26 field types with Barcode / QR Code, Apple Maps, and Code Blocks, adds Full-App Touch ID Lock and a live 8-step interactive tour, and ships Save to Curio Web Clips, Desktop Widgets, Offline Catalog Packs, and 53 Apple Shortcuts actions.

• Notes & Notebooks + Share to Note: Write Quick Notes (Option-Command-N) and custom Notebooks right alongside your collections with Markdown, checklists, tags, photos, embedded barcodes, note moving, two-way [[Document]] links, and direct Share-to-Note clipping from Safari.
• Barcode Studio & 26 Field Types: Add the new Barcode / QR Code, Address / Map, and Code Block fields, or open Barcode Studio (Option-Command-B) to scan images via Apple Vision + CoreML, decode 20 standards offline (AAMVA IDs, ISBN/ISSN, GS1, FDA UDI/HIBC, boarding passes, Wi-Fi, vCard, 2FA), generate single or batch codes across 14 formats (QR, DataMatrix ECC 200, PDF417, Aztec, Code 128, GS1-128, EAN/UPC, ITF-14, Code 39/93, Codabar), and match or save directly to documents and notes.
• Six Inline Views, Web Clips & Desktop Widgets: Switch inline between List, Gallery, Map, Table, Board, and Swift Charts with in-place editing (Command-E), clip web pages from the Save to Curio Share Sheet, and pin interactive Desktop widgets with automatic lock redaction.
• Full-App Touch ID Lock, Guided Tour & 53 Shortcuts Actions: Shield the entire app with Touch ID (Control-Shift-Command-L), back up your 28-character Decryption Key, auto-fill from sub-2 ms Offline Catalog Packs, explore the live 8-step interactive walkthrough in Help, and automate with 53 Apple Shortcuts actions and 62 formula functions.
```

---

## 2. Website & GitHub Release Summary (`v2.9.1`, Build `38`)

Use this concise summary on `download.html`, GitHub Releases, and announcements:

- **Release:** **Curio 2.9.1** (Build `38`) · Released `2026-12-22`
- **Distribution:** Apple App Store Universal Purchase (`https://apps.apple.com/app/curio/id6834726486`) & Open Source (`GPLv3`)
- **System Requirements:** `macOS 15.0+` · `iOS 18.0+` · `iPadOS 18.0+`
- **Highlights in 2.9.1:**
  - **Notes & Notebooks + Share to Note:** Built-in `Quick Notes` (`⌥⌘N`) and custom `Notebooks` with Markdown, checklists, tags, photos, embedded barcodes, cross-notebook moving, two-way `[[Document]]` links, and direct Share-to-Note capture from the **Save to Curio** Share Sheet.
  - **Barcode Studio & 26 Field Types:** Added `Barcode / QR Code` (`FieldKind.barcode`), `Address / Map` (interactive Apple Maps), and `Code Block`, plus full-screen **Barcode Studio** (`⌥⌘B`) with 14 precision ISO 1D/2D encoders (`QR`, `DataMatrix ECC 200`, `PDF417`, `Aztec`, `Code 128`, `GS1-128`, `EAN-13/8`, `UPC-A/E`, `ITF-14`, `Code 39/93`, `Codabar`), 2-stage Apple Vision Revision 4 + CoreML detection, and 20-standard offline decoding (including AAMVA IDs, GS1, UDI/HIBC, and workspace deep-link matching).
  - **Full-App Touch ID Lock, Hands-On Sneaker Tutorial, Web Clips & Widgets:** Shield the entire workspace with Touch ID (`⌃⇧⌘L`), save **Web Clips** and pin interactive Desktop widgets with automatic lock redaction, walk through the **100% real-UI interactive Sneaker Collection tour** in Help (`⌘?`) with Single-Select grouped Table views and inline `Code 128` barcodes, search sub-2 ms **Offline Catalog Packs**, and automate across **53 Apple Shortcuts actions** and **62 built-in formula functions**.
  - **Simple One-Time Pricing:** **Curio Free** (`$0` forever, up to 100 items per collection, every feature unlocked) + **Curio Pro** (`$12.99` one-time Universal Purchase across Mac, iPhone, and iPad with Family Sharing).

---

## 3. Complete macOS Version History

### [2.9.1] — 2026-12-22 (Build 38)

#### Added & Refined (Builds 27–38)
- **Liquid Glass Tutorial Cards, Unified Pulsing Glow & Document → Barcode Studio Library Sync (Build 38):**
  - Upgraded tutorial target highlights to a unified, size-preserving rotating/pulsing soft gradient light and contour outline across all buttons, cards, and input boxes, paired with compact, larger-text translucent Liquid Glass tutorial cards, localized feathered dark/blurry perimeter halos, direct checkmark prompts, and bottom-trailing docked placement so collection items and live Summary totals stay completely unobstructed.
  - Automatically sync document barcodes into Barcode Studio's `Saved` library titled with each document's primary title, enlarged the document barcode `i` button and redesigned its encoded-data popover (icon-only Copy button + pronounced blue text-only `Open in Barcode Studio` button), and cleaned up Barcode Studio previews so only the barcode type appears beneath the image and encoded data lives solely in `Content`.
- **Hands-On Real-UI Sneaker Collection Interactive Tutorial, Grouped Tables & Xcode Organizer Registration (Build 37):**
  - Replaced mock tutorial stage cards with a 100% real-UI interactive **Sneaker Collection** tour (`SneakerTutorialWorkspaceSeeder`) featuring pulsing glowing target outlines and modal-sheet guide callouts—walking through pre-filled `Model Name` / `Designer` / `Cost` fields, `Condition` single-select + `Photo` + `Total Value` summary creation, live `$630 → $930` summary updates on a 3rd sneaker, **`Condition`-grouped Table** sections and live **Charts**, two-way `[[Document]]` **New Linked Note** creation, and printable `Code 128` shoebox barcode generation rendered in both the Detail Inspector and Table cells.
  - Added Single-Select `Group By` sections and scannable mini barcode cells in macOS Table view, one-click **`Generate Barcode…`** buttons on empty barcode fields, **`Collection Summary Totals…`** shortcuts inside Fields, and automatic `~/Library/Developer/Xcode/Archives/` registration + `--open-xcode` launch in `scripts/build_appstore.sh`.
- **First-Open Welcome Card, `OnboardingTourCoordinator` & Dynamic Spotlight Walkthrough (Build 36):**
  - Added a bullet-only **First-Open Welcome Card** (`Offline Mode ON · Zero accounts required`) and event-driven **`OnboardingTourCoordinator`** state machine connecting **`Make a Collection → Modify Fields & Lists`** as one hands-on schema flow, anchoring non-blocking Liquid Glass spotlight callouts via `Anchor<CGRect>` preferences across `Add & Link Items`, `Views & Charts`, and `Notes & Notebooks`, and leaving self-explanatory stages (`Barcode Studio`, `Web Clips`, `How It All Connects`) unlocked for `1`-click progression.
- **Full-Screen Barcode Studio (`⌥⌘B`), `Barcode / QR Code` Field Type & Vision/CoreML Engine:**
  - Added `Barcode / QR Code` (`FieldKind.barcode`, **26 field types** total) rendering scannable 1D/2D codes on documents with configurable format, card display size (`Compact`, `Standard`, `Large`), image scanning, and 1-click PNG export.
  - Added full-screen **Barcode Studio** (`Scan`, `Create`, `Saved`) with **14 concrete ISO 1D/2D precision encoders** (pure-Swift `DataMatrix ECC 200` across all 30 symbol sizes, pure-Swift `PDF417` & Compact PDF417 with column/row/EC/compaction controls, `QR Code`, `Aztec`, `Code 128` Auto A/B/C, `GS1-128`, `EAN-13` + 2/5-digit add-ons, `EAN-8`, `UPC-A`, `UPC-E`, `ITF-14`, `Code 39`, `Code 93`, `Codabar`), batch multi-line generation, and a byte-exact **AAMVA Driver's License / ID** credential builder.
  - Added 2-stage `BarcodeVisionDetector` (`VNDetectBarcodesRequestRevision4` across 24 symbologies + on-device `CurioBarcodeRegionDetector` CoreML pre-detector with rectangle crop enhancement + multi-frame consensus), **20-standard offline structured payload decoding**, workspace document/deep-link matching, minimalist save-to-Document / save-to-Note flows, and the `Open Barcode Studio` Apple Shortcut (**53 Apple Shortcuts actions** total).
- **Notes & Notebooks (`⌥⌘N`), Two-Way `[[Document]]` Links, Share-to-Note & Note Moving:**
  - Added **Quick Notes** and custom **Notebooks** in the sidebar with Apple Notes–style first-line titles, automatic empty-note discard on exit, Markdown, checklists, tags, cover banners & photo attachments, inline embedded barcodes (`Image Only`, `Data Only`, `Image & Data`), **Move Note** across notebooks, and live `@` / `[[Document]]` links with reciprocal backlinks on referenced items.
  - Upgraded `CurioShareExtension` (**Save to Curio**) to clip links, quotes, text, and images directly into a **New Note** or **Existing Note** (`ShareSheetNoteBridge` binary v2 `AES-256-GCM` spooling) in addition to Web Clips and collection items.
- **Full-App Touch ID Lock (`⌃⇧⌘L`), First-Time Decryption Key Prompt, Live 8-Step Walkthrough & HIG Polish:**
  - Added optional workspace-wide **Touch ID App Lock** (`MacAppLockOverlayView`) on launch, auto-lock timeout, and `⌃⇧⌘L`, plus a guided first-time **28-character Decryption Key** copy/save prompt (`MacFirstTimeDecryptionKeySheet`).
  - Replaced static onboarding modal with a live, directional **8-step interactive workspace walkthrough** (`Make a Collection` through `How It All Connects`) replayable anytime from `Settings → Help` (`⌘?`), added sectioned global search across Collections, Notes, and Web Clips, bundled real showcase photos, and refined top-bar spacing and collection deletion safety.

#### Added & Hardened (Build 26 · 2026-12-17)
- **Address / Map, Code Block & Six Inline Views:**
  - Added geocoded `Address / Map` fields with per-item and multi-pin interactive Apple Maps views (`⇧⌘M`), plus line-numbered syntax-tokenized `Code Block` fields.
  - Promoted `List`, `Gallery`, `Map`, `Table`, `Board`, and `Charts` to inline workspace views in the main window and upgraded the Detail Inspector to Apple Contacts–style in-place editing (`⌘E`) with `⌘Z` Undo and destructive confirmation guards.
- **Save to Curio Share Sheet (`Web Clips`) & Interactive Desktop Widgets:**
  - Added `CurioShareExtension` (`Save to Curio`) with `AES-256-GCM` App Group spooling and non-destructive post-commit acknowledgement for capturing web pages, images, and CSVs.
  - Added `CurioMacWidgets` (`Collection Summary`, `Chart Pulse`, `Gallery Slideshow`, `Pinned Items`) with `.privacySensitive()` redaction for locked collections.
- **Offline Catalog Packs (`LocalCatalogIndex`), 62 Formula Functions & Apple Shortcuts Suite:**
  - Added sub-2 ms air-gapped SQLite FTS5 catalog auto-fill backed by SHA-256-verified `.curiocatalog.json.gz` reference packs.
  - Expanded automation with `35` bundled starter shortcuts, production blind `CUR-XXXX` aliases, and ephemeral headless biometric auto-relock, paired with **62 built-in formula functions** and exact base-10 `Decimal` `Currency` math.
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
