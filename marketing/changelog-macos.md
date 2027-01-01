# Curio for Mac — Official Changelog & Release Notes (`v2.9.2`, Build `40`)

> **Product:** Curio for Mac (`com.curiodb.app` · `https://apps.apple.com/app/curio/id6834726486`)  
> **Latest Release:** `v2.9.2` (Build `40`, `2026-12-31`) · Previous baseline `v2.9.2` (Build `39`, `2026-12-26`)  
> **Compatibility:** `macOS 15.0` Sequoia or later (Apple silicon `arm64` / `arm64e`, styled natively in macOS Liquid Glass)  
> **Pricing:** **Curio Free** (`$0` forever — unlimited collections & notebooks, up to 100 items per collection, all **27 field types** and every feature unlocked) + **Curio Pro** (`$12.99 USD one-time` Universal Purchase `com.curiodb.app.pro.lifetime` — unlocks unlimited items across Mac, iPhone, and iPad with Apple Family Sharing; zero subscriptions)  
> **Companion Changelog:** [Curio for iPhone & iPad (`marketing/changelog-ios.md`)](changelog-ios.md) · [Unified Index (`../CHANGELOG.md`)](../CHANGELOG.md)

---

## 1. Mac App Store Connect — "What's New in This Version" (`v2.9.2`, Build `40`)

> **Validation:** Plain-text copy-paste block strictly under Apple App Store Connect's `4,000`-character limit (**`2,114 / 4,000` characters** · `2,134` UTF-8 bytes).

```text
Our biggest update yet expands Curio for Mac with block-based Notes & live database embeds, File / PDF attachments with offline OCR, on-device AI tools, Calendar & expiry alerts, printable QR storage labels, automatic Zero-QR encrypted sync, an opt-in Local MCP Server, and a major speed overhaul.

• Block-Based Notes & Live Database Embeds: Write in Quick Notes and Notebooks using an 18-command "/" Slash menu (checklists, collapsible toggles, callouts, quotes, code blocks, dividers, and barcodes), embed live item preview cards and filtered collection tables inside notes, manage unified Linked Notes under every item, and edit rich-text Long Text fields anywhere.
• 27th Field Type — File / PDF with Offline OCR: Attach receipts, manuals, and warranties with native Quick Look preview and offline Vision OCR indexed directly into SQLite FTS5 search.
• On-Device Intelligence & Opt-In Local MCP Server: Generate schemas and validated formulas from plain English, extract receipt fields locally with zero cloud uploads, or enable the loopback-only Local MCP Server (127.0.0.1, Touch ID & App Lock gated) to connect Claude Desktop and Cursor privately.
• Calendar, Timeline & Expiry Alerts: Switch to Calendar & Timeline view, enable local expiry and renewal alerts, send due dates to Apple Reminders, or export .ics schedules.
• Storage Bins, Lending & Printable QR Labels: Map Room > Shelf > Box > Item hierarchies, track loaned items with Due Back alerts, and print multi-up Avery or A4 QR box sticker sheets.
• Automatic Zero-QR Encrypted Sync: Devices on the same Apple Account now sync end-to-end encrypted updates automatically without scanning a QR code—alongside strict Offline Mode and QR Local Wi-Fi sync.
• Workspace Home, Dashboard & Widgets: Browse Pinned & Recent items from Workspace Home, add Bento summaries and Inline Dashboards, pin unlimited items, and use 7 interactive Desktop widgets.
• Major Performance & Typography Polish: Up to 216x faster collection queries, off-main-thread image decoding and widget generation, unified crisp macOS typography, and full Touch ID App Lock hardening.
```

---

## 2. Website & GitHub Release Summary (`v2.9.2`, Build `40`)

Use this concise summary on GitHub Releases, announcements, and `download.html`:

- **Distribution:** Apple App Store Universal Purchase (`https://apps.apple.com/app/curio/id6834726486`) & Open Source (`GPLv3`)
- **System Requirements:** `macOS 15.0+` (Apple silicon) · `iOS 18.0+` · `iPadOS 18.0+`
- **Headline Highlights:**
  - **Block-Based Notes, Live Database Embeds & Automatic Rich-Text `Long Text`:** Standalone Notes & Notebooks now feature a 13-block `/` Slash editor (`18` commands including interactive checklists, collapsible toggles, 5-tone callouts, quotes, syntax code blocks, dividers, and barcodes), live `[[card:...]]` item preview cards and `[[view:...]]` filtered collection embeds, unified item **Linked Notes**, and automatic rich-text formatting in all `Long Text` fields.
  - **27th Field Type — `File / PDF` with Offline Vision OCR:** Attach receipts, warranties, and manuals up to `50 MB` encrypted in `MediaVault` with native macOS `PDFView` / Quick Look previews and offline `PDFKit` + Vision OCR indexed directly into SQLite FTS5.
  - **On-Device Intelligence & Opt-In Local macOS MCP Server:** Describe collections in plain English to generate typed schemas, draft validated Curio formulas, and extract receipt totals/dates/barcodes locally with zero cloud uploads—or enable the loopback-only Local MCP Server (`127.0.0.1`, 256-bit Keychain Bearer auth, Touch ID & App Lock gated) for Claude Desktop and Cursor.
  - **Date Intelligence — Calendar & Timeline View, Expiry Alerts & Apple Reminders:** Switch any collection inline to `Calendar` (`Month` grid + `Timeline` agenda), enable local on-device expiry notifications (zero-leak excluded for locked collections), hand off to Apple Reminders in 1 click, or export `.ics` files.
  - **Spatial Storage (`Room → Shelf → Box → Item`), 1-Click Lending & Avery QR Box Labels:** Map nested physical storage locations, check out loaned gear with automatic Due Back reminders and lending logs, and print multi-up Avery (`5160`, `5163`, `22806`, `L7163` A4) QR box sticker sheets.
  - **Automatic Zero-QR Same-Apple-ID Encrypted iCloud Sync:** Devices on the same Apple Account discover and sync post-quantum `XWingMLKEM768X25519` + `AES-256-GCM` envelopes automatically without scanning a QR code, alongside first-run choice for Strict Offline Air-Gap and optional QR-paired Local Wi-Fi sync.
  - **Workspace Home, Inline Dashboard, 7 Widgets, Notion ZIP Import & Major Speed Overhaul:** New `Workspace Home`, Bento summaries, Quick-Filter chips, unlimited `Pinned` items, `7` Desktop widgets + `6` Control Center controls (`macOS 26+`), Notion ZIP workspace import, up to `216×` faster collection indexing, and off-main-thread thumbnail/widget rendering.
  - **Simple One-Time Pricing:** **Curio Free** (`$0` forever, up to 100 items per collection, every feature unlocked) + **Curio Pro** (`$12.99` one-time Universal Purchase across Mac, iPhone, and iPad with Family Sharing).

---

## 3. Complete macOS Version History

### [2.9.2] — 2026-12-31 (Build 40)

#### Block-Based Notes, Live Database Embeds & Rich-Text `Long Text`
- **Block-Based Notes & Notebooks:** Upgraded standalone Quick Notes and Notebooks to a 13-block editor with an 18-command `/` Slash menu (Text, Headings 1–3, Checklist, Bulleted/Numbered Lists, Collapsible Toggle List, 5-tone Callouts, Quote, Syntax Code Block, Thin/Bold Dividers, Live Item Preview Cards, Embedded Collection Views, Barcodes/QR), live Markdown prefix triggers, `+` / `⋮⋮` block handles, 5-level indentation, and 100% lossless Markdown storage.
- **Notes ↔ Database Bridge & Unified Linked Notes:** Embed live `[[card:...]]` item preview cards and live filtered `[[view:...]]` collection views (with inline `+ New Item`) inside Notes, promote highlighted text into a collection item in 1 click, and manage searchable existing-note links and inline rich-text notes beneath every collection item.
- **Automatic Rich-Text `Long Text` (`Short Text` / `Long Text` Rename):** Renamed `Text` → `Short Text` and `Rich / Long Text` → `Long Text` across all 21 repeating `Group` item types, with live-styled headings, Markdown, `[[Document]]` wiki links, interactive checklists, and smart Return continuation.

#### 27th Field Type (`File / PDF` OCR), On-Device AI & Opt-In Local MCP Server
- **`File / PDF` Attachment Field (`FieldKind.attachment`):** Store encrypted files up to `50 MB` in `MediaVault` with native macOS `PDFView` / Quick Look preview and offline `PDFKit` + Vision OCR indexed into SQLite FTS5.
- **100% On-Device Intelligence:** Describe a collection in plain English to generate typed fields, picklists, formulas, and expiry alerts; draft validated Curio formulas from plain English; and extract receipt totals, dates, serials, and barcodes from photos or PDFs with zero cloud uploads.
- **Opt-In Local macOS MCP Server (`127.0.0.1`):** Loopback-only Model Context Protocol server with 6 tools, 256-bit Keychain Bearer auth, Touch ID & App Lock & locked-vault/secret redaction, and 1-click config export for Claude Desktop and Cursor.

#### Calendar & Timeline, Spatial Storage, Zero-QR Sync & Workspace Overhaul
- **Calendar & Timeline View + Local Expiry Alerts:** Inline `Calendar` view (`Month` 6×7 grid + `Timeline` agenda), opt-in local notifications (`UNUserNotificationCenter`) per Date field, 1-click Apple Reminders handoff (`EventKit`), and `.ics` calendar export.
- **Spatial Storage, 1-Click Lending & Printable Avery QR Box Labels:** Nested `Room → Shelf → Box → Item` hierarchy with auto-SKUs and `curio://` QR deep links, 1-click *Lent To / Due Back* tracking, and multi-up Avery (`5160`, `5163`, `22806`, `L7163` A4) printable PDF sticker sheets.
- **Zero-QR Same-Apple-ID Encrypted iCloud Sync & First-Run Welcome Choice:** Automatic post-quantum E2EE device discovery across the same Apple Account via synchronizable iCloud Keychain + CloudKit/iCloud Drive, paired with a first-run choice between **Encrypted Sync & Clips** and **Strict Offline Air-Gap** (0 pre-consent packets; saved Web Clips work 100% offline).
- **Workspace Home, Inline Dashboard, 7 Widgets, Notion ZIP Import & Performance (Phases 0–4):** Added `Workspace Home`, Bento collection headers, Quick-Filter chips, `Inline Dashboard`, unlimited `Pinned` items, `Workspace Home` / `Rediscover Spotlight` / `Vault Stats` widgets (7 Desktop widgets total), Notion ZIP archive import, unified `CurioTypography`, off-main-thread thumbnail/widget decoding, ~216× faster collection indexing, and ~780× faster cached barcode rendering.

---

### [2.9.2] — 2026-12-26 (Build 39)

#### Onboarding & Contextual Discovery
- **Streamlined `Getting Started` Collection & Native Apple `TipKit` Hints:**
  - Simplified first-run onboarding around a single **`Getting Started`** collection (`5` visual guides, `1` pinned welcome guide) paired with progressive native Apple **`TipKit`** contextual discovery (`CurioSwitchViewsTip`, `CurioCustomizeFieldsTip`, `CurioQuickLinkNotesTip`) and instant reopen / **`Reset Contextual Tips`** actions in `Help` (`⌘?`).

#### UI, Apple HIG & Accessibility (`Curio` & `CurioMacWidgets`)
- **4pt Spacing Grid, Unified `52pt` Modal Headers & Flexible Resizable Sheets:**
  - Standardized `CurioFormMetrics`, pill button paddings, and sidebar row insets onto `CurioSpacing` (`4pt` base grid), unified macOS modal sheet headers at `52pt`, replaced rigid fixed-size sheet frames with `.curioFlexibleSheetFrame(...)` across `100%` of macOS modal sheets, enabled `.monospacedDigit()` on sidebar counts, numeric table columns, and chart counts, made the 3-cover Medium Desktop Widget shelf responsive, and eliminated `100%` of inline `"•"` / `"·"` / `"∙"` bullet separators across app and widget views.
- **Toolbar Decluttering, Keyboard Navigation, Contrast & VoiceOver:**
  - Simplified top-bar chrome and secondary overflow menus with progressive-disclosure inspector sections, restored full macOS keyboard focus rings (`0` `.focusEffectDisabled()`) and arrow-key traversal across List, Gallery, Table, Board, and sheets, adopted luminance-aware `Color.curioAccessibleForeground(hex:colorScheme:)` and stronger Dark Mode card/split-divider contrast with `accessibilityDifferentiateWithoutColor` `2pt` selection borders, enforced `>= 24×24pt` macOS hit targets, added `NSAccessibility` toast announcements (`6.0s` / `8.5s` Undo), and gated hover/selection transitions on `accessibilityReduceMotion`.

#### Security, Vault, Extensions & Sync Hardening (`SEC-01` – `SEC-25`)
- **Full-App Touch ID Lock Across Shortcuts, Widgets, Share Sheet & Windows:**
  - Enforced Full-App Lock (`isAppLockEnabled`) across all **53 Apple Shortcuts / App Intents**, redacted Desktop Widget snapshots (`isWorkspaceLocked`), masked `CurioShareExtension` target catalogs while locked, and deferred incoming `curio://` deep links and file opens until biometric unlock (`SEC-01`).
  - Dismiss open modal sheets and scrub `@State` revealed secrets immediately upon lock (`SEC-03`), expanded `blurWhenInactive` privacy blur across active sheets (`SEC-07`), propagated `NSWindow.sharingType = .none` to attached sheet windows (`SEC-13`), added an instant `0`-second auto-lock option on `didResignActiveNotification` (`SEC-13`), isolated locked-collection `SavedBarcode` items (`SEC-02`), redacted locked-collection titles in Note backlinks (`SEC-06`), and gated `importRecoveryKey` on biometric unlock and verifier verification (`SEC-04`).
- **Share Sheet Data Protection Keychain, Concealed Clipboard & Authenticated LAN Sync:**
  - Unified `CurioShareExtension` and main-app spool encryption via `kSecUseDataProtectionKeychain` with non-destructive `.quarantine/` recovery, per-entry `402` quota isolation, `NSImageRep` pixel-dimension bomb checks, and `defer`-flushed outbound network audit logs (`SEC-21` – `SEC-24`).
  - Extended 45-second expiring `localOnly` `ConcealedClipboard` protection to Wi-Fi, `otpauth://` 2FA, and credential barcodes copied from Barcode Studio parsed details or `.barcode` field context menus (`SEC-08`), cancelled active `MKLocalSearch` geocoding immediately when Offline Mode toggles ON (`SEC-25`), re-verified DNS on every HTTP redirect (`SEC-10`), and added Ed25519 challenge-response LAN peer authentication, `<= 4 MB` paginated sync envelopes, `256`-step out-of-order ratchet windows, and single-transaction inbound sync commits (`SEC-14` – `SEC-20`).

---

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
  - Added `Barcode / QR Code` (`FieldKind.barcode`, **26 field types** total at release) rendering scannable 1D/2D codes on documents with configurable format, card display size (`Compact`, `Standard`, `Large`), image scanning, and 1-click PNG export.
  - Added full-screen **Barcode Studio** (`Scan`, `Create`, `Saved`) with **14 concrete ISO 1D/2D precision encoders** (pure-Swift `DataMatrix ECC 200` across all 30 symbol sizes, pure-Swift `PDF417` & Compact PDF417 with column/row/EC/compaction controls, `QR Code`, `Aztec`, `Code 128` Auto A/B/C, `GS1-128`, `EAN-13` + 2/5-digit add-ons, `EAN-8`, `UPC-A`, `UPC-E`, `ITF-14`, `Code 39`, `Code 93`, `Codabar`) and batch multi-line generation.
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
