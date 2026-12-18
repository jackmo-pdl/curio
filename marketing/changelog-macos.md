# Curio for Mac — Official Changelog & Release Notes (`v2.9.0`)

> **Product:** Curio for Mac (`com.curiodb.app`)  
> **Latest Version:** `v2.9.0` (Build `19`) — Released `2026-11-23`  
> **Compatibility:** `macOS 15.0` Sequoia or later (Apple Silicon & Intel Universal, styled natively in macOS 27 Liquid Glass)  
> **Pricing:** Free download (unlimited collections, up to 100 documents per collection, all **23 field types** included) + **$12.99 USD one-time Universal Lifetime Pro** (`com.curiodb.app.pro.lifetime` — unlocks Mac, iPhone, and iPad with Apple Family Sharing; zero subscriptions)  
> **Companion Changelog:** [Curio for iPhone & iPad (`marketing/changelog-ios.md`)](changelog-ios.md) · [Unified Index (`../CHANGELOG.md`)](../CHANGELOG.md)

---

## 1. Mac App Store Connect — "What's New in This Version" (`v2.9.0`)

> **Validation:** Plain-text copy-paste block strictly under Apple App Store Connect's `4,000`-character limit (**`2,035 / 4,000` characters** · `2,061` UTF-8 bytes).

```text
Curio 2.9 expands Curio to 23 structured field types with Repeating Group Fields and Live Conditional Field Visibility—so every form, document view, and synced collection adapts cleanly to your workflow across Mac, iPhone, and iPad.

New in 2.9: Repeating Group Fields (23 Field Types)
• Fixed or Dynamic Repeating Lists: Add the new Group field type to store repeating Phone Numbers, Serial Numbers, Vinyl Tracks, Milestones, Attachments, Links, or AES-256-GCM Secrets inside a single document—either as a Fixed Number of Fields (1–50 numbered slots) or Dynamic mode with a smart "+ Add" button.
• 18 Item Types, FTS5 Search & Formula Functions: Group items support Text, Rich Text, Numbers, Currency, Checkboxes, Ratings, Dates, List Items, Sets, URLs, Pictures (with Web Image Search & encrypted MediaVault sync), Linked Documents, and Touch ID Secrets, plus ITEM_AT, JOIN_ITEMS, COUNT_ITEMS, and SUM across 61 built-in formula functions.

New in 2.9: Live Conditional Field Visibility
• Visual Rules & Formula Mode: Toggle "Show Only When Conditions Match" on any field to build multi-clause AND/OR rules—including native option pickers for List Item and Set fields—or write custom boolean formulas such as {Price} > 100 AND INCLUDES({Tags}, "VIP").
• Real-Time Form & Detail Filtering: Dependent fields animate smoothly into and out of view as you type or select options in Edit Document, and non-matching fields stay hidden across Document Detail, Document List, and Explorer cards.

Recent Highlights (2.7–2.8): Encrypted iCloud Relay & Formulas 2.0
• 1-Click Zero-Knowledge Encrypted iCloud Relay: Sync QR-keyed post-quantum (XWingMLKEM768X25519) padded AES-256-GCM envelopes across Mac, iPhone, iPad, and Siri Shortcuts alongside Local Wi-Fi P2P and Blind Mailbox Folder—blocked automatically while Offline Mode is ON.
• iCloud-Safe Siri Shortcuts, Quick Recipes & Trackpad Swipes: CUR-XXXX Blind Aliases for iCloud Shortcuts, Quick Recipes (Option-Command-R), cursor-aware Formulas 2.0 editor, and two-finger trackpad swipes.
```

---

## 2. Direct `.dmg` & Website Release Summary (`v2.9.0`, Build `19`)

Use this concise summary card on `download.html`, GitHub Releases, and update feeds:

- **Release:** **Curio 2.9.0** (Build `19`) · Released `2026-11-23`
- **Installer:** `Curio.dmg` (`13.6 MB` / `13.0 MiB` / `13,610,363` bytes · Signed with `Developer ID Application: Ryan McMillen (52ZFU5Q53N)` & Hardened Runtime)
- **SHA-256 Checksum:** `10149ef91c87b1f063776e71f7a8812f83f83f9b922837bb5f4f4fd8d1b04846`
- **System Requirements:** `macOS 15.0+` (Universal Apple Silicon & Intel)
- **Highlights in 2.9:**
  - **Repeating `Group` Field Type (23 Field Types):** Configure Fixed Count (`1–50` slots) or Dynamic (`+ Add <Item Label>`) repeating values across 18 item types—indexed in FTS5, sealed in locked `AES-256-GCM` vaults, synced across Mac & iOS, and queryable via `ITEM_AT`, `JOIN_ITEMS`, `COUNT_ITEMS`, and `SUM` across 61 AST formula functions.
  - **Live Conditional Field Visibility:** Show or hide fields dynamically while editing and viewing documents using multi-clause `AND`/`OR` **Visual Rules** (with native `List Item` & `Set` option dropdowns) or **Formula** expressions.
  - **3 Zero-Knowledge Sync Transports (`2.6`–`2.8`):** Sync Mac, iPhone, iPad, and Siri Shortcuts via **Local Wi-Fi & Hotspot Peer Sync**, 1-click **Encrypted iCloud Relay**, or **Custom Blind Mailbox Folder** using QR-keyed `XWingMLKEM768X25519` + `AES-256-GCM` padded envelopes.
  - **Universal Lifetime Pro (`$12.99` Once):** Free forever up to 100 documents per collection with all **23 field types** included; one-time purchase unlocks unlimited documents across Mac, iPhone, and iPad (StoreKit 2 with Family Sharing on the App Store, or offline `Ed25519` `CURIO1.…` Keychain license on Direct `.dmg`).

---

## 3. Complete macOS Version History

### [2.9.0] — 2026-11-23 (Build 19)

#### Added
- **Repeating `Group` Field Type — 23 Structured Field Types (`FieldKind.group` / `FieldValue.group`):**
  - Added `Group` (`square.3.layers.3d`) to `Fields Manager`, supporting **18 item field types** (`Text`, `Rich Text`, `Integer`, `Decimal`, `Currency`, `Checkbox`, `Picture` with Web Image Search, `List Item`, `Set`, `Date`, `Duration`, `Rating`, `Email`, `URL`, `Phone`, `Color`, `Document` reference, and `AES-256-GCM` `Secret`).
  - **Dynamic vs. Fixed Count Repeat Modes (`GroupRepeatMode`):** Choose `User Can Add Any Number` (reorderable/removable entries with a smart singularized `+ Add <Item Label>` pill button) or `Fixed Number of Fields` (`1–50` numbered slots).
  - **SQLite, Vault, Sync & Formula Integration:** Persists `.group([FieldValue])` with full `documents_fts` and `document_links` indexing when unlocked, `AES-256-GCM` (`vault_enc`) encryption when locked, `.secret` item scrubbing on CSV/Shortcuts exports, end-to-end encrypted `MediaVault` sync for repeating `Picture` items, and **61 AST formula functions** (adding `ITEM_AT({Group}, index)` and `JOIN_ITEMS({Group}, separator)` alongside `COUNT_ITEMS`, `SUM`, `AVG`, `MIN`, `MAX`, and `INCLUDES`).
- **Live Conditional Field Visibility (`ConditionalVisibilityRule`):**
  - Added `"Show Only When Conditions Match"` in `Edit field` for all non-primary-title fields, offering both a **Visual Rule Builder** (`All conditions match (AND)` / `Any condition matches (OR)` across 15 field-aware operators with native option pickers for `List Item` and `Set` fields) and **Formula** mode (`CursorAwareFormulaTextField` with clickable `{Field}` tokens and cycle/depth protection).
  - Live evaluation against `draftValues` in `EditDocumentSheet` smoothly animates dependent fields into and out of view as you type or select options, while hiding non-matching fields in `DocumentDetailColumnView`, Column 2 list rows, and `Explorer` cards.

---

### [2.8.0] — 2026-11-22 (Build 18)

#### Added & Security
- **1-Click Zero-Knowledge Encrypted iCloud Relay (`ZeroKnowledgeiCloudRelay`):**
  - Added **Encrypted iCloud Relay** (`isEncryptediCloudRelayEnabled`, default `false`) inside `Settings → Privacy & Security → Linked Devices & QR Sync` (`Encrypted Transports`) right between `Local Wi-Fi & Hotspot Peer Sync` and `Blind Mailbox Folder`.
  - **App Store Private CloudKit Mode:** On App Store builds (`CurioAppStore.entitlements`), exchanges strictly `PaddedSealedEnvelope` (`CurioSealedEnvelope`) and `EpochRotationEnvelope` (`CurioEpochRotation`) records inside the user's private `CloudKit` database (`iCloud.com.curiodb.app`) with silent `CKDatabaseSubscription` push wakeups and encrypted cross-network QR pairing relay — storing zero collection names, zero document titles, and zero field schemas.
  - **Direct `.dmg` iCloud Drive Relay Mode:** Safely inspects process entitlements at runtime (`SecTaskCopyValueForEntitlement`) to prevent unentitled `CKException` crashes on Direct `.dmg` builds, seamlessly routing identical fixed-bucket padded sealed envelopes through `~/Library/Mobile Documents/com~apple~CloudDocs/CurioEncryptedRelay` with automatic `.icloud` stub hydration (`startDownloadingUbiquitousItem`).
- **Debounced Automatic Sync (`WorkspaceStore`):**
  - Added coalesced (~`1.2s`) automatic background sync triggered on document/collection saves, `CurioShortcutsHostStore` Siri Shortcut mutations, and `NSApplication.didBecomeActiveNotification` so Mac and iPhone/iPad stay effortlessly current.
- **Strict Air-Gap Gate & Outbound Relay Transparency:**
  - `ZeroKnowledgeiCloudRelay` throws `CurioSecurityError.offlineModeActive` immediately before any socket or file relay call whenever **Offline Mode** is `ON`; toggling the relay on while air-gapped presents an explicit `Keep Offline` vs `Turn Off Offline Mode & Enable` confirmation alert.
  - CloudKit sync exchanges record inspectable entries (`icloud.apple.com`) inside the RAM-only **Outbound Network Activity** log and update **Local Diagnostics** relay status.

---

### [2.7.0] — 2026-11-19 (Build 17)

#### Added & Changed
- **Formulas 2.0 Engine & Cursor-Aware Editor (`FormulaAndSummaryEngine`, `CursorAwareFormulaTextField`):**
  - Expanded built-in AST catalog to **59 functions** across 5 categories (`Math & Finance`, `Dates & Renewals`, `Text & Formatting`, `Logic & Conditions`, `Linked Lookups`), adding `MONTHLY_COST`, `ANNUAL_COST`, `NEXT_RENEWAL`, `PMT`, `COMPOUND`, `MEDIAN`, `CLAMP`, `CURRENCY`, `PERCENT`, `TODAY`, `DAYS_SINCE`, `MONTHS_BETWEEN`, `YEARS_SINCE`, `ADD_DAYS`, `ADD_MONTHS`, `FORMAT_DATE`, `PROPER`, `TRIM`, `LEFT`, `RIGHT`, `SLICE`, `REPLACE`, `REGEX_EXTRACT`, `REGEX_MATCH`, `COALESCE`, `SWITCH`, `LINK_AVG`, and `LINK_JOIN` with friendly validation hints.
  - Built `CursorAwareFormulaTextField` (`NSTextView` with smart quotes disabled) inserting `{Field}` / `{Link.Field}` chips and function snippets directly at the cursor (`cursorOffsetInSnippet`), paired with `FormulaReferenceGuideSheet`.
- **Shortcuts iCloud Privacy Protections & Quick Recipes (`CurioShortcutsBridge`, SQLite Migration V5):**
  - Added **Zero-Knowledge Blind Alias Tokens** (`"Hide Names in iCloud Shortcuts"`, ON by default) replacing collection and document titles in iCloud-synced Shortcuts with `CUR-XXXX` / `Short ID` tokens.
  - Added per-collection **Shortcuts Access** policy (`Allowed`, `Require Touch ID`, `Hidden` — locked and `localOnly` collections default to `Hidden`), `isEligibleForSearch = false` Spotlight/Biome isolation, `.secret` field scrubbing across all Shortcut actions, and an inspectable RAM-only **Shortcuts Activity** subpage.
  - Added **Quick Recipes** (`⌥⌘R` / `QuickRecipesSheet`: Subscription Quick-Add, URL Bookmark, Key-Value/Delimited Clipboard, and Clean Template Clone), plus cross-collection **Move Document** (`Move to >`) and **Duplicate Document**.
- **Apple Notes Unified Scoped Search, Inline Gallery & Two-Finger Trackpad Swipes:**
  - Unified search into a single top-right `🔍▾ Search` bar (`⌘F` / `⌘K`) with `Current Collection` vs `All Collections` scope and suggested filter tokens (`Pinned Documents`, `Documents with Images`, `Documents with Links`, `Formulas`), plus **Inline Gallery** (`⇧⌘G`) and native `[Share]` (`NSSharingServicePicker`).
  - Added 1:1 spring-physics **two-finger trackpad swipe gestures** (`CurioTrackpadSwipeRow` with alignment haptics: swipe right to `Pin / Unpin`, swipe left to `Share` or `Delete`) and rich context menus across rows, gallery cards, and image fields.
- **Per-Field Web Image & Brand Logo Search (`WebImageDiscoveryService`):**
  - Added opt-in `Allow Web Image & Logo Search` per `.image` field (`Find Web Image / Logo…`), querying domain touch-icons/`og:image`, App Store artwork, Wikimedia Commons, and Openverse CC strictly through `NetworkBoundaryGuard.secureFetch` with locked-collection `MediaVault` encryption.

---

### [2.6.0] — 2026-11-14 (Build 16)

#### Added
- **Signal-Inspired Post-Quantum Sync Engine (`SignalSyncEngine`):**
  - Independent per-device `Curve25519.Signing` (`Ed25519`) and `XWingMLKEM768X25519` hybrid post-quantum KEM (`ML-KEM-768` + `X25519`) keypairs stored strictly in `ThisDeviceOnly` Keychain.
  - Touch ID / Passphrase–gated `Linked Devices & QR Sync` sheet (`CIQRCodeGenerator`) issuing `curio-pair://v1` optical pairing descriptors, with clean `Linked Devices` rows that open a dedicated Linked Device Details page for 60-digit Safety Number verification (`5,200` iterated `SHA-512` rounds) and `Unlink Device` revocation (keeping cipher-suite and epoch internals under the hood).
  - Forward-secret `HKDF-SHA256` symmetric chain ratchets deriving one-time per-batch message keys, paired with fixed-bucket (`4 KB` / `64 KB` / `1 MB`) `LZFSE`-compressed, CSPRNG-padded `AES-256-GCM` sealed envelopes and blinded `HMAC` filenames.
  - Tiered end-to-end encrypted `MediaVault` attachment sync across linked peers.
  - Dual zero-cloud transports: **Local Wi-Fi / Personal Hotspot P2P** (`_curiosync._tcp` via `Network.framework`, permitted even while Internet Offline Mode is ON) and **Blind Mailbox** folder relay (`BlindMailboxSyncRelay` for iCloud Drive with Advanced Data Protection, Proton Drive, Syncthing, Dropbox, or SMB/NAS shares).
- **Schema Migration V4 & Per-Field HLC Smart Merge (`SQLiteDatabase`):**
  - Added `field_hlc` per-field Hybrid Logical Clock metadata table and `saved_view` change-log tracking for deterministic, lossless multi-device merges that preserve concurrent `.multilineText` edits via `[Synced Conflict Copy]`.
  - Added `localOnly: Bool` (`"Keep on This Device Only"`) toggle in New/Edit Collection to exclude sensitive collections from leaving the host Mac.
  - Added instant device revocation (`Unlink`) triggering post-quantum epoch key rotation so unlinked devices are cryptographically locked out of future sync envelopes.
- **Zero-Telemetry Human-Inspectable Diagnostics (`ZeroTelemetryDiagnostics`):**
  - Local-only Apple `MetricKit` (`MXMetricManager`) crash and hang payload recorder combined with an in-memory error ring buffer.
  - Deterministic `DiagnosticSanitizer` scrubbing file paths (including spaces), UUIDs, email addresses, `Bearer`/API tokens, 28-character Crockford Decryption Keys, and quoted field values before rendering plain-text reports inside `LocalDiagnosticsReportSheet` (`Settings → Local Diagnostics → Inspect…`).
- **Universal Purchase Continuity:** Synced `CurioProStore` (`com.curiodb.app.pro.lifetime`, `$12.99` USD once with Family Sharing) across macOS, iOS, and iPadOS alongside Curio 2.6 for iPhone & iPad.

---

### [2.4.0] — 2026-11-12 (Build 14)

#### Added & Security
- **Offline Mode ON by Default & Network Transparency (`NetworkBoundaryGuard`):**
  - Curio ships with Offline Mode ON by default (`0` outbound packets or DNS queries on launch, verifiable in Little Snitch or LuLu).
  - First-time Online Catalog Auto-Fill presents an explicit opt-in consent prompt (`OfflineAutoFillConsentSheet`), backed by per-provider toggles and a session-ephemeral, 1-click clearable **Outbound Network Activity Log**.
- **True At-Rest Cryptographic Vaults (`SecurityVault`, `SQLiteDatabase`, `MediaVault`):**
  - Upgraded Locked Collections from a UI gate to full at-rest encryption: `document_values` are sealed with `AES-256-GCM` + AAD (`value_tag = 'vault_enc'`), `documents_fts` full-text index tokens are purged on disk whenever locked, and locked `MediaVault` cover art/thumbnails (`CURIOENC` + `AES-256-GCM`) decrypt strictly in memory (`CurioImageMemoryCache`, purged on lock).
- **28-Character Crockford Decryption Key & RAM-Only Passphrase (`CurioVaultKeyManager`):**
  - Added 256-bit Zero-Knowledge Vault Keys formatted as a human-savable **28-character Crockford Decryption Key** (`XXXX-XXXX-XXXX-XXXX-XXXX-XXXX-XXXX`).
  - Choice between everyday Touch ID `ThisDeviceOnly` Keychain unwrap or compelled-biometric-resistant **600,000-round `PBKDF2-HMAC-SHA256` RAM-Only Passphrase** mode (key held strictly in active memory and zeroed on lock or quit).
  - Added configurable **Auto-Lock Timers** (`Immediately`, `1 min`, `5 min`, `15 min`, plus app-hide and sleep/screen-lock observers) and **`⌃⌘L` Lock Vault Now** panic shortcut.
  - Added zero-knowledge **`.curioarchive` Encrypted Workspace Backups** (`LZFSE` + `AES-256-GCM`) alongside portable JSON/CSV exports.
- **Forensic Disk Hygiene, Clipboard/Screen Guards & Audit Proof:**
  - Enabled SQLite `PRAGMA secure_delete = ON` by default to zero freed B-tree pages on deletion, plus **Compact & Wipe Free Space (`VACUUM`)** and **Cryptographic Wipe Workspace**.
  - Enabled automatic **GPS, camera serial, and EXIF/TIFF timestamp stripping** on image import (`MediaVault.ingestImageData`).
  - Added `ConcealedClipboard` (`org.nspasteboard.ConcealedType` + `TransientType`) with 30-second auto-expiration for copied secrets and tokens.
  - Added **Block Screen Recording & Screenshots** (`NSWindow.sharingType = .none`), **Blur Window When Inactive**, external IPC kill-switches (**Allow Apple Shortcuts & Siri Access**, **Allow `curio://` External Links**, **Exclude Database from System Backups**), and a **`Verify…` Privacy Audit Sheet** with copyable Terminal verification commands (`codesign`, `otool -L`, `sqlite3 PRAGMA`).

---

### [2.3.7] — 2026-11-12 (Build 13)

#### Changed
- **Fields Manager Slide-In Edit Mode:** Unified `All Fields` into a clean single-card catalog with right-aligned `"i"` buttons; clicking `Edit` (or creating a new Custom collection) smoothly slides in `-` delete and `+` add controls alongside `≡` drag-and-drop field reordering.

### [2.3.6] — 2026-11-12 (Build 12)

#### Changed
- **System Settings Control Uniformity:** Standardized `CurioPillButtonStyle` to match native macOS System Settings neutral borderless pills (`13pt` regular typography, zero internal icon/shortcut clutter).
- **Unified Export Flow:** Consolidated **Spreadsheets, Import & Export** into one Settings subpage with a single `Export…` format picker (`CSV`, `TSV`, `Markdown`, `JSON`) and removed redundant per-row `"i"` buttons.

### [2.3.5] — 2026-11-12 (Build 11)

#### Added
- **1-Click Starter Shortcuts & `ShortcutsLink`:** Added Apple's native `ShortcutsLink` capsule button (`"Open Shortcuts"`), individual `"i"` parameter/syntax popovers for all 12 Curio `AppIntent` actions, and 12 Apple-signed starter `.shortcut` files bundled in-app for 1-click `+ Add` installation.

### [2.3.4] — 2026-11-12 (Build 10)

#### Changed
- **Settings Navigation & Interactive Quick Guide:** Reorganized Settings into structured `<` Back subpages, added top-right circular Liquid Glass `"i"` header popovers (`CurioHeaderInfoButton`), upgraded action pills, and turned **Quick Guide** into 6 interactive step-by-step tutorial cards.

### [2.3.3] — 2026-11-12 (Build 9)

#### Fixed
- **Apple Shortcuts (`linkd`) XPC Registration & Code Signing:** Configured Developer ID + Hardened Runtime signing in `project.yml` and `scripts/update_app.sh`, cleaned duplicate LaunchServices registrations, and made `LocalDataBridgeServer` Keychain token loading lazy so `com.apple.linkd.mediator` registers all 12 Shortcuts actions cleanly on launch.

### [2.3.2] — 2026-11-12 (Build 8)

#### Changed
- **Calm Active Cards & Optional Detail Column:** Replaced the blue selection border on active document cards with a subtle neutral surface tint, removed duplicate collection icons on inline pinned and linked rows, and made the right-hand Document Detail column closed by default until a document is opened (collapsible via click, `⋯ → Close Document`, or `⌥⌘I`).

### [2.3.1] — 2026-11-12 (Build 7)

#### Changed
- **Unified Form Geometry & Right-Aligned Switches:** Standardized all modal sheets and Settings forms onto `CurioFormMetrics` (`CurioFormCard`, `CurioFormToggleRow`) with consistent `14pt` leading labels and right-aligned `.switch` toggles across all 16 toggle controls.

### [2.3.0] — 2026-11-12 (Build 6)

#### Added & Fixed
- **Zero-Lag Column Resizing:** Memoized `WorkspaceStore` hot paths by `dataRevision`, added `CurioImageMemoryCache` (`NSCache`) for zero-I/O thumbnail layout passes, and upgraded split-column drag handles to parent/global coordinate spaces with window-width clamping.
- **Inline Sidebar Pins & Calm Search Placeholders:** Added collapsible inline `Pinned` items (up to 6 documents directly in the sidebar) and softened search placeholder contrast across Light and Dark mode.
- **Advanced Fields Upgrade + `?` Syntax Guides:** Added `{Link.Field}` cross-collection dot-notation, 18+ new functions, and live syntax validation/preview to `Formula`; searchable instant-create link pickers and 1-click reciprocal `Inverse Relationship` creation to `Document`/`Documents`; target-field dropdowns to `Summary`; inline tag creation with wrapping flow layouts to `List Item`/`Set`; and interactive `?` info popovers throughout.

---

### [2.2.0] — 2026-11-12 (Build 5)

#### Added
- **Apple Notes Unified `46pt` Top Bar:** Fixed `[Sidebar, Settings]` toolbar coordinates across open/collapsed sidebar states, flush full-height sidebar clearing window traffic lights, top-right `⌘K` Global Search pill, system blue `#007AFF` accent, passive click-to-focus search (`ClickToFocusSearchField`), and hardened `⌘[` Back navigation.
- **12 Siri & Apple Shortcuts (`AppIntents`):** Added `Add Document`, `Auto-Fill Document from Online Catalog`, `Find Documents`, polymorphic `Get Document Field or JSON` (with live Formula & Rollup evaluation), `Update Document`, `Calculate Collection Summary`, `Sync Spreadsheet into Collection`, `Export Collection to Spreadsheet`, `Create Collection`, `Open Collection`, `Open Document`, and `Delete Document`, plus `curio://add`, `curio://search`, and `curio://collection` URL automation.
- **Spreadsheet Sync & Opt-In `127.0.0.1` Data Bridge API:** Added `SpreadsheetBridgeCodec` (`⇧⌘C` Copy TSV, `⌥⌘V` Paste & Upsert by `Short ID` / `UUID` / Title, Excel UTF-8 BOM CSV, TSV, Markdown, JSON) and `LocalDataBridgeServer` (disabled by default, loopback-only `127.0.0.1` `NWListener`, Keychain 192-bit `Bearer` & `?feed_token=` constant-time `HMAC-SHA256` auth, browser `Origin` `403` anti-CSRF guard, and zero `.secret` or locked-collection exposure).

---

### [2.1.0] — 2026-11-12 (Build 4)

#### Added & Changed
- **Official Apple Liquid Glass & HIG Architecture:** Enforced strict separation between the floating Functional Liquid Glass Layer (`Glass.regular`, `GlassEffectContainer`, `.buttonStyle(.glass)`) and the Content Layer (`CurioGroupedCardModifier` elevated semantic cards with zero glass-on-glass blur stacking), soft top scroll-edge transitions (`.scrollEdgeEffectStyle(.soft, for: .top)`), native Liquid Glass sheet backgrounds, Title-Style capitalization, and full VoiceOver accessibility labels.
- **Native Swift Charts & Explorer Table Upgrades:** Added `CollectionChartsView` (bar + average rule, categorical distribution, and timeline area/line charts with takeaway headlines and VoiceOver mark values) accessible via `"Explore Charts"` in Summary, plus clickable column sorting, column resizing, and alternating rows in the `Explorer` Table view.

---

### [2.0.0] — 2026-11-12 (Build 3)

#### Changed
- **3-Column Master–List–Detail Workspace:** Restructured Curio into a clean 3-column layout (`Sidebar` → `Document List` with Search, collapsible/pinnable `Summary`, and `⋯` Collection Menu → `Document Detail` with grouped read-mode cards, `Short ID`, and `Edit document`), backed by SQLite Migration V3.
- **Rich Field Presentation & Redesigned Modals:** Added per-field presentation controls (`Show in list`, `Style: Title/Detail`, `Add divider`, `Visibility`, `Hide if empty`, `Show caption`, `Number of lines`) and rebuilt `New collection`, `Fields`, `Edit document`, `Lists`, `Summary`, `New view`, `Explorer` (multi-column Table/Gallery/Board), and `Settings` sheets.

---

### [1.1.0] — 2026-11-12 (Build 2)

#### Changed & Fixed
- **16-Point App Review UI/UX Overhaul:** Replaced heart favorites with a minimal `Pinned` system (collapsible sidebar section + Collection-grouped Masonry Cards and Standard Line List toggle), enforced strict icon restraint on fields and saved views, made the per-collection Summary ribbon optional and off by default (SQLite Migration V2), added custom dropdown option color swatches, removed fallback gradient cover images, separated global window toolbar controls from collection headers, and added full-page `⌘[` Back navigation history.

---

### [1.0.0] — 2026-11-11 (Build 1)

#### Added
- **Initial Release:** Clean-room native macOS personal database (`Swift 6.0` strict concurrency, `CurioCore` modular package) featuring normalized SQLite3 + FTS5 full-text search, 22 field types, cross-collection `document_links` and inverse backlinks, non-`eval` AST Formula & Summary engine, SHA-256 content-addressed `MediaVault`, Online Catalog Auto-Fill connectors (OpenLibrary, iTunes, MusicBrainz, Wikipedia, TMDB, Discogs, Google Books, Custom HTTPS JSON mapper), Touch ID collection locks, `CryptoKit` `AES-256-GCM` secret fields with AAD, SSRF/CSV-injection/path-traversal guards, Table (`⌘1`), Gallery (`⌘2`), Kanban (`⌘3`), `⌘K` Command Palette, and StoreKit 2 Free Tier (unlimited collections up to 100 documents each) + Lifetime Pro (`com.curiodb.app.pro.lifetime`).
