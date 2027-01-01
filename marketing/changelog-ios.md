# Curio for iPhone & iPad — Official Changelog & Release Notes (`v2.9.2`, Build `40`)

> **Product:** Curio for iPhone & iPad (`com.curiodb.app` · `https://apps.apple.com/app/curio/id6834726486`)  
> **Latest Release:** `v2.9.2` (Build `40`, `2026-12-31`) · Previous baseline `v2.9.2` (Build `39`, `2026-12-26`)  
> **Compatibility:** `iOS 18.0+` (iPhone) and `iPadOS 18.0+` (iPad) — styled natively in Liquid Glass (five-slot iPhone layout `Home / Collections / Notes / Barcodes + detached Search` + spacious three-column iPad workspace, `TARGETED_DEVICE_FAMILY = "1,2"`)  
> **Pricing:** **Curio Free** (`$0` forever — unlimited collections & notebooks, up to 100 items per collection, all **27 field types** and every feature unlocked) + **Curio Pro** (`$12.99 USD one-time` Universal Purchase `com.curiodb.app.pro.lifetime` — buy once on Mac, iPhone, or iPad to unlock unlimited items across all devices with Apple Family Sharing; zero subscriptions)  
> **Companion Changelog:** [Curio for Mac (`marketing/changelog-macos.md`)](changelog-macos.md) · [Unified Index (`../CHANGELOG.md`)](../CHANGELOG.md)

---

## 1. iOS & iPadOS App Store Connect — "What's New in This Version" (`v2.9.2`, Build `40`)

> **Validation:** Plain-text copy-paste block strictly under Apple App Store Connect's `4,000`-character limit (**`2,092 / 4,000` characters** · `2,122` UTF-8 bytes).

```text
Our biggest update yet turns Curio into a complete local-first workspace for collections, block-based notes, PDFs, physical storage, and effortless encrypted sync—plus a major speed overhaul across iPhone and iPad.

• Block-Based Notes & Live Database Embeds: Standalone Notes & Notebooks now feature a "/" Slash block editor (13 block types including checklists, toggles, callouts, quotes, code blocks, and barcodes), live embedded item cards and filtered collection views, unified Linked Notes beneath every item, and automatic rich-text Long Text fields.
• 27th Field Type — File / PDF with Offline OCR: Attach PDFs, receipts, manuals, and warranties—or scan multi-page documents with your camera—with on-device Vision OCR indexed straight into instant search.
• On-Device Intelligence: Describe any collection to auto-generate its schema, turn plain English into validated Curio formulas, and snap receipts or shelves to auto-fill titles, totals, dates, and barcodes—100% on-device.
• Calendar, Timeline & Expiry Alerts: View any date-based collection as a Month Calendar or Timeline agenda, get local on-device notifications for warranties and renewals, hand off to Apple Reminders in one tap, or export .ics files.
• Storage Bins, Lending & Printable QR Labels: Organize Room > Shelf > Box > Item locations, track loaned items with Due Back alerts, and print Avery/A4 QR box sticker sheets via AirPrint or PDF.
• Automatic Zero-QR Encrypted Sync: Devices on the same Apple Account now discover and sync end-to-end encrypted data automatically—no QR code required—while preserving strict Offline Mode and QR Local Wi-Fi sync.
• Redesigned Navigation, Workspace Home & Widgets: Enjoy a faster five-slot iPhone layout (Home, Collections, Notes, Barcodes + detached Search), inline Collection Dashboards, unlimited Pinned items, 7 interactive widgets, and 6 Control Center controls.
• Major Speed & Polish Overhaul: Up to 216x faster collection reads, off-main-thread thumbnail and widget rendering, smoother scrolling, faster incremental sync, and full Dynamic Type and security hardening.
```

---

## 2. Complete iPhone & iPad Version History

### [2.9.2] — 2026-12-31 (Build 40)

#### Block-Based Notes, Live Database Embeds & Rich-Text `Long Text`
- **Block-Based Notes & Notebooks:** Standalone Quick Notes and Notebooks now feature a 13-block `/` Slash editor (`18` commands: Text, Headings 1–3, Checklist, Bulleted/Numbered Lists, Collapsible Toggle List, 5-tone Callouts, Quote, Syntax Code Block, Thin/Bold Dividers, Live Item Preview Cards, Embedded Collection Views, Barcodes/QR), live Markdown prefix triggers, 5-level indentation, and 100% lossless Markdown storage.
- **Notes ↔ Database Bridge & Unified Linked Notes:** Embed live `[[card:...]]` item preview cards and live filtered `[[view:...]]` collection views (with inline `+ New Item`) inside Notes, promote highlighted note text into a collection item in 1 tap, and manage searchable existing-note links and inline rich-text notes beneath every collection item.
- **Automatic Rich-Text `Long Text` (`Short Text` / `Long Text` Rename):** Renamed `Text` → `Short Text` and `Rich / Long Text` → `Long Text` across all 21 repeating `Group` item types, with live-styled headings, Markdown, `[[Document]]` wiki links, interactive checklists, and smart Return continuation.

#### 27th Field Type (`File / PDF` OCR), On-Device AI & Spatial Storage
- **`File / PDF` Attachment Field (`FieldKind.attachment`) & Camera Document Scanner:** Attach PDFs, receipts, manuals, and warranties up to `50 MB` encrypted in `MediaVault`, or scan multi-page paper documents directly with `VNDocumentCameraViewController`, with offline `PDFKit` + Vision OCR indexed directly into SQLite FTS5 search.
- **100% On-Device Intelligence:** Describe a collection in plain English to generate typed fields, picklists, formulas, and expiry alerts; draft validated Curio formulas from plain English; and scan receipts, invoices, or shelves with the camera to auto-fill titles, totals, dates, serials, and barcodes—zero cloud uploads.
- **Calendar & Timeline View + Local Expiry Alerts:** Inline `Calendar` view (`Month` grid + `Timeline` agenda), opt-in local on-device notifications (`UNUserNotificationCenter`) per Date field (zero-leak excluded for locked collections), 1-tap Apple Reminders handoff (`EventKit`), and `.ics` export.
- **Spatial Storage, 1-Tap Lending & AirPrint Avery QR Box Labels:** Nested `Room → Shelf → Box → Item` hierarchy with auto-SKUs and `curio://` QR deep links, 1-tap *Lent To / Due Back* check-out with reminders, and multi-up Avery (`5160`, `5163`, `22806`, `L7163` A4) QR sticker sheets printable via AirPrint or ShareLink PDF.

#### Zero-QR Sync, Redesigned iPhone Navigation, Widgets & Speed Overhaul
- **Automatic Zero-QR Same-Apple-ID Encrypted iCloud Sync & First-Run Welcome:** Devices on the same Apple Account discover and sync post-quantum `XWingMLKEM768X25519` + `AES-256-GCM` envelopes automatically without scanning a QR code; first-run Welcome lets users choose **Encrypted Sync & Clips** or **Strict Offline Air-Gap** (`0` pre-consent outbound packets; saved Web Clips work 100% offline).
- **Redesigned Five-Slot iPhone Navigation & `Workspace Home`:** Replaced the old 4-tab layout with four primary tabs (`Home`, `Collections`, `Notes`, `Barcodes`) plus detached Liquid Glass `Search`, Sync pill & Settings gear in the `Home` top bar, Bento collection headers, Quick-Filter chips, `Inline Dashboard`, and unlimited `Pinned` items.
- **7 Interactive Widgets, 6 Control Center Controls, Notion ZIP Import & Performance (Phases 0–4):** Expanded to `7` Home/Lock Screen widgets (`Workspace Home`, `Rediscover Spotlight`, `Collection Summary`, `Chart Pulse`, `Gallery Slideshow`, `Vault Stats`, `Pinned Items`) + `6` Control Center controls, Notion ZIP workspace import, up to `216×` faster collection reads, off-main-thread thumbnail and widget rendering, and faster incremental E2EE sync.

---

### [2.9.2] — 2026-12-26 (Build 39)

#### Onboarding & Contextual Discovery
- **Streamlined `Getting Started` Collection & Native Apple `TipKit` Hints:**
  - Replaced legacy multi-step onboarding chrome with a focused **`Getting Started`** guide collection (`5` visual guides, `1` pinned welcome item) paired with progressive native Apple **`TipKit`** contextual hints (`CurioSwitchViewsTip`, `CurioCustomizeFieldsTip`, `CurioQuickLinkNotesTip`) and instant reopen / **`Reset Contextual Tips`** actions in `Settings → Help & Guides`.

#### UI, Apple HIG, Accessibility & Dynamic Type (`CurioiOS` & `CurioiOSWidgets`)
- **100% Dynamic Type, `44×44pt` Touch Targets & 4pt Spacing Grid:**
  - Replaced all fixed pixel font sizes across `CurioiOS` and `CurioiOSWidgets` with semantic Dynamic Type styles (`0` `.font(.system(size:))` remaining), ensuring crisp scaling across every accessibility text size up to `AX5`, enforced `>= 44×44pt` tap targets across all interactive buttons, chips, and icon controls, aligned paddings to the `4pt` `CurioSpacing` grid, enabled `.monospacedDigit()` on counts and numeric cells, and eliminated `100%` of inline `"•"` / `"·"` / `"∙"` bullet separators.
- **Cleaner Visual Hierarchy, Contrast, Reduce Motion & VoiceOver:**
  - Added `CurioCardMetrics.elevatedSurface` contrast separation in Dark Mode, luminance-aware `Color.curioAccessibleForeground(hex:colorScheme:)` on badges and pills, `accessibilityDifferentiateWithoutColor` `2pt` selection borders, `accessibilityReduceMotion` guards on animations and pulsing indicators, structured VoiceOver labels/hints/values and toast announcements (`6.0s` / `8.5s` Undo), and progressive-disclosure detail inspector sections.

#### Security, Vault, Extensions & Sync Hardening (`SEC-01` – `SEC-25`)
- **Full-App Face ID / Touch ID Lock Across Shortcuts, Widgets, Share Sheet & App Switcher:**
  - Enforced Full-App Lock (`isAppLockEnabled`) across all **53 Apple Shortcuts / App Intents**, redacted Home Screen & Lock Screen Widget snapshots (`isWorkspaceLocked`), masked `CurioShareExtensioniOS` target catalogs while locked, and deferred incoming `curio://` deep links and files until biometric unlock (`SEC-01`).
  - Automatically dismiss open modal sheets and scrub `@State` revealed secrets upon App Lock (`SEC-03`), added an instant `0`-second auto-lock option, isolated locked-collection `SavedBarcode` items (`SEC-02`), redacted locked-collection titles in Note backlinks (`SEC-06`), and gated `importRecoveryKey` on biometric unlock and verifier validation (`SEC-04`).
- **Share Sheet Data Protection Keychain, Concealed Clipboard & Authenticated LAN Sync:**
  - Unified `CurioShareExtensioniOS` and main-app spool encryption via `kSecUseDataProtectionKeychain` with non-destructive `.quarantine/` recovery, per-entry `402` quota isolation, `ImageIO` pixel-dimension bomb checks, and `defer`-flushed outbound network audit logs (`SEC-21` – `SEC-24`).
  - Extended 45-second expiring `localOnly` `ConcealedClipboard` protection to Wi-Fi, `otpauth://` 2FA, and credential barcodes copied from Barcode Studio parsed details or `.barcode` fields (`SEC-08`), cancelled active `MKLocalSearch` geocoding immediately when Offline Mode toggles ON (`SEC-25`), re-verified DNS on every HTTP redirect (`SEC-10`), and added Ed25519 challenge-response LAN peer authentication, `<= 4 MB` paginated sync envelopes, `256`-step out-of-order ratchet windows, and single-transaction inbound sync commits (`SEC-14` – `SEC-20`).

---

### [2.9.1] — 2026-12-22 (Build 38)

#### Added & Refined (Builds 27–38)
- **Liquid Glass Tutorial Cards, Unified Pulsing Glow & Document → Barcode Studio Library Sync (Build 38):**
  - Upgraded tutorial highlights across iPhone and iPad to a unified, size-preserving rotating/pulsing soft gradient light and contour outline across all buttons, cards, and inputs, paired with compact, larger-text translucent Liquid Glass cards, localized feathered perimeter blur halos, direct checkmark prompts, and unobtrusive bottom-docked placement.
  - Automatically sync document barcodes into Barcode Studio's `Saved` library titled with each document's primary title, enlarged the document barcode `i` button with an icon-only Copy button + pronounced blue text-only `Open in Barcode Studio` button, and cleaned up Barcode Studio previews so only the barcode type appears beneath the image and encoded data lives solely in `Content`.
- **Hands-On Real-UI Sneaker Collection Interactive Tutorial & Grouped Tables (Build 37):**
  - Replaced mock tutorial previews with a 100% real-UI interactive **Sneaker Collection** tour (`SneakerTutorialWorkspaceSeeder`) on iPhone and iPad featuring pulsing glowing target outlines—guiding users through `Model Name` / `Designer` / `Cost`, adding `Condition` + `Photo` + `Total Value` Summary, watching totals update `$630 → $930`, exploring **`Condition`-grouped Table** sections and **Charts**, creating a two-way linked Note, and generating a printable `Code 128` shoebox barcode with inline mini barcode Table cells.
- **First-Open Welcome Card & Interactive Guided Walkthrough (Build 36):**
  - Added a bullet-only **First-Open Welcome Card** (`Offline Mode ON · Zero accounts required`) and event-driven **`OnboardingTourCoordinator`** guiding `Make a Collection → Modify Fields & Lists` and anchoring non-blocking Liquid Glass spotlight callouts across iPhone and iPad.
- **Full-Screen Barcode Studio, `Barcode / QR Code` Field & Live Camera Vision/CoreML Engine:**
  - Added `Barcode / QR Code` (`FieldKind.barcode`, **26 field types** total at release) and full-screen **Barcode Studio** (`Scan`, `Create`, `Saved`) with live camera + `VNDetectBarcodesRequestRevision4` (24 formats) + on-device `CurioBarcodeRegionDetector` CoreML pre-detector, haptic multi-frame lock, **14 concrete ISO 1D/2D encoders** (including pure-Swift `DataMatrix ECC 200` and `PDF417` + batch generation), **20-standard offline structured payload decoding**, workspace document lookup, minimalist save-to-Document / save-to-Note flows, and the `Open Barcode Studio` Apple Shortcut (**53 Apple Shortcuts actions** total).
- **Notes & Notebooks, Two-Way `[[Document]]` Links, Share-to-Note & Note Moving:**
  - Added **Quick Notes** and custom **Notebooks** with Apple Notes–style first-line titles, automatic empty-note discard, Markdown, checklists, tags, photo attachments, embedded barcodes (`Image Only`, `Data Only`, `Image & Data`), **Move Note** across notebooks, and live `@` / `[[Document]]` links with reciprocal backlinks.
  - Upgraded **Save to Curio** (`CurioShareExtensioniOS`) to save links, quotes, text, and images directly into a **New Note** or **Existing Note** via encrypted `ShareSheetNoteBridge` v2 spooling alongside Web Clips and collection items.
- **Full-App Face ID / Touch ID Lock, First-Time Decryption Key Prompt & Live Walkthrough:**
  - Added optional workspace-wide **Face ID / Touch ID App Lock** (`MobileAppLockOverlayView`) with App Switcher privacy blur and auto-lock timeout, plus a guided first-time **28-character Decryption Key** backup sheet (`MobileFirstTimeDecryptionKeySheet`).
  - Added a live, directional **8-step interactive workspace walkthrough** replayable anytime from `Settings → Help`, sectioned Search across Collections, Notes, and Web Clips, and real bundled showcase photos.

#### Added & Hardened (Build 26 · 2026-12-17)
- **Address / Map, Code Block & Six Inline Views:**
  - Added geocoded `Address / Map` fields with per-item and multi-pin interactive Apple Maps views, plus line-numbered syntax-highlighted `Code Block` fields.
  - Promoted `List`, `Gallery`, `Map`, `Table`, `Board`, and `Charts` to inline workspace views on iPhone and iPad with Apple Contacts–style in-place Detail editing.
- **Save to Curio Share Sheet (`Web Clips`), Widgets & Control Center:**
  - Added `CurioShareExtensioniOS` (`Save to Curio`) with `AES-256-GCM` App Group spooling and non-destructive post-commit acknowledgement for Safari pages, links, photos, and CSVs.
  - Added `CurioiOSWidgets` (`Collection Summary`, `Chart Pulse`, `Gallery Slideshow`, `Pinned Items`) and **Control Center** quick-action controls (`Quick Add`, `Scan Barcode`, `Search Collections`, `Open Pinned`, `Lock Vaults`).
- **Offline Catalog Packs, 62 Formula Functions & Security Hardening:**
  - Added sub-2 ms air-gapped SQLite FTS5 catalog auto-fill backed by SHA-256-verified reference packs, **62 built-in formula functions** with exact `Decimal` `Currency` math, cross-device `.curioarchive` vault DEK rebinding, bounded LZFSE restore (`>25 MB` archives), fail-closed GPS/EXIF stripping, streaming `15 MB` `NetworkBoundaryGuard.secureFetch`, lossless RFC-4180 CSV/TSV/Markdown imports, and Xcode Enhanced Security v2 under Swift 6 strict concurrency.

---

### [2.9.0] — 2026-11-23 (Build 19)

#### Added
- **Repeating `Group` Field Type (`FieldKind.group`):** Added multi-value `Group` fields across 18 item field types in unlimited or fixed-slot (`1–50`) modes, with inline editing, FTS5 search, `AES-256-GCM` vault encryption, and `ITEM_AT` / `JOIN_ITEMS` / `COUNT_ITEMS` formula support.
- **Live Conditional Field Visibility:** Added `"Show Only When Conditions Match"` visual `AND`/`OR` and formula rules in `Edit field`, dynamically showing and hiding fields as you view and edit items.

---

### [2.8.0] — 2026-11-22 (Build 18)

#### Added & Security
- **1-Click Zero-Knowledge Encrypted iCloud Relay (`ZeroKnowledgeiCloudRelay`):** Added opt-in **Encrypted iCloud Relay** alongside **Local Wi-Fi & Hotspot Peer Sync** and **Blind Mailbox Folder**, exchanging QR-keyed `XWingMLKEM768X25519` + `AES-256-GCM` padded envelopes in the user's private CloudKit zone with zero plaintext metadata.

---

### [2.7.0] — 2026-11-19 (Build 17)

#### Added & Changed
- **Formulas 2.0, Shortcuts Privacy & Web Image Search:** Added expanded formula functions and interactive Formula Reference Guide, blind `CUR-XXXX` Shortcuts aliases, per-collection Shortcuts biometric permissions, cross-collection Move/Duplicate, unified Search, and opt-in Web Image Search.

---

### [2.6.0] — 2026-11-14 (Build 16)

#### Added
- **Initial Launch of Curio for iPhone & iPad (Universal Purchase):** Full-featured local SQLite + FTS5 database in iOS/iPadOS Liquid Glass with camera ISBN/barcode scanning, Face ID/Touch ID `AES-256-GCM` locked collections, post-quantum `XWingMLKEM768X25519` Encrypted QR Sync (`60-digit Safety Number`), encrypted `.curioarchive` backups, and Universal Purchase continuity with Curio for Mac.
