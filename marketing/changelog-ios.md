# Curio for iPhone & iPad — Official Changelog & Release Notes (`v2.9.0`)

> **Product:** Curio for iPhone & iPad (`com.curiodb.app`, Universal `TARGETED_DEVICE_FAMILY: "1,2"`)  
> **Latest Version:** `v2.9.0` (Build `19` — synced with Curio 2.9 for Mac)  
> **Release Date:** `2026-11-23`  
> **Compatibility:** `iOS 18.0+` & `iPadOS 18.0+` (styled natively in iOS & iPadOS 27 Liquid Glass)  
> **Pricing:** Free download (unlimited collections, up to 100 documents per collection, all **23 field types** included) + **$12.99 USD one-time Universal Lifetime Pro** (`com.curiodb.app.pro.lifetime` — unlocks iPhone, iPad, and Mac with Apple Family Sharing; zero subscriptions)  
> **Companion Changelog:** [Curio for Mac (`marketing/changelog-macos.md`)](changelog-macos.md) · [Unified Index (`../CHANGELOG.md`)](../CHANGELOG.md)

---

## 1. iOS App Store Connect — "What's New in This Version" (`v2.9.0`)

> **Validation:** Plain-text copy-paste block strictly under Apple App Store Connect's `4,000`-character limit (**`1,897 / 4,000` characters** · `1,923` UTF-8 bytes).

```text
Curio 2.9 expands Curio on iPhone and iPad to 23 structured field types with Repeating Group Fields and Live Conditional Field Visibility—sharing 1-to-1 tools and zero-knowledge sync with Curio 2.9 for Mac.

New in 2.9: Repeating Group Fields (23 Field Types)
• Fixed or Dynamic Repeating Lists: Add the new Group field type to store repeating Phone Numbers, Serial Numbers, Vinyl Tracks, Milestones, Photos, Linked Documents, or Face ID Secrets inside one document—either as a Fixed Number of Fields (1–50 slots) or Dynamic mode with a smart "+ Add" button.
• Full Vault, Search & Formula Support: Group items are indexed in local FTS5 search, sealed in AES-256-GCM locked collections, synced end-to-end across linked devices (including repeating Pictures), and supported by ITEM_AT, JOIN_ITEMS, COUNT_ITEMS, and SUM across 61 built-in formula functions.

New in 2.9: Live Conditional Field Visibility
• Visual Rules & Formula Mode: Turn on "Show Only When Conditions Match" in Edit Field to combine multi-clause AND/OR rules—with native option pickers for List Item and Set fields—or write custom boolean formulas such as {Price} > 100 AND INCLUDES({Tags}, "VIP").
• Snappy Real-Time Forms: Dependent fields animate smoothly into and out of view as you fill out a document, and non-matching fields stay cleanly hidden in Document Detail and collection lists.

Recent Highlights (2.7–2.8): Encrypted iCloud Relay, Shortcuts & Swipes
• 1-Click Zero-Knowledge Encrypted iCloud Relay: Sync QR-keyed post-quantum (XWingMLKEM768X25519) padded AES-256-GCM envelopes over cellular or Wi-Fi alongside Local Wi-Fi P2P and Blind Mailbox Folder—completely blocked while Offline Mode is ON.
• 12 Siri Shortcuts, Formulas 2.0 & Touch Swipes: Automate Curio with CUR-XXXX Blind Aliases, Face ID per-collection gates, 4 Quick Recipes, full-swipe Pin/Share/Delete gestures, and per-field Web Image & Logo Search.
```

---

## 2. Complete iOS & iPadOS Version History

### [2.9.0] — 2026-11-23 (Build 19)

#### Added
- **Repeating `Group` Field Type — 23 Structured Field Types (`FieldKind.group` / `FieldValue.group`):**
  - Added `Group` (`square.3.layers.3d`) to `Fields` on iPhone and iPad with 1:1 Mac configuration (`Item Type` across 18 supported field kinds, custom singular `Item Label`, and `Repeat Mode`: `User Can Add Any Number` with swipe/tap delete + `+ Add <Item Label>` or `Fixed Number of Fields` `1–50` stepper).
  - Full support for thumbnails, clickable links, ratings, and Face ID secret reveal inside `Group` cards, backed by FTS5 search indexing, locked-collection `AES-256-GCM` (`vault_enc`) at-rest encryption, end-to-end `MediaVault` sync for repeating `Picture` items, and **61 built-in AST Formula functions** (`ITEM_AT`, `JOIN_ITEMS`, `COUNT_ITEMS`, `SUM`, `AVG`, `MIN`, `MAX`, `INCLUDES`).
- **Live Conditional Field Visibility (`ConditionalVisibilityRule`):**
  - Added `"Show Only When Conditions Match"` in `Edit field` (for non-primary-title fields) with **Visual Rules** (`All` / `Any` match logic, 15 field-aware operators, and native option dropdowns for `List Item` and `Set` fields) and **Formula** mode (`MobileCursorFormulaTextView`).
  - Evaluates live against the active draft in `Edit document` so dependent fields appear and disappear smoothly with `.snappy` spring motion, while filtering non-matching conditional fields in `Document Detail` and collection list rows.

---

### [2.8.0] — 2026-11-22 (Build 18)

#### Added & Security
- **1-Click Zero-Knowledge Encrypted iCloud Relay (`ZeroKnowledgeiCloudRelay`):**
  - Added **Encrypted iCloud Relay** (`isEncryptediCloudRelayEnabled`, default `false`) inside `Sync → Sync Transport & Options` (1:1 verbiage and calm subpage hierarchy with Curio for Mac, with cryptographic details tucked behind the top-right `"i"` guide).
  - Exchanges strictly QR-keyed `XWingMLKEM768X25519` + `HKDF-SHA256` forward-secret ratcheted `PaddedSealedEnvelope` (`4 KB` / `64 KB` / `1 MB` `AES-256-GCM` buckets with blinded `HMAC` IDs, `CurioSealedEnvelope`) and `EpochRotationEnvelope` (`CurioEpochRotation`) payloads inside the user's private `CloudKit` database (`iCloud.com.curiodb.app`, `CurioiOSAppStore.entitlements`) with silent `CKDatabaseSubscription` push wakeups and cross-network QR pairing relay — or via an iCloud Drive relay folder when running unprovisioned in Simulator.
- **Automatic Cellular, Shortcut & Foreground Sync (`MobileWorkspaceStore`):**
  - Added debounced (~`1.2s`) automatic sync triggered after local document/collection saves, `CurioShortcutsHostStore` Siri Shortcut mutations (so running a Shortcut on iPhone over cellular immediately pushes a sealed envelope to Mac), and `scenePhase == .active` foreground transitions.
- **Strict Air-Gap Enforcement & Outbound Transparency:**
  - Completely blocked before any network or CloudKit call while **Offline Mode** is `ON` (`CurioSecurityError.offlineModeActive`), presenting an explicit `Keep Offline` vs `Turn Off Offline Mode & Enable` prompt when toggled on while air-gapped, and logging relay exchanges (`icloud.apple.com`) in **Outbound Network Activity** and **Local Diagnostics**.

---

### [2.7.0] — 2026-11-19 (Build 17)

#### Added & Changed
- **12 Native Siri & Apple Shortcuts + 4 iCloud Privacy Protections (`CurioAppIntents`, Migration V5):**
  - Brought all 12 `Curio*Intent` Siri & Apple Shortcuts actions, 7 `AppShortcut` tiles, and 12 bundled starter `.shortcut` files natively to iPhone & iPad (`MobileWorkspaceStore: CurioShortcutsHostStore`), including deep-link UI routing for `Open Collection` and `Open Document`.
  - **Zero-Knowledge Blind Aliases (`CUR-XXXX` / `DOC-XXXXXX`):** `"Hide Names in iCloud Shortcuts"` (ON by default) prevents collection and document titles from leaking into Apple's iCloud-synced Shortcuts workflow definitions.
  - **Per-Collection Shortcuts Access + Biometric Gate + RAM Activity Log:** Configure each collection as `Allowed`, `Require Face ID`, or `Hidden` (locked and `localOnly` collections default to `Hidden`), with `isEligibleForSearch = false` Spotlight/Biome isolation, `.secret` field stripping, and a pushed **Shortcuts Activity** subpage.
  - **Built-In Quick Recipes (`MobileQuickRecipesSheet`):** Subscription Quick-Add parser, URL Bookmark parser, Key-Value/Delimited Clipboard parser, and Clean Template Document Cloner, plus cross-collection **Move to** and **Duplicate Document**.
- **Formulas 2.0 & 59-Function Catalog (`FormulaAndSummaryEngine`):**
  - Added 59 categorized functions (`MONTHLY_COST`, `ANNUAL_COST`, `NEXT_RENEWAL`, `PMT`, `COMPOUND`, `MEDIAN`, `CLAMP`, `CURRENCY`, `PERCENT`, `TODAY`, `DAYS_SINCE`, `MONTHS_BETWEEN`, `ADD_DAYS`, `ADD_MONTHS`, `FORMAT_DATE`, `PROPER`, `SLICE`, `REGEX_EXTRACT`, `REGEX_MATCH`, `COALESCE`, `SWITCH`, `LINK_AVG`, `LINK_JOIN`) with cursor-aware `{Field}` / snippet insertion and an interactive **Formula Reference Guide**.
- **Fluid Touch Swipe Gestures, Preview Context Menus & Web Logo Search:**
  - Leading full-swipe orange `Pin / Unpin` with light haptic feedback; trailing full-swipe red `Delete` + blue `Share` (`UIActivityViewController`), plus rich preview context menus (`MobileDocumentContextPreviewCard`) across document rows, gallery cards, and image fields.
  - Opt-in per-field **Web Image & Brand Logo Search** (`WebImageDiscoveryService`) gated strictly through `NetworkBoundaryGuard.secureFetch` and encrypted inside `MediaVault` for locked collections.

---

### [2.6.0] — 2026-11-14 (Build 16 · Initial Universal Release)

Curio `v2.6.0` (Build `16`) marked the initial App Store release of **Curio for iPhone & iPad**, sharing the exact `CurioCore` SQLite3 + FTS5 database, schema (`Migration V4`), cryptographic vault format, and StoreKit 2 Universal Purchase (`com.curiodb.app.pro.lifetime`) with **Curio 2.6 for Mac**.

#### Added — Native iPhone & iPad Workspace (`CurioiOS`)
- **Adaptive iOS & iPadOS 27 Liquid Glass Design & 1:1 Mac Parity:**
  - **iPhone (`NavigationStack` + 4-Tab Bar):** Dedicated `Collections`, `Pinned`, `Sync`, and `Settings` tabs with tactile Liquid Glass controls, soft scroll-edge transitions, Dynamic Type scaling, Dark Mode, and VoiceOver labels.
  - **iPad (`NavigationSplitView`):** Full 3-column Master–List–Detail split workspace supporting portrait, upside-down, and landscape orientations with hardware keyboard navigation.
  - **1:1 Language, Title-Style Headers & Calm Subpage Hierarchy:** Enforces Standard Capitalization across every section header (`Pinned`, `Collections`, `Link a Device`, `Linked Devices`, `Summary`, `Fields` — zero `ALL CAPS` headers) and shares identical terminology and progressive-disclosure navigation with Curio for Mac (`Document` / `Documents`, `Pinned`, `Fields`, `Lists`, `Summary`, `Explorer` [`Table`, `Gallery`, `Board`, `Charts`], `"Protect with password / Face ID"`, `"Keep on this device only"`, `"Auto fill from online catalog"`, and matching clean Settings subpages: `Spreadsheets, Import & Export`, `Siri & Apple Shortcuts`, `URL & Automation`, `Catalog API Keys`, `Lists`, `Privacy & Security`, `Storage Usage`, `Curio Pro`, and `Quick Guide`—keeping screens airy with deeper details on dedicated subpages or behind a top-right `"i"` guide).
- **Full `CurioCore` Relational & Computed Engine:**
  - Normalized local SQLite3 + FTS5 full-text search across **22 structured field types** (including `Formula` with `{Link.Field}` dot-notation and live syntax validation, `Document` / `Documents` relational links, `Inverse Relationship` backlinks, `Summary` rollups, `List Item` / `Set` shared picklists, `Rich Text`, and `AES-256-GCM` `Secret` fields).
  - Slide-in `+`/`−` **Fields Manager** with drag-and-drop field ordering, built-in starter templates, custom collections, `Pinned` workspace, and interactive **Swift Charts Explorer** (`BarMark`, `LineMark`, `AreaMark`, and summary takeaways).
  - Portable **CSV / TSV / Markdown / JSON** import & export plus zero-knowledge **`.curioarchive`** (`LZFSE` + `AES-256-GCM`) encrypted workspace backup and restore.

#### Added — Mobile Camera Capture & Media Hygiene
- **`VisionKit` Minimalistic Camera ISBN / Barcode & QR Scanner (`CameraScannerSheet`):**
  - Clean, distraction-free `DataScannerViewController` viewfinder with subtle rounded corner guides and a crisp Liquid Glass green checkmark confirmation badge (`checkmark.circle.fill`) on recognizing ISBN, EAN-13, EAN-8, and UPC-E barcodes for 1-tap Online Catalog Auto-Fill (OpenLibrary, iTunes, MusicBrainz, Wikipedia, TMDB, Discogs, Google Books, and Custom HTTPS JSON mappers).
  - Optical `curio-pair://v1` QR scanner for instant zero-server pairing with Curio for Mac or iPad (plus manual pairing URI entry fallback for accessibility and headless/Simulator testing).
- **Privacy-Scrubbed Photo Import (`PhotosPicker` + `MediaVault`):**
  - Native `PhotosPicker` cover and attachment import with automatic stripping of GPS coordinates, camera serial numbers, and EXIF/TIFF timestamps before content-addressed `SHA-256` storage in `MediaVault`.

#### Added — Signal-Inspired Post-Quantum Sync (`SignalSyncEngine`)
- **Zero-Account Optical Pairing & Dedicated Device Details Subpage:**
  - Under the hood, each iPhone and iPad generates independent `Curve25519` (`Ed25519`) signing keys and **`XWingMLKEM768X25519` hybrid post-quantum KEM** (`ML-KEM-768` + `X25519`) identities stored strictly in `ThisDeviceOnly` Keychain.
  - Tapping any peer in `Linked Devices` opens its dedicated **Linked Device Details** subpage to verify its **60-digit Safety Number** (`5,200` iterated `SHA-512` rounds) or invoke **`Unlink Device`** with immediate post-quantum epoch key rotation.
- **Forward-Secret Ratchets & Padded Sealed Envelopes:**
  - `HKDF-SHA256` symmetric chain ratchets derive one-time per-batch encryption keys; sync deltas are `LZFSE`-compressed, padded to fixed **`4 KB` / `64 KB` / `1 MB` buckets**, and sealed with `AES-256-GCM` under blinded `HMAC` filenames.
  - **Per-Field Hybrid Logical Clock (`HLC`) Smart Merge** merges concurrent edits field-by-field across offline devices while preserving concurrent multiline Rich Text edits (`[Synced Conflict Copy]`).
  - Per-collection **"Keep on This Device Only"** (`localOnly`) toggle isolates device-specific vaults from sync completely.
- **Zero-Cloud Transports (`v2.6.0`):**
  - **Local Wi-Fi & Personal Hotspot P2P (`_curiosync._tcp`):** Direct peer-to-peer sync over `Network.framework`—permitted even while Internet Offline Mode remains ON.
  - **Blind Mailbox Folder Courier:** Optional asynchronous sync of padded ciphertext envelopes through any Files-accessible folder (iCloud Drive with Advanced Data Protection, Proton Drive, Syncthing, Dropbox, or SMB/NAS).

#### Security & Privacy Architecture
- **Offline Mode ON by Default:** Ships completely silent on the network (`0` outbound packets on launch); Online Catalog Auto-Fill runs only after explicit user consent.
- **Face ID Cryptographic Vaults & Secret Controls:**
  - Locking a collection encrypts all `document_values` (`AES-256-GCM` + AAD) and `MediaVault` images on disk while purging plaintext tokens from `documents_fts`.
  - Unlock via **Face ID** (`ThisDeviceOnly` Keychain) or strict **600,000-round `PBKDF2-HMAC-SHA256` RAM-Only Passphrase** mode paired with a savable **28-character Crockford Decryption Key**.
  - **30-Second Auto-Expiring `localOnly` Clipboard:** Copied secrets use `UIPasteboard` `localOnly` (blocking Universal Clipboard leak) with a 30-second expiration timestamp.
  - **App Switcher Privacy Shield & Forensic Hygiene:** Automatic blur shield when backgrounded, auto-lock on resign-active/idle, and SQLite `PRAGMA secure_delete = ON` zeroing freed B-tree pages on disk.
- **Zero-Telemetry Human-Inspectable Diagnostics (`ZeroTelemetryDiagnostics`):**
  - Local-only Apple `MetricKit` crash/hang capture passed through `DiagnosticSanitizer` (deterministically scrubbing paths, UUIDs, emails, tokens, and 28-character Decryption Keys) and displayed line-by-line in plain text before you choose to copy or share.

#### Universal Licensing (`CurioProStore`)
- **Free Tier:** Unlimited collections, up to 100 documents per collection, all **23 field types** (including `Group` and Conditional Visibility), Face ID vaults, camera scanner, and encrypted sync included.
- **Curio Pro — Lifetime (`$12.99` USD Once):** Single non-consumable Universal Purchase (`com.curiodb.app.pro.lifetime`) unlocking unlimited documents per collection across iPhone, iPad, and Mac with Apple Family Sharing and zero subscriptions.
