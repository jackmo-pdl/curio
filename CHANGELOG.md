# Changelog

All notable changes to **Curio** across **Mac**, **iPhone**, and **iPad** are documented in this master index.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## Platform Changelogs & Release Notes

- **[Curio for Mac Changelog & Release Notes (`marketing/changelog-macos.md`)](marketing/changelog-macos.md)** — Complete release history (`v2.9.2` Build `39` down to `v1.0.0` Build `1`), Mac App Store "What's New" copy, and release summary.
- **[Curio for iPhone & iPad Changelog & Release Notes (`marketing/changelog-ios.md`)](marketing/changelog-ios.md)** — Complete iOS & iPadOS release history (`v2.9.2` Build `39` down to `v2.6.0` Build `16`) and iOS App Store Connect "What's New" copy.

## Product & Distribution Summary

| Attribute | Details |
|---|---|
| **Current Release** | **Curio 2.9.2** (`v2.9.2`, Build `39`) — `2026-12-26` |
| **App Store Listing** | `Curio: Database & Organizer` (`com.curiodb.app` · [Universal Purchase](https://apps.apple.com/app/curio/id6834726486) across Mac, iPhone, and iPad) |
| **System Requirements** | `macOS 15.0+` (Apple silicon) · `iOS 18.0+` / `iPadOS 18.0+` (styled natively in Liquid Glass) |
| **Pricing & Licensing** | **Curio Free** (`$0` forever — unlimited collections & notebooks, up to **100 items per collection**, all **26 field types** and every feature unlocked) + **Curio Pro** (**\$12.99 USD one-time** Universal Purchase `com.curiodb.app.pro.lifetime`, unlocks unlimited items across Mac, iPhone, and iPad with Apple Family Sharing, zero subscriptions) |

---

## [Unreleased]

- _Queued for `Build 40+`: Screen-by-screen `#if os(macOS)` `.system(size:)` → `CurioTypography` visual polish segments (`3A`–`3D` in [`tasks/todo.md`](tasks/todo.md))._

---

## [2.9.2] — 2026-12-26 (Build 39 · Mac, iPhone & iPad)

Curio 2.9.2 streamlines first-run onboarding around a single **`Getting Started`** guide collection paired with progressive native Apple **`TipKit`** hints, completes a **10-item Apple HIG, Liquid Glass, Dynamic Type, 4pt Grid, and Accessibility overhaul** across Mac, iPhone, iPad, and Widgets, and resolves **`25 / 25` Security & Privacy Audit findings (`SEC-01` – `SEC-25`)** alongside **`81 / 81` Master Cross-Subsystem Audit findings (`CURIO-001` – `CURIO-081`)**.

### Onboarding & Contextual Discovery (`Shared / CurioCore` · `Mac` · `iPhone & iPad`)
- **Streamlined `Getting Started` Collection & Native Apple `TipKit` Discovery:**
  - Simplified onboarding around a single **`Getting Started`** collection (`5` visual guides with `1` pinned welcome item) so first-time workspaces open cleanly without modal lock-in or duplicate guide folders. ([Mac →](marketing/changelog-macos.md#292--2026-12-26-build-39) · [iOS →](marketing/changelog-ios.md#292--2026-12-26-build-39))
  - Integrated progressive native Apple **`TipKit`** contextual hints (`CurioSwitchViewsTip`, `CurioCustomizeFieldsTip`, `CurioQuickLinkNotesTip`) plus instant reopen and **`Reset Contextual Tips`** actions in `Help` (`⌘?` on Mac) and `Settings → Guides` (iPhone & iPad).

### UI, Apple HIG, Liquid Glass & Accessibility (`Mac` · `iPhone & iPad` · `Widgets & Extensions`)
- **Dynamic Type (`100%` on iOS & Widgets), Semantic Typography & Monospaced Counts (`Items #1, #7`):**
  - Migrated `100%` of `CurioiOS` and `CurioWidgetsShared` views onto semantic Dynamic Type styles and `@ScaledMetric` dimensions (`0` fixed `.font(.system(size:))` calls on iOS or widgets), defined `CurioTypography` v2 (`11–22pt` integer token scale on macOS), enabled `.monospacedDigit()` across sidebar counts, numeric table cells, and chart counts, and eliminated `100%` of inline `"•"` / `"·"` / `"∙"` bullet separators across app and widget targets.
- **4pt Spacing Grid (`CurioSpacing`), Unified `52pt` Headers, Flexible Sheets & Responsive Widgets (`Item #7`):**
  - Standardized `CurioFormMetrics`, pill button paddings, and sidebar row insets onto a `4pt` base scale, unified all macOS modal headers at `52pt`, replaced rigid fixed-size sheet frames with `.curioFlexibleSheetFrame(...)` across `100%` of macOS modal sheets, and made the 3-cover Medium Widget shelf responsive on compact `320pt` widths.
- **Toolbar Simplification, Mac Keyboard Navigation & iPad Spatial Split-View Parity (`Items #3, #4, #5, #6`):**
  - Simplified macOS and iOS/iPadOS top-bar chrome and secondary overflow menus, added progressive disclosure to inspector and editor sections, restored full macOS keyboard focus rings (`0` `.focusEffectDisabled()`) and arrow-key traversal across List, Gallery, Table, Board, and sheets, unified iPad `NavigationSplitView` spatial parity across `Collections`, `Pinned`, `Sync`, and `Settings`, and extracted `MobilePinnedAndNewCollectionViews.swift` so every Swift file stays `< 2,500` lines.
- **WCAG Contrast, VoiceOver, `AX1–AX5` Layout Reflow & Reduce Motion (`Items #8, #9, #10`):**
  - Adopted luminance-aware `Color.curioAccessibleForeground(hex:colorScheme:)` across collection/guide badges and link pickers, strengthened Dark Mode card and split-divider contrast, added `accessibilityDifferentiateWithoutColor` `2pt` selection borders, enforced `>= 44×44pt` iOS and `>= 24×24pt` macOS hit targets with explicit VoiceOver labels and `NSAccessibility` / `UIAccessibility` toast announcements (`6.0s` standard / `8.5s` Undo), added `AX1–AX5` vertical form-row stacking and `72pt` iPhone toast clearance (guarding `.tabBarMinimizeBehavior(.onScrollDown)` at accessibility sizes), and gated hover/toast transitions on `accessibilityReduceMotion`.

### Security, Vault, Extensions & Sync Hardening (`SEC-01` – `SEC-25` & `CURIO-001` – `CURIO-081`)
- **Full-App Lock Across Shortcuts, Widgets, Share Sheet, Deep Links & Active Sheets (`SEC-01`, `SEC-03`, `SEC-07`, `SEC-13`):**
  - Enforced Full-App Lock (`isAppLockEnabled`) across all **53 Apple Shortcuts / App Intents** (`authorizeShortcutsAccess`), redacted Home Screen & Desktop Widget snapshots (`isWorkspaceLocked`), masked Share Extension target catalogs while locked, and queued incoming `curio://` deep links and file opens until biometric unlock.
  - Dismiss open modal sheets and scrub `@State` revealed secret fields immediately on lock/background, expanded macOS `blurWhenInactive` privacy blur across active sheets, propagated `NSWindow.sharingType = .none` to attached macOS sheet windows, and added an instant `0`-second auto-lock option on `didResignActiveNotification`.
- **App Group Share Extension Keychain Unification & Spool Resilience (`SEC-21` – `SEC-24`):**
  - Unified main-app and Share Extension (`CurioShareExtension` / `CurioiOSShareExtension`) spool encryption via `kSecUseDataProtectionKeychain` with non-destructive `.quarantine/` fallback, per-entry `402` quota isolation so oversized items never wedge valid queued shares, `NSImageRep` / `UIImage` pixel-dimension bomb guards (`<= 12,000 px`, `<= 80 MP`), and `defer`-flushed timestamp-preserving outbound network audit entries.
- **Authenticated LAN Peer Sync, Out-of-Order Ratchet Window & Atomic Inbound Commits (`SEC-14` – `SEC-20`):**
  - Added Ed25519 challenge-response authentication on Bonjour LAN `.syncPull` / `.syncAck` frames, required an unlocked vault before `approveJoinRequest` exports `vaultRecoveryKey`, unified a `256`-step FIFO `skippedMessageKeys` out-of-order ratchet window across `SignalSyncEngine` and `CurioSyncKeyring`, upgraded TCP wire framing to byte-safe big-endian `UInt32` with `<= 4 MB` paginated sync envelopes, wrapped `applyInboundEnvelope` in a single atomic SQLite transaction with collection/field/list tombstones, fixed `SQLBind.blob(Data())` non-null empty-blob binding, and added v2 peer safety-number fingerprints binding `kemAlgorithm` + `fallbackX25519PublicKey`.
- **Vault Integrity, Concealed Barcode Clipboard & Network Boundary Guards (`SEC-02`, `SEC-04`–`06`, `SEC-08`–`12`, `SEC-25`):**
  - Isolated synced `SavedBarcode` items belonging to locked collections (`SEC-02`), gated `importRecoveryKey` on biometric authentication and existing vault verifier checks (`SEC-04`), blocked locked `upsertDocumentLocked` writes before `DELETE` (`SEC-05`), redacted locked-collection titles in Note backlinks (`SEC-06`), routed sensitive Wi-Fi / `otpauth://` / credential barcode copies in Barcode Studio and `.barcode` item context menus through 45-second expiring `localOnly` `ConcealedClipboard` (`SEC-08`), cleaned up Keychain presence flags on `deleteData` (`SEC-09`), re-verified DNS asynchronously on every HTTP redirect including same-host `307` (`SEC-10`), upgraded showcase `.secret` fields onto the user vault key on edit (`SEC-11`), enforced CSPRNG/Keychain status checks (`SEC-12`), and cancelled active `MKLocalSearch` geocoding immediately when Offline Mode toggles ON (`SEC-25`).

---

## [2.9.1] — 2026-12-22 (Build 38 · Mac, iPhone & iPad)

Curio 2.9.1 expands the workspace with **Notes & Notebooks** (including two-way `[[Document]]` links, **Share to Note**, and cross-notebook moving), introduces **Full-Screen Barcode Studio** with **14 precision ISO 1D/2D encoders**, a **2-stage Apple Vision Revision 4 + on-device CoreML detection pipeline**, and a **20-standard offline structured barcode parser** (including **AAMVA Driver's Licenses & IDs**), adds the **26th structured field type (`Barcode / QR Code`)** alongside **Address / Map** and **Code Block**, adds **Full-App Touch ID & Face ID Lock** and a **hands-on real-UI Sneaker Collection interactive walkthrough**, and ships **Save to Curio Web Clips**, **Interactive Widgets**, **53 Apple Shortcuts actions**, **62 built-in formula functions**, and **Sub-2 ms Offline Catalog Packs** across Mac, iPhone, and iPad.

### Added & Refined (Builds 27–38 · 2026-12-18 – 2026-12-22)
- **Liquid Glass Tutorial Cards, Unified Pulsing Glow & Document → Barcode Studio Library Sync (Build 38):**
  - Upgraded tutorial target highlights to a unified, size-preserving rotating/pulsing soft gradient light and contour outline across all buttons, cards, and input boxes, paired with compact, larger-text translucent Liquid Glass tutorial cards, localized feathered dark/blurry perimeter halos, direct checkmark prompts, and bottom-docked placement so collection items and live Summary totals (`$630 → $930`) stay completely unobstructed.
  - Automatically save and keep document barcodes synced in Barcode Studio's `Saved` library titled by each document's primary title, enlarged the document barcode `i` button and redesigned its encoded-data popup (larger icon-only Copy button + pronounced blue text-only `Open in Barcode Studio` button), and streamlined Barcode Studio previews so only the barcode type appears beneath the image, encoded data lives solely in `Content`, and all `"·"` dot separators are removed.
- **Hands-On Real-UI Sneaker Collection Interactive Tutorial, Grouped Tables & Release Automation (Build 37):**
  - Replaced static/inline mock preview cards with a 100% real-app interactive tutorial featuring pulsing glowing target outlines and modal-sheet guide banners — guiding users through creating a pre-filled **Sneaker Collection** (`Model Name`, `Designer`, `Cost`), adding a **`Condition`** dropdown, **`Photo`** image field, and **`Total Value`** summary, entering `$300` on a 3rd pair to watch live summary math update (`$630 → $930`), cycling views including **`Condition`-grouped Table** sections and live **Charts**, attaching a two-way **`[[Document]]` Linked Note**, adding a **`Barcode`** field, and generating printable `Code 128` shoebox inventory barcodes rendered in both item details and Table rows.
  - Added Single-Select (`Condition`) section grouping and scannable mini barcode previews in Table view across macOS and iOS/iPadOS, one-click **`Generate Barcode…`** buttons on empty barcode fields, **`Collection Summary Totals…`** shortcuts inside Fields, and Xcode Organizer archive auto-registration (`scripts/build_appstore.sh --open-xcode`).
- **First-Open Welcome Card, `OnboardingTourCoordinator` & Non-Blocking Spotlight Walkthrough (Builds 35–36):**
  - Added a bullet-only **First-Open Welcome Card** (`Offline Mode ON · Zero accounts required`) and `@MainActor @Observable` **`OnboardingTourCoordinator`** in `CurioCore`, driving a connected **`Make a Collection → Modify Fields & Lists`** creation flow, selective hands-on triggers on non-obvious relational/view mechanics (`Add & Link Items`, `Views & Charts`, `Notes & Notebooks`) paired with zero-friction guided overviews (`Barcode Studio`, `Web Clips`, `How It All Connects`), and dynamic `Anchor<CGRect>` Liquid Glass spotlight anchoring across Mac, iPhone, and iPad.
- **Full-Screen Barcode Studio (`⌥⌘B`), 14 Precision ISO Encoders & Vision/CoreML Pipeline (Builds 29–34):**
  - **26th Field Type (`Barcode / QR Code`, `FieldKind.barcode`):** Render scannable 1D and 2D codes directly on any document with configurable symbology, card display size (`Compact`, `Standard`, `Large`), camera/image scanning, and 1-click PNG export. ([Mac →](marketing/changelog-macos.md#291--2026-12-22-build-38) · [iOS →](marketing/changelog-ios.md#291--2026-12-22-build-38))
  - **14 Concrete 1D & 2D Encoders + Batch Generation:** Pure-Swift ISO/IEC 16022 `DataMatrix (ECC 200)` (all 30 square & rectangular symbol sizes), pure-Swift ISO/IEC 15438 `PDF417` & Compact PDF417 (configurable columns `1–30`, rows `3–90`, error correction `0–8`, Text/Byte/Numeric compaction, and AAMVA preset), `QR Code` (L/M/Q/H), `Aztec`, `Code 128` (Auto A/B/C), `GS1-128` (FNC1), `EAN-13 / ISBN` (with optional 2/5-digit book & magazine add-ons), `EAN-8`, `UPC-A`, `UPC-E`, `ITF-14` (bearer frame bars), `Code 39` (optional Mod-43), `Code 93` (dual Mod-47), and `Codabar` (`A–D` guards)—plus multi-line batch code generation and byte-exact **AAMVA Driver's License / ID** credential building across US & Canadian IIN jurisdictions.
  - **2-Stage Apple Vision Revision 4 + CoreML Detection (`BarcodeVisionPipeline`):** Scans 24 `VNDetectBarcodesRequestRevision4` symbologies with multi-frame consensus (`BarcodeMultiFrameConsensusTracker`) to eliminate motion-blur misreads while preserving true detected symbologies, backed by an on-device Stage-2 `CurioBarcodeRegionDetector` CoreML pre-detector with rectangle localization and perspective/contrast crop enhancement.
  - **20-Standard Offline Structured Parser & Deep-Link Workspace Matching:** Decodes **AAMVA Driver's Licenses / IDs** (CDS v01–v10+), **ISBN** & **ISSN**, **GS1 Digital Link** URIs, **GS1-128** Application Identifiers, **Retail UPC/EAN**, **FDA UDI / HIBC (Mod-43) / ISBT 128** medical labels, **EMVCo & SEPA EPC** payment QRs, **Matter & HomeKit** setup QRs, **IATA** boarding passes, **vCard/MeCard**, **iCalendar**, **Wi-Fi**, **`otpauth://` 2FA**, **Geo**, and **`curio://` workspace links** 100% offline—matching existing workspace documents in one tap or saving straight to a new/existing Document or Note, plus the new **`Open Barcode Studio`** Apple Shortcut (**53 Apple Shortcuts actions** total).
- **Notes & Notebooks, Two-Way `[[Document]]` Mentions, Share-to-Note & Note Moving (`CurioNotesService`, Builds 29–34):**
  - Built-in **Quick Notes** (`⌥⌘N` on Mac) and custom **Notebooks** alongside Collections, featuring Apple Notes–style automatic first-line titles, automatic empty-note discard on exit, Markdown & interactive checklists, tags, EXIF-stripped `MediaVault` cover banners and photo attachments, inline embedded barcodes (`Image Only`, `Data Only`, `Image & Data`), **Move Note** across Quick Notes and Notebooks, and live two-way `@` / `[[Document]]` mentions with reciprocal backlinks on referenced items.
  - **Share to Note (`ShareSheetNoteBridge`):** Save web links, highlighted quotes, text, and images from the **Save to Curio** Share Sheet directly into a **New Note** or **append to an Existing Note** via compact binary v2 `AES-256-GCM` App Group spooling (`CNOT2`).
- **Full-App Biometric Lock (`⌃⇧⌘L`) & First-Time Decryption Key Backup Prompt (Builds 29–33):**
  - Optional workspace-wide **Touch ID / Face ID App Lock** in `Settings → Privacy & Security` shielding the entire app on launch, background auto-lock timeout, and manual lock (`⌃⇧⌘L`), paired with a guided **first-time 28-character Decryption Key backup prompt** when locking sensitive content for the first time.
- **Live 8-Step Interactive Walkthrough, Minimalist Help, Sectioned Search & Showcase Polish (Builds 30–36):**
  - Replaced static onboarding modal with a non-blocking, directional **8-step in-app guided walkthrough** (`Make a Collection`, `Modify Fields & Lists`, `Add & Link Items`, `Views & Charts`, `Barcode Studio`, `Notes & Notebooks`, `Web Clips`, `How It All Connects`) replayable anytime in `Settings → Help` (`⌘?`), added sectioned global search across Collections, Notes, and Web Clips, bundled real showcase photography, and refined Apple HIG toolbar and spacing polish across Mac, iPhone, and iPad.

### Earlier in 2.9.1 (Build 26 · 2026-12-17)
- **Address / Map, Code Block & Six Inline Views:** Geocoded `.address` fields with interactive Apple Maps views, line-numbered `.codeBlock` fields, in-place item editing (`⌘E`), and six inline workspace views (`List`, `Gallery`, `Map`, `Table`, `Board`, and `Charts`).
- **Save to Curio Share Sheet (`Web Clips`), Interactive Widgets & Apple Shortcuts Suite:** Native `CurioShareExtension` (macOS) and `CurioiOSShareExtension` (iOS/iPadOS) with AES-256-GCM App Group spooling and post-commit acknowledgement, `CurioMacWidgets` and `CurioiOSWidgets` (`Collection Summary`, `Chart Pulse`, `Gallery Slideshow`, `Pinned Items`) plus Control Center controls with `.privacySensitive()` lock redaction, and privacy-gated Apple Shortcuts actions (`35` starter shortcuts) alongside **62 built-in formula functions**.
- **Offline Catalog Packs (`LocalCatalogIndex`):** Sub-2 ms air-gapped SQLite FTS5 catalog auto-fill with SHA-256-verified `.curiocatalog.json.gz` reference packs and bounded gzip decompression.
- **Security, Backup, Sync & Codec Remediation (`CURIO-001` – `CURIO-081`):**
  - Cross-device `.curioarchive` DEK rebinding, bounded LZFSE restore (>25 MB archives supported), locked-vault fail-closed backup guards, and `MediaVault` pixel-bomb / fail-closed EXIF stripping.
  - Streaming `NetworkBoundaryGuard.secureFetch` 15 MB enforcement, post-connect SSRF IP verification, and tiered rate limiting on the stateless Web Image Worker.
  - Ephemeral headless Shortcuts biometric auto-relock, production blind aliases (`CUR-XXXX`), post-delivery CloudKit/per-peer LAN cursor commits, and lossless RFC-4180 CSV/TSV/Markdown/Unicode round-trips.
  - **Xcode Enhanced Security v2:** `ENABLE_ENHANCED_SECURITY = YES`, `com.apple.security.hardened-process`, `arm64e` + `arm64e.x1` checked pointer arithmetic on iOS, ARM MTE checked allocations, and Swift 6 `SWIFT_STRICT_CONCURRENCY = complete` across all targets.

---

## [2.9.0] — 2026-11-23 (Build 19 · macOS, iOS & iPadOS)

Curio 2.9 expands Curio's schema engine to **23 structured field types** with **Repeating `Group` Fields** (in both Fixed Count and Dynamic `+ Add` modes) and introduces **Live Conditional Field Visibility** (`"Show Only When Conditions Match"`) with an intuitive Visual Rule Builder and Formula Condition mode across Mac, iPhone, and iPad.

### Added
- **Repeating `Group` Field Type — 23 Field Types (`FieldKind.group`):**
  - Store fixed-size (`1–50` numbered slots) or dynamic (`+ Add <Item Label>`) repeating lists of values inside a single field across **18 supported item types** (`Text`, `Rich Text`, `Integer`, `Decimal`, `Currency`, `Checkbox`, `Picture` with Web Image Search, `List Item`, `Set`, `Date`, `Duration`, `Rating`, `Email`, `URL`, `Phone`, `Color`, `Document` reference, and `AES-256-GCM` `Secret`). ([Mac →](marketing/changelog-macos.md#290--2026-11-23-build-19) · [iOS →](marketing/changelog-ios.md#290--2026-11-23-build-19))
  - Full `documents_fts` full-text indexing, `document_links` graph indexing, at-rest `AES-256-GCM` (`vault_enc`) locked-collection encryption, `.secret` export scrubbing, end-to-end encrypted `MediaVault` image sync, and **61 built-in AST Formula functions** (adding `ITEM_AT({Group}, index)` and `JOIN_ITEMS({Group}, separator)` alongside `COUNT_ITEMS`, `SUM`, `AVG`, `MIN`, `MAX`, and `INCLUDES`).
- **Live Conditional Field Visibility (`ConditionalVisibilityRule`):**
  - Configure any non-primary-title field with **`"Show Only When Conditions Match"`** using either **Visual Rules** (`All conditions match (AND)` / `Any condition matches (OR)` across 15 field-aware operators with native option dropdowns for `List Item` and `Set` fields) or **Formula** mode (`{Price} > 100 AND INCLUDES({Tags}, "VIP")`) with cycle/depth protection.
  - Dependent fields animate smoothly into and out of view in real time while editing a document and stay cleanly hidden when non-matching across Document Detail, Document List, and Explorer cards on Mac, iPhone, and iPad.

---

## [2.8.0] — 2026-11-22 (Build 18 · macOS, iOS & iPadOS)

Curio 2.8 introduced **1-Click Zero-Knowledge Encrypted iCloud Relay** — adding a seamless third sync transport alongside **Local Wi-Fi & Hotspot Peer Sync** and **Custom Blind Mailbox Folder** so your Mac, iPhone, iPad, and Siri Shortcuts stay synced across networks without ever exposing keys, collection names, or plaintext data to iCloud.

### Added & Security
- **1-Click Zero-Knowledge Encrypted iCloud Relay (`ZeroKnowledgeiCloudRelay`):**
  - Opt-in third encrypted sync transport (`Encrypted iCloud Relay`, disabled by default) available in `Linked Devices & QR Sync` on Mac and `Sync → Sync Transport & Options` on iPhone & iPad. ([Mac →](marketing/changelog-macos.md#280--2026-11-22-build-18) · [iOS →](marketing/changelog-ios.md#280--2026-11-22-build-18))
  - **Zero-Knowledge Padded Ciphertext Only:** Stores strictly QR-keyed `XWingMLKEM768X25519` + `HKDF-SHA256` forward-secret ratcheted `PaddedSealedEnvelope` (`4 KB` / `64 KB` / `1 MB` `AES-256-GCM` buckets with blinded `HMAC` IDs) and `EpochRotationEnvelope` payloads — zero collection names, zero document titles, zero field schemas, and zero decryption keys ever enter iCloud.
  - **App Store CloudKit + Direct `.dmg` iCloud Drive Continuity:** Uses private `CloudKit` (`iCloud.com.curiodb.app`) with silent push wakeups (`CKDatabaseSubscription`) and cross-network QR pairing relay on App Store builds, while automatically adapting on Direct `.dmg` builds via `iCloud Drive` (`CurioEncryptedRelay`) with on-demand `.icloud` stub hydration (`startDownloadingUbiquitousItem`) and safe runtime entitlement detection.
- **Automatic Debounced Sync Across Edits, Shortcuts & Foregrounding:** Document/collection saves, Siri & Apple Shortcuts mutations (including cellular Shortcut runs on iPhone), and app foregrounding automatically coalesce (~`1.2s` debounce) and sync encrypted deltas across linked peers.
- **Strict Air-Gap Enforcement & Outbound Transparency:** Blocked automatically before any network call while **Offline Mode** is `ON` (prompting explicit consent if toggled on while air-gapped), with every `icloud.apple.com` relay exchange logged in the inspectable RAM-only **Outbound Network Activity** view and **Local Diagnostics** report.

---

## [2.7.0] — 2026-11-19 (Build 17 · macOS, iOS & iPadOS)

### Added & Changed
- **Formulas 2.0 & 59-Function Catalog (`FormulaAndSummaryEngine`):** Expanded AST engine to 59 functions across 5 categories (`MONTHLY_COST`, `ANNUAL_COST`, `NEXT_RENEWAL`, `PMT`, `COMPOUND`, `MEDIAN`, `CLAMP`, `CURRENCY`, `PERCENT`, `TODAY`, `DAYS_SINCE`, `MONTHS_BETWEEN`, `ADD_DAYS`, `ADD_MONTHS`, `FORMAT_DATE`, `PROPER`, `SLICE`, `REGEX_EXTRACT`, `REGEX_MATCH`, `COALESCE`, `SWITCH`, `LINK_AVG`, `LINK_JOIN`), paired with cursor-aware `{Field}` / snippet insertion and a searchable **Formula Reference Guide**. ([Mac →](marketing/changelog-macos.md#270--2026-11-19-build-17) · [iOS →](marketing/changelog-ios.md#270--2026-11-19-build-17))
- **Cross-Platform Siri & Apple Shortcuts + 4 iCloud Privacy Guards (`CurioAppIntents`, Migration V5):** Brought all 12 Shortcuts actions and bundled `.shortcut` starters natively to iPhone & iPad alongside Mac, protected by **Zero-Knowledge Blind Aliases** (`CUR-XXXX` / `DOC-XXXXXX` via `"Hide Names in iCloud Shortcuts"`, ON by default), per-collection `Shortcuts Access` gates (`Allowed`, `Require Touch ID / Face ID`, `Hidden`), zero Spotlight/Biome indexing (`isEligibleForSearch = false`) + `.secret` stripping, and a RAM-only `Shortcuts Activity` log.
- **Quick Recipes, Move/Duplicate & Per-Field Web Image Search:** Added 4 `QuickRecipeEngine` workflows (`⌥⌘R` on Mac: Subscription Quick-Add, URL Bookmark, Key-Value Clipboard, Clean Template Clone), cross-collection `Move to` & `Duplicate Document`, and opt-in per-field **Web Image & Brand Logo Search** (`WebImageDiscoveryService`, gated by `NetworkBoundaryGuard`).
- **Fluid Trackpad & Touch Swipes, Preview Context Menus & Scoped Search:** Added 1:1 spring-physics swipe actions on Mac trackpads and iOS touch (`Pin/Unpin`, `Share`, `Delete`), rich context menus, and a unified Mac top-right scoped `🔍▾ Search` bar (`Current Collection` vs `All Collections`) + Inline Gallery (`⇧⌘G`).

---

## [2.6.0] — 2026-11-14 (Build 16 · macOS, iOS & iPadOS)

Curio 2.6 brought Curio to **iPhone and iPad** as a Universal Purchase alongside **Curio 2.6 for Mac**, introducing a **Signal-inspired post-quantum sync engine** (`XWingMLKEM768X25519`) and **zero-telemetry human-inspectable diagnostics** — keeping every collection local-first and end-to-end encrypted without accounts or cloud servers.

### Added
- **Curio for iPhone & iPad (`CurioiOS` Initial Universal Launch):** Native iOS 27 Liquid Glass 4-tab iPhone workspace (`Collections`, `Pinned`, `Sync`, `Settings`) and 3-column iPad `NavigationSplitView` powered by the shared `CurioCore` SQLite3 + FTS5 engine, sharing 1:1 terminology (`Document` / `Documents`, `Pinned`, `Fields`, `Lists`, `Summary`, `Explorer`), Settings subpages, and calm progressive-disclosure navigation with Curio for Mac. ([Details →](marketing/changelog-ios.md#260--2026-11-14-build-16--initial-universal-release))
- **Live Camera Barcode & QR Scanner (iOS/iPadOS):** Minimalistic `VisionKit` (`DataScannerViewController`) camera scanner for 1-tap ISBN/EAN/UPC catalog auto-fill and optical Mac QR device pairing, plus `PhotosPicker` cover import with automatic GPS/EXIF stripping, Face ID collection & secret locks, 30-second expiring `localOnly` clipboard, App Switcher privacy blur shield, and Swift Charts Explorer.
- **Signal-Inspired Post-Quantum Sync (`SignalSyncEngine`):**
  - Per-device `Curve25519` (`Ed25519`) signing + `XWingMLKEM768X25519` hybrid post-quantum KEM (`ML-KEM-768` + `X25519`) keys stored in `ThisDeviceOnly` Keychain.
  - Optical QR pairing (`curio-pair://v1`), dedicated Linked Device Details subpage for 60-digit Safety Numbers (`5,200` iterated `SHA-512` rounds), and instant `Unlink Device` revocation with post-quantum epoch key rotation.
  - Forward-secret `HKDF-SHA256` symmetric chain ratchets and fixed-bucket (`4 KB` / `64 KB` / `1 MB`) `LZFSE` + `AES-256-GCM` padded sealed envelopes with blinded `HMAC` filenames.
  - Per-field Hybrid Logical Clock (`HLC`) Smart Merge (preserving concurrent Rich Text edits) and per-collection `"Keep on this device only"` (`localOnly`) isolation (SQLite Migration V4).
  - Zero-cloud transport over **Local Wi-Fi / Personal Hotspot P2P** (`_curiosync._tcp`, works while Internet Offline Mode is ON) or an optional **Blind Mailbox folder** (Proton Drive, Syncthing, Dropbox, iCloud Drive ADP, or NAS).
- **Zero-Telemetry Human-Inspectable Diagnostics (`ZeroTelemetryDiagnostics`):** Local-only Apple `MetricKit` crash/hang recorder paired with a deterministic PII scrubber (`DiagnosticSanitizer`) rendered line-by-line in plain text on screen before manual copying or export.
- **Universal Lifetime Pro (`$12.99` Once):** Upgraded `com.curiodb.app.pro.lifetime` to unlock unlimited documents across Mac, iPhone, and iPad with a single one-time purchase and Apple Family Sharing. ([Mac →](marketing/changelog-macos.md#260--2026-11-14-build-16))

---

## [2.4.0] — 2026-11-12 (Build 14 · macOS)

### Added & Security
- **Offline Mode ON by Default:** Enforced in `NetworkBoundaryGuard.secureFetch` before DNS resolution (`0` outbound packets on launch), with explicit first-use consent for Online Catalog Auto-Fill, per-provider toggles, and a session-ephemeral Outbound Network Activity Log.
- **At-Rest Cryptographic Vaults:** Encrypted locked-collection `document_values` and `MediaVault` cover art/thumbnails with `AES-256-GCM` + AAD while purging plaintext tokens from `documents_fts` on lock.
- **28-Character Crockford Decryption Key & RAM-Only Passphrase:** Added 256-bit Zero-Knowledge Vault Keys (`XXXX-XXXX-…`), Touch ID `ThisDeviceOnly` Keychain unwrap, and strict **600,000-round `PBKDF2-HMAC-SHA256` RAM-Only Passphrase** mode, plus Auto-Lock timers, `⌃⌘L` instant Lock Vault Now, and `.curioarchive` encrypted backups.
- **Forensic & Screen Protections:** Enabled SQLite `PRAGMA secure_delete = ON` by default, `Compact` (`VACUUM`), automatic photo GPS/EXIF metadata stripping, 30-second auto-expiring concealed clipboard, screen-recording block, external IPC kill-switches, and a `Verify…` binary audit sheet. ([Details →](marketing/changelog-macos.md#240--2026-11-12-build-14))

---

## [2.3.0 – 2.3.7] — 2026-11-12 (Builds 6–13 · macOS)

### Added & Changed
- **Fields Manager & System Settings Polish (`v2.3.4`–`v2.3.7`):** Slide-in `+`/`−` Fields Manager edit mode with `≡` drag-and-drop reordering, unified System Settings pill buttons, consolidated `Spreadsheets, Import & Export` with single `Export…` format prompt, Apple HIG `ShortcutsLink` with 12 bundled 1-click `+ Add` signed `.shortcut` starters, and interactive Quick Guide subpages.
- **Signing, Restraint & Form Geometry (`v2.3.1`–`v2.3.3`):** Hardened Runtime + Developer ID signing for reliable `linkd` Apple Shortcuts XPC registration, optional collapsible right Detail column, calm neutral active card highlight, and standardized right-aligned `.switch` form cards.
- **Zero-Lag Resizing & Advanced Fields (`v2.3.0`):** Memoized workspace queries and `NSCache` thumbnails for instant split-column resizing, inline sidebar `Pinned` items, and upgraded `Formula` (`{Link.Field}` dot-notation + 18+ functions + live validator), `Document`/`Documents`, `Inverse Relationship`, `Summary`, and `List Item`/`Set` fields with `?` syntax popovers. ([Details →](marketing/changelog-macos.md#237--2026-11-12-build-13))

---

## [2.2.0] — 2026-11-12 (Build 5 · macOS)

### Added
- **Unified Top Toolbar:** Apple Notes–inspired `46pt` top bar, edge-to-edge full-height sidebar, top-right `⌘K` Global Search, system blue accent, passive click-to-focus search, and reliable `⌘[` Back navigation.
- **12 Siri & Apple Shortcuts + Automation APIs:** Native `AppIntents` actions, `curio://` deep links, two-way Spreadsheet Sync (`⇧⌘C` Copy TSV, `⌥⌘V` Paste & Upsert), and opt-in `127.0.0.1` Local Data Bridge REST server with Keychain `HMAC-SHA256` token verification. ([Details →](marketing/changelog-macos.md#220--2026-11-12-build-5))

---

## [2.1.0] — 2026-11-12 (Build 4 · macOS)

### Added & Changed
- **Apple Liquid Glass & Swift Charts:** Strict separation between floating Liquid Glass controls (`GlassEffectContainer`) and elevated semantic content cards (`CurioGroupedCardModifier`), soft scroll-edge transitions, sortable/resizable Explorer Table columns, Title-Style headers, VoiceOver labels, and native `Swift Charts` (`Explore Charts`). ([Details →](marketing/changelog-macos.md#210--2026-11-12-build-4))

---

## [2.0.0] — 2026-11-12 (Build 3 · macOS)

### Changed
- **3-Column Master–List–Detail Architecture:** Restructured workspace (`Sidebar` → `Document List` with collapsible/pinnable `Summary` → `Document Detail` with grouped Liquid Glass read-mode cards and `Short ID`), SQLite Migration V3, rich field presentation attributes, and redesigned modal sheets (`Explorer`, `Fields`, `Summary`, `Lists`, `Settings`). ([Details →](marketing/changelog-macos.md#200--2026-11-12-build-3))

---

## [1.1.0] — 2026-11-12 (Build 2 · macOS)

### Changed & Fixed
- **16-Point UI/UX Refinement:** Introduced collapsible `Pinned` views (masonry cards + line list), strict icon restraint on fields, customizable per-collection Summary ribbon (off by default, SQLite Migration V2), custom dropdown option colors, clean cover art handling, and full-page `⌘[` Back history. ([Details →](marketing/changelog-macos.md#110--2026-11-12-build-2))

---

## [1.0.0] — 2026-11-11 (Build 1 · macOS)

### Added
- **Initial Release of Curio for Mac:** Clean-room Swift 6 + SQLite3/FTS5 personal database (`CurioCore`), 22 field types, relational links & inverse backlinks, AST Formula & Summary engine, SHA-256 `MediaVault`, Online Catalog Auto-Fill connectors, Touch ID locks, `AES-256-GCM` secret fields, hardened CSV/JSON codecs, Table/Gallery/Kanban views, and StoreKit 2 Free Tier + Lifetime Pro. ([Details →](marketing/changelog-macos.md#100--2026-11-11-build-1))
