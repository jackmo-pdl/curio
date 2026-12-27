# Curio — Unified Brand, Vocabulary & Cross-Platform Messaging Guide (`v2.9.2`)

This guide is the single source of truth for **Curio** across **GitHub**, the **Apple App Store** (Mac, iPhone, and iPad), the **Curio Website** (`curiodb.app`), and the **Figma Site**. Every surface mirrors the same clear, simple language, exact capability counts, pricing phrasing, and verifiable privacy guarantees.

---

## 1. Canonical Product & Release Facts (`v2.9.2`, Build `39`)

| Attribute | Canonical Value |
|---|---|
| **Product Name** | **Curio** (`Curio 2.9.2` / `v2.9.2`, Build `39`) |
| **App Store Title** | `Curio: Database & Organizer` (`27 / 30` chars) |
| **App Store Subtitle (Universal)** | `Projects, Lists, Maps & Sync` (`28 / 30` chars — shared across Mac, iPhone, and iPad) |
| **App Store URL** | `https://apps.apple.com/app/curio/id6834726486` |
| **Bundle Identifier** | `com.curiodb.app` (Universal Purchase across Mac, iPhone, and iPad) |
| **Supported Platforms** | **Mac** (`macOS 15.0+`, Apple silicon) · **iPhone** (`iOS 18.0+`) · **iPad** (`iPadOS 18.0+`) |
| **Design Language** | Native macOS, iOS, and iPadOS **Liquid Glass** (three-column workspace on Mac and iPad; four-tab workspace on iPhone; `100%` Dynamic Type on iOS & widgets) |
| **Core Engine** | Local on-device **SQLite** database with instant **FTS5** full-text search (`100%` native Apple frameworks, zero third-party SDKs) |
| **Field Types** | **26 field types** (including `Barcode / QR Code`, `Address / Map`, `Code Block`, `Group` repeating fields, `Encrypted Password`, links, rollups, and `Formula`) + **conditional field visibility** |
| **Notes & Notebooks** | Built-in **Quick Notes** (`⌥⌘N`) and custom **Notebooks** with Markdown, checklists, tags, photos, embedded barcodes, note moving, two-way `[[Document]]` links, and **Share to Note** |
| **Formula Engine** | **62 built-in formula functions** across math & finance, dates, text, logic & groups, and linked lookups |
| **Collection Views** | **6 inline views**: **List**, **Gallery**, **Map** (Apple Maps), **Table** (sortable & groupable by Single-Select with inline barcodes), **Board**, and **Charts** (Swift Charts) |
| **Onboarding & Guides** | Built-in **`Getting Started`** collection (`5` visual guides, `1` pinned welcome item) + progressive native Apple **`TipKit`** contextual hints |
| **Catalog, Barcodes & Capture** | Full-screen **Barcode Studio** (`⌥⌘B`: 2-stage Apple Vision + CoreML scanner across 24 formats, **14 ISO 1D/2D encoders**, and **20-standard offline decoder**) · **Offline catalog packs** (under 2 ms local FTS5 lookup) · Optional online catalog & web image lookup · **Save to Curio** Share Sheet (**Web Clips**, **Share to Note**, images, and CSVs) |
| **Automation & Widgets** | **53 Apple Shortcuts actions** (`35` bundled starter shortcuts) + `curio://` links + interactive **Widgets** (`Collection Summary`, `Chart Pulse`, `Gallery Slideshow`, `Pinned Items`) & Control Center controls |
| **Free Plan** | **Curio Free (`$0` forever)** — unlimited collections, sub-collections, and notebooks, up to **100 items per collection**, with **every feature unlocked** |
| **Pro Upgrade** | **Curio Pro (`$12.99` one-time)** · `com.curiodb.app.pro.lifetime` (App Store IAP display name: `Curio Pro - Lifetime`) — unlocks **unlimited items in every collection** and **unlimited CSV & spreadsheet row imports** across **Mac, iPhone, and iPad** with **Apple Family Sharing** |
| **Subscriptions** | **Zero** recurring subscriptions, cloud accounts, or usage meters |
| **Default Network Posture** | **Offline Mode ON by default** (`0` outbound connections on launch; App Store Privacy Label: **Data Not Collected**) |
| **Open Source License** | **GNU General Public License v3.0 (GPLv3)** |

---

## 2. Standardized Vocabulary & Phrase Rules

Use the **Standardized Phrase** column across all marketing, App Store listings, website pages, and GitHub copy. Avoid the **Retired / Drifted Phrase** column.

| Concept | Standardized Phrase (Use Everywhere) | Retired / Drifted Phrase (Do Not Use) |
|---|---|---|
| **Supported devices** | `Mac, iPhone, and iPad` | Any mention of `Apple Watch`, `watchOS`, `CurioWatch`, `wrist workflows`, `Digital Crown`, or `complications` |
| **Records in a collection** | `items` (`up to 100 items per collection`, `unlimited items in every collection`, `link items across collections`) | Mixing `documents`, `records`, `rows`, and `entries` in marketing/pricing limits *(reserve `Document` / `Documents` strictly for the two relational field type names and `curio://document` technical URLs)* |
| **Saved favorites** | `Pinned` (`Pin`, `Unpin`, `Pinned items`) | `Favorites`, `Starred`, `Bookmarks` |
| **Plan names** | `Curio Free` (`$0 forever`) and `Curio Pro` (`$12.99 one-time`, Universal Purchase with Family Sharing; App Store IAP title: `Curio Pro - Lifetime`) | Direct `.dmg` sales, Stripe checkout, or `CURIO1.` offline license keys |
| **Field count** | `26 field types` | `22 field types`, `23 field types`, `23+ field types`, `24 field types`, `25 field types` |
| **Field names** | `Text`, `Rich / Long Text`, `Code Block`, `Barcode / QR Code`, `Integer Number`, `Decimal Number`, `Currency`, `Checkbox`, `Rating`, `Date`, `Duration / Time Unit`, `Single-Select`, `Multi-Select`, `URL / Link`, `Email`, `Phone`, `Address / Map`, `Color Swatch`, `Image`, `Encrypted Password`, `Document`, `Documents`, `Inverse Relationship`, `Group`, `Formula`, `Summary` | Calling `Single-Select` `"List Item"` or `Multi-Select` `"Set"` in marketing lists (use the exact UI display names) |
| **Formula count** | `62 built-in formula functions` (or `62 formula functions`) | `18+ functions`, `59 functions`, `61 functions` |
| **Views** | `List`, `Gallery`, `Map`, `Table`, `Board`, and `Charts` (all inline in the main window) | `Four views`, modal `Explorer sheet` |
| **Onboarding** | `Getting Started` guide collection (`5` visual guides) and `Apple TipKit` contextual hints | Multi-step mandatory spotlight tours or dual `Curio Guides` collection + notebook |
| **Shortcuts & API** | `53 Apple Shortcuts actions` (`35 starter shortcuts`) and `curio://` links | `12 Siri & Apple Shortcuts`, `52 Apple Shortcuts actions`, `127.0.0.1 Local Data Bridge`, `Local REST API` |
| **Share Sheet** | `Web Clips` and `Share to Note` via the `Save to Curio` Share Sheet | Unspecified browser extensions |
| **Widgets** | `Desktop, Home Screen, and Lock Screen widgets` (`Collection Summary`, `Chart Pulse`, `Gallery Slideshow`, `Pinned Items`) + `Control Center` | Watch face or Smart Stack complications |
| **Vault & App locks** | `Touch ID and Face ID App Lock & collection locks` (`AES-256-GCM` encryption on disk, `28-character decryption key` or `memory-only passphrase`) | Vague claims like `"military-grade encryption"` |
| **Device sync** | `Encrypted QR device sync` across `Local Wi-Fi & Hotspot Peer Sync`, `Encrypted iCloud Relay`, or a `Blind Mailbox Folder` (verified by `60-digit Safety Number`, post-quantum `XWingMLKEM768X25519` + `AES-256-GCM`) | Implying Curio runs a cloud account or central sync server |
| **Backups** | `Encrypted .curioarchive backups` (bundling photos and vault keys) + open `CSV`, `TSV`, `Markdown`, and `JSON` import/export | Claiming backups omit attached photos |

### Editorial Voice Principles
1. **Clarity & Simplicity First:** Lead every sentence with what the user can do in plain English (*"Organize collections, projects, and private items locally on Mac, iPhone, and iPad"*), then state the exact technical guarantee (*"Stored in local SQLite with AES-256-GCM locked collections"*).
2. **One Voice Across Every Surface:** GitHub, the Mac App Store, the iOS & iPadOS App Store, `curiodb.app`, and `figma-site` describe the same product with the same numbers, plan names, and terms.
3. **Verifiable Proof Over Marketing Fluff:** Name concrete capabilities and primitives (`SQLite + FTS5`, `AES-256-GCM`, `XWingMLKEM768X25519`, `600,000-round PBKDF2-HMAC-SHA256`, `Offline Mode ON by default`, `Data Not Collected`).

---

## 3. Standardized Copy Blocks (Ready to Reuse Across Platforms)

### North Star Mission (`48` words — Canonical "Who We Are" Anchor)
> Curio gives everyday people and small businesses one private, local workspace on Mac, iPhone, and iPad to inventory what matters, connect every detail, and see live analytics at a glance. Built to replace scattered notes, fragile spreadsheets, and monthly cloud subscriptions, Curio keeps your items, barcodes, notes, and numbers 100% yours.

### One-Line Tagline (`16` words — GitHub Header, Social Bios, Directory Listings)
> A personal database to organize collections, projects, and private items locally on Mac, iPhone, and iPad.

### Short Summary (`48` words — Product Directories, Release Blurbs, Meta Summaries)
> Curio is a local-first personal database for Mac, iPhone, and iPad. Organize projects, inventories, notes, places, and collections offline with 26 field types, Barcode Studio, 62 formula functions, Apple Maps, Swift Charts, Touch ID and Face ID locks, and encrypted QR sync. Free up to 100 items per collection.

### Standard Overview (`104` words — Press Kit, GitHub Overview, Storefront Lead)
> Curio is a fast, local-first personal database and organizer built natively in Liquid Glass for Mac, iPhone, and iPad. Keep client projects, home and studio inventories, notes and notebooks, places, tasting logs, media libraries, and private vaults structured in one local SQLite workspace—with 26 field types, Barcode Studio, conditional field visibility, 62 formula functions, two-way Numbers and Excel sync, Web Clips, Share to Note, interactive widgets, and six inline views: List, Gallery, Map, Table, Board, and Charts. Offline Mode is on by default with zero accounts, zero telemetry, Touch ID and Face ID locks, encrypted QR sync, and zero subscriptions.

---

## 4. Cross-Platform Capability Matrix: Mac vs. iPhone vs. iPad (`v2.9.2`)

| Capability | Curio for Mac (`macOS 15.0+`) | Curio for iPhone (`iOS 18.0+`) | Curio for iPad (`iPadOS 18.0+`) |
|---|---|---|---|
| **Workspace Layout** | Three-column Liquid Glass workspace (`Sidebar`, `Item List`, in-place `Detail Inspector` via `⌘E`) + `Quick Notes` & `Notebooks` | Four-tab Liquid Glass workspace (`Collections` with `Notes` & `Barcode Studio`, `Sync`, `Settings`, sectioned `Search`) | Three-column `NavigationSplitView` workspace across `Collections`, `Pinned`, `Sync`, and `Settings`; adaptive tabs in Compact width |
| **6 Inline Views** | `List`, `Gallery` (`⇧⌘G`), `Map` (`⇧⌘M`, Apple Maps), `Table`, `Board`, and `Charts` (Swift Charts) | `List`, `Gallery`, `Map` (Apple Maps), `Table`, `Board`, and `Charts` (Swift Charts) | `List`, `Gallery`, `Map` (Apple Maps), `Table`, `Board`, and `Charts` (Swift Charts) |
| **26 Field Types & Rules** | All 26 field types, repeating `Group` fields, and live conditional visibility rules | All 26 field types, repeating `Group` fields, and live conditional visibility rules | All 26 field types, repeating `Group` fields, and live conditional visibility rules |
| **62 Formula Functions** | Cursor-aware formula editor, `{Link.Field}` lookups, rollups, and exact base-10 `Currency` math | Cursor-aware formula editor, `{Link.Field}` lookups, rollups, and exact base-10 `Currency` math | Cursor-aware formula editor, `{Link.Field}` lookups, rollups, and exact base-10 `Currency` math |
| **Barcode Studio & Catalogs** | Full-screen **Barcode Studio** (`⌥⌘B`: 14 ISO encoders, Vision+CoreML scanner & 20-standard decoder) + **Offline Catalog Packs** + `⇧⌘K` lookup | Full-screen **Barcode Studio** (live camera + Vision/CoreML scanner, 14 encoders & 20-standard decoder) + **Offline Catalog Packs** + online lookup | Full-screen **Barcode Studio** (live camera + Vision/CoreML scanner, 14 encoders & 20-standard decoder) + **Offline Catalog Packs** + online lookup |
| **Notes, Web Clips & Media** | `Quick Notes` (`⌥⌘N`), `Notebooks`, `[[Document]]` links, **Save to Curio** Share Sheet (Web Clips & Share to Note) + GPS/EXIF photo stripping | `Quick Notes`, `Notebooks`, `[[Document]]` links, **Save to Curio** Share Sheet (Web Clips & Share to Note) + GPS/EXIF-scrubbed `PhotosPicker` | `Quick Notes`, `Notebooks`, `[[Document]]` links, **Save to Curio** Share Sheet (Web Clips & Share to Note) + GPS/EXIF-scrubbed `PhotosPicker` |
| **Widgets & Shortcuts** | Interactive Desktop widgets + **53 Apple Shortcuts actions** (`35` starter shortcuts) + `curio://` | Home Screen & Lock Screen widgets, Control Center controls + **53 Apple Shortcuts actions** + `curio://` | Home Screen & Lock Screen widgets, Control Center controls + **53 Apple Shortcuts actions** + `curio://` |
| **Spreadsheets & Backups** | Two-way copy/paste upsert with Numbers & Excel (`⇧⌘C` / `⌥⌘V`), CSV/TSV/Markdown/JSON, encrypted `.curioarchive` | Spreadsheet sync, CSV/TSV/Markdown/JSON import & export, encrypted `.curioarchive` backup & restore | Spreadsheet sync, CSV/TSV/Markdown/JSON import & export, encrypted `.curioarchive` backup & restore |
| **App Lock, Vaults & Privacy** | Offline Mode ON by default, Touch ID App Lock (`⌃⇧⌘L`, instant `0s` lock option) & `AES-256-GCM` locked collections (`⌃⌘L`), 45s expiring `localOnly` clipboard, window & sheet capture shield | Offline Mode ON by default, Face ID App Lock & `AES-256-GCM` locked collections, App Switcher blur & sheet scrub on lock, 45s `localOnly` clipboard | Offline Mode ON by default, Face ID / Touch ID App Lock & `AES-256-GCM` locked collections, App Switcher blur & sheet scrub on lock, 45s `localOnly` clipboard |
| **Encrypted Device Sync** | QR pairing (`60-digit Safety Number`) via authenticated Local Wi-Fi P2P, Encrypted iCloud Relay, or Blind Mailbox Folder | QR camera scanner & pairing code via authenticated Local Wi-Fi P2P, Encrypted iCloud Relay, or Blind Mailbox Folder | QR camera scanner & pairing code via authenticated Local Wi-Fi P2P, Encrypted iCloud Relay, or Blind Mailbox Folder |
| **Pricing** | **Curio Free** (up to 100 items/collection) · **Curio Pro** (`$12.99` one-time Universal Purchase + Family Sharing) | Included in **Curio Free** & the single `$12.99` **Curio Pro** Universal Purchase (+ Family Sharing) | Included in **Curio Free** & the single `$12.99` **Curio Pro** Universal Purchase (+ Family Sharing) |

---

## 5. Privacy & Security Proof Points (Plain English ↔ Technical Verification)

### A. Offline by Default & Zero Data Collection
- **Plain English:** *"Curio starts with Offline Mode turned on—zero accounts, zero background connections, and zero analytics."*
- **Technical Proof:** `NetworkBoundaryGuard.secureFetch` blocks outbound requests before socket creation while `isOfflineModeEnabled == true` (`0` packets on launch, plus immediate cancellation of in-flight Apple Maps geocoding if toggled ON), streams responses with a strict `15 MB` cap, async DNS re-verification on every HTTP redirect, and private-IP SSRF blocking when online lookups are enabled, and records every session request in Settings → Outbound Network Activity. App Store Privacy Label: **Data Not Collected** (`NSPrivacyTracking = false`).

### B. Touch ID & Face ID Encrypted Collections
- **Plain English:** *"Locking a collection encrypts its items, barcodes, and photos on disk and removes them from search, backlinks, and widgets until you unlock with Touch ID, Face ID, or your passphrase."*
- **Technical Proof:** Locked collections seal field values and `MediaVault` `.cenc` media blobs with `CryptoKit` `AES-256-GCM` bound to contextual `(collectionID, documentID, fieldID)` AAD, derive `Encrypted Password` keys via `HKDF-SHA256`, purge plaintext tokens from `documents_fts` and Note backlink titles, isolate synced `SavedBarcode` items, and run SQLite `PRAGMA secure_delete = ON`. Keys live in `kSecAttrAccessibleWhenUnlockedThisDeviceOnly` Keychain (backed by a **28-character Crockford Base32 decryption key**) or in volatile RAM via **600,000-round `PBKDF2-HMAC-SHA256`**. `.curioarchive` backups bundle encrypted media and vault key material so locked collections restore cleanly across devices.

### C. Post-Quantum Encrypted QR Sync
- **Plain English:** *"Pair your Mac, iPhone, and iPad by scanning a QR code—no user account required—and sync encrypted changes over local Wi-Fi, your private iCloud container, or any shared folder."*
- **Technical Proof:** Each device generates `Ed25519` signing keys and hybrid post-quantum `XWingMLKEM768X25519` (`ML-KEM-768` + `X25519`) keys in device-only Keychain, verified via a **60-digit Safety Number** (`5,200` `SHA-512` rounds binding KEM identity). Updates are compressed with `LZFSE`, padded into bounded `4 KB` / `64 KB` / `1 MB` (`<= 4 MB` paginated) buckets, sealed with `HKDF-SHA256` forward-secret ratcheted `AES-256-GCM` keys, authenticated with Ed25519 challenge-response over Bonjour LAN (`_curiosync._tcp`), and committed atomically per field via Hybrid Logical Clocks (`HLC`) with tombstones across **Local Wi-Fi & Hotspot Peer Sync**, **Encrypted iCloud Relay** (`CurioZeroKnowledgeZone`), or a **Blind Mailbox Folder**. Collections marked **"Keep on this device only"** never enter sync envelopes.

### D. Privacy-Safe Shortcuts, Widgets, Share Sheet & Local Diagnostics
- **Plain English:** *"Automate Curio with Apple Shortcuts, Share Sheet extensions, and widgets without exposing private collection names or locked items, and read every line of local diagnostic logs before sharing."*
- **Technical Proof:** Full-App Lock (`isAppLockEnabled`) and per-collection locks enforce biometric gates across all 53 Shortcuts actions (`authorizeShortcutsAccess`), redact WidgetKit snapshots (`.privacySensitive()`), hide collection names from Share Sheet target catalogs while locked, defer incoming `curio://` links until unlock, seal Share Sheet spools with App Group Data Protection Keychain keys, copy sensitive credentials and Wi-Fi/2FA barcodes via 45-second expiring `localOnly` `ConcealedClipboard`, and scrub local `MetricKit` logs on-device in `ZeroTelemetryDiagnostics` with zero network code.
