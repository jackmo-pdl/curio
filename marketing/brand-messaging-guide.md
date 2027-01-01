# Curio — Unified Brand, Vocabulary & Cross-Platform Messaging Guide (`v2.9.2`, Build `40`)

This guide is the single source of truth for **Curio** across **GitHub**, the **Apple App Store** (Mac, iPhone, and iPad), the **Curio Website** (`curiodb.app`), and the **Figma Site**. Every surface mirrors the same clear, simple language, exact capability counts, pricing phrasing, and verifiable privacy guarantees.

---

## 1. Canonical Product & Release Facts (`v2.9.2`, Build `40`)

| Attribute | Canonical Value |
|---|---|
| **Product Name** | **Curio** (`v2.9.2`, Build `40` — synced across Mac, iPhone, and iPad) |
| **App Store Title** | `Curio: Database & Organizer` (`27 / 30` chars) |
| **App Store Subtitle (Universal)** | `Inventory, Notes, Maps & Sync` (`29 / 30` chars — shared across Mac, iPhone, and iPad) |
| **App Store URL** | `https://apps.apple.com/app/curio/id6834726486` |
| **Bundle Identifier** | `com.curiodb.app` (Universal Purchase across Mac, iPhone, and iPad) |
| **Supported Platforms** | **Mac** (`macOS 15.0+`, Apple silicon) · **iPhone** (`iOS 18.0+`) · **iPad** (`iPadOS 18.0+`) |
| **Design Language** | Native macOS, iOS, and iPadOS **Liquid Glass** (three-column workspace with `Workspace Home` on Mac and iPad; five-slot iPhone workspace `Home / Collections / Notes / Barcodes + detached Search`; `100%` Dynamic Type on iOS & widgets) |
| **Core Engine** | Local on-device **SQLite** database with instant **FTS5** full-text search (`100%` native Apple frameworks, zero third-party SDKs) |
| **Field Types** | **27 field types** (including `File / PDF` with offline Vision OCR, `Barcode / QR Code`, rich-text `Long Text`, `Address / Map`, `Code Block`, repeating `Group` fields across 21 item types, `Encrypted Password`, links, rollups, and `Formula`) + **conditional field visibility** |
| **Block Notes & Live Embeds** | Standalone **Quick Notes** (`⌥⌘N`) and custom **Notebooks** with a block-based `/` Slash editor (`13` block types, `18` commands), live embedded `[[card:...]]` item preview cards and `[[view:...]]` filtered collection views, unified item **Linked Notes**, two-way `[[Document]]` links, 1-click **Turn Selection into Document**, and **Share to Note** |
| **On-Device Intelligence & Local MCP** | 100% on-device **Schema Generator**, **Formula Assistant**, and **Camera / Photo / PDF Receipt & Shelf Scan** (zero cloud uploads) + opt-in **Local macOS MCP Server** (`127.0.0.1` loopback only, 256-bit Keychain Bearer auth, Touch ID & App Lock gated) |
| **Formula Engine** | **62 built-in formula functions** across math & finance, dates, text, logic & groups, and linked lookups |
| **Collection Views & Dates** | Inline **List**, **Gallery**, **Map** (Apple Maps), **Table** (sortable & groupable by Single-Select with inline barcodes), **Board**, **Calendar & Timeline** (with local expiry alerts, 1-tap Apple Reminders handoff, and `.ics` export), **Inline Dashboard**, and live **Charts** (Swift Charts) |
| **Spatial Storage, Lending & QR Labels** | Nested `Room → Shelf → Box → Item` spatial storage hierarchy, 1-tap **Lent To / Due Back** check-out & return with automatic reminders, and printable multi-up **Avery (`5160`, `5163`, `22806`, `L7163` A4)** QR box sticker sheets |
| **Onboarding & Guides** | First-run **Welcome** choice (`Encrypted Sync & Clips` vs. `Strict Offline Air-Gap`) + built-in **`Getting Started`** collection (`5` visual guides, `1` pinned welcome item) + progressive native Apple **`TipKit`** contextual hints |
| **Catalog, Barcodes & Capture** | Full-screen **Barcode Studio** (`⌥⌘B`: 2-stage Apple Vision + CoreML scanner across 24 formats, **14 ISO 1D/2D encoders**, and **20-standard offline decoder**) · **Offline catalog packs** (under 2 ms local FTS5 lookup) · Optional online catalog & web image lookup · **Save to Curio** Share Sheet (**Web Clips**, **Share to Note**, images, and CSVs) |
| **Automation & Widgets** | **53 Apple Shortcuts actions** (`35` bundled starter shortcuts) + `curio://` links + **7 interactive Widgets** (`Workspace Home`, `Rediscover Spotlight`, `Collection Summary`, `Chart Pulse`, `Gallery Slideshow`, `Vault Stats`, `Pinned Items`) & **6 Control Center controls** |
| **Free Plan** | **Curio Free (`$0` forever)** — unlimited collections, sub-collections, and notebooks, up to **100 items per collection**, with **every feature unlocked** |
| **Pro Upgrade** | **Curio Pro (`$12.99` one-time)** · `com.curiodb.app.pro.lifetime` (App Store IAP display name: `Curio Pro - Lifetime`) — unlocks **unlimited items in every collection** and **unlimited CSV & spreadsheet row imports** across **Mac, iPhone, and iPad** with **Apple Family Sharing** |
| **Subscriptions** | **Zero** recurring subscriptions, cloud accounts, or usage meters |
| **Default Network Posture** | **Boots air-gapped with `0` pre-consent outbound packets** (App Store Privacy Label: **Data Not Collected**); first-run Welcome lets users choose **Encrypted Sync & Clips** (Zero-QR Same-Apple-ID Encrypted iCloud Sync) or **Strict Offline Air-Gap** |
| **Open Source License** | **GNU General Public License v3.0 (GPLv3)** |

---

## 2. Standardized Vocabulary & Phrase Rules

Use the **Standardized Phrase** column across all marketing, App Store listings, website pages, and GitHub copy. Avoid the **Retired / Drifted Phrase** column.

| Concept | Standardized Phrase (Use Everywhere) | Retired / Drifted Phrase (Do Not Use) |
|---|---|---|
| **Supported devices** | `Mac, iPhone, and iPad` | Any mention of `Apple Watch`, `watchOS`, `CurioWatch`, `wrist workflows`, `Digital Crown`, or `complications` |
| **Records in a collection** | `items` (`up to 100 items per collection`, `unlimited items in every collection`, `link items across collections`) | Mixing `documents`, `records`, `rows`, and `entries` in marketing/pricing limits *(reserve `Document` / `Documents` strictly for the two relational field type names and `curio://document` technical URLs)* |
| **Saved favorites** | `Pinned` (`Pin`, `Unpin`, `Pinned items` — unlimited) | `Favorites`, `Starred`, `Bookmarks`, or outdated `6-item pin limit` |
| **Plan names** | `Curio Free` (`$0 forever`) and `Curio Pro` (`$12.99 one-time`, Universal Purchase with Family Sharing; App Store IAP title: `Curio Pro - Lifetime`) | Direct `.dmg` sales, Stripe checkout, or `CURIO1.` offline license keys |
| **Field count** | `27 field types` | `22`–`26 field types` |
| **Field names** | `Short Text`, `Long Text`, `Code Block`, `Barcode / QR Code`, `Integer Number`, `Decimal Number`, `Currency`, `Checkbox`, `Rating`, `Date`, `Duration / Time Unit`, `Single-Select`, `Multi-Select`, `URL / Link`, `Email`, `Phone`, `Address / Map`, `Color Swatch`, `Image`, `File / PDF`, `Encrypted Password`, `Document`, `Documents`, `Inverse Relationship`, `Group`, `Formula`, `Summary` | Calling `Short Text` `"Text"`, `Long Text` `"Rich / Long Text"`, `Single-Select` `"List Item"`, or `Multi-Select` `"Set"` in marketing lists |
| **Formula count** | `62 built-in formula functions` (or `62 formula functions`) | `18+ functions`, `59 functions`, `61 functions` |
| **Views** | `List`, `Gallery`, `Map` (Apple Maps), `Table`, `Board`, `Calendar & Timeline`, `Inline Dashboard`, and `Charts` (Swift Charts) | `Four views`, `Six inline views`, or modal `Explorer sheet` |
| **iPhone Navigation** | `Five-slot iPhone layout (Home, Collections, Notes, Barcodes, plus detached Search)` | `Four-tab layout (Collections, Sync, Settings, Search)` |
| **Notes** | `Block-based Notes & Notebooks` (`/` Slash menu, live `[[card]]` & `[[view]]` embeds, unified `Linked Notes`) | Plain Markdown-only notes or separate unlinked note bodies |
| **AI & MCP** | `On-Device AI` (schema generation, formula assistant, receipt/shelf scan — zero cloud uploads) and `Opt-in Local macOS MCP Server (127.0.0.1)` | Claiming cloud LLM servers or exposing unauthenticated LAN MCP endpoints |
| **Shortcuts & API** | `53 Apple Shortcuts actions` (`35 starter shortcuts`) and `curio://` links | `12 Siri & Apple Shortcuts`, `52 Apple Shortcuts actions`, `Local REST API` |
| **Share Sheet** | `Web Clips` and `Share to Note` via the `Save to Curio` Share Sheet (saved Web Clips work 100% offline) | Claiming Web Clips require internet to browse after saving |
| **Widgets** | `7 interactive Desktop, Home Screen, and Lock Screen widgets` (`Workspace Home`, `Rediscover Spotlight`, `Collection Summary`, `Chart Pulse`, `Gallery Slideshow`, `Vault Stats`, `Pinned Items`) + `6 Control Center controls` | `4 widgets` or Watch complications |
| **Vault & App locks** | `Touch ID and Face ID App Lock & collection locks` (`AES-256-GCM` encryption on disk, `28-character decryption key` or `memory-only passphrase`) | Vague claims like `"military-grade encryption"` |
| **Device sync** | `Automatic Zero-QR Same-Apple-ID Encrypted iCloud Sync` + optional QR-paired `Local Wi-Fi & Hotspot Peer Sync` and `Blind Mailbox Folder` (post-quantum `XWingMLKEM768X25519` + `AES-256-GCM`) | Claiming QR scanning is mandatory for all sync, or implying Curio runs a central sync server |
| **Backups & Imports** | `Encrypted .curioarchive backups` + two-way `Apple Numbers` / `Excel`, `Notion ZIP` workspaces, `CSV`, `TSV`, `Markdown`, and `JSON` | Claiming backups omit attached photos or PDFs |

### Editorial Voice Principles
1. **Clarity & Simplicity First:** Lead every sentence with what the user can do in plain English (*"Organize collections, block notes, PDFs, and physical storage locally on Mac, iPhone, and iPad"*), then state the exact technical guarantee (*"Stored in local SQLite with offline Vision OCR and AES-256-GCM locked collections"*).
2. **One Voice Across Every Surface:** GitHub, the Mac App Store, the iOS & iPadOS App Store, `curiodb.app`, and `figma-site` describe the same product with the same numbers, plan names, and terms.
3. **Verifiable Proof Over Marketing Fluff:** Name concrete capabilities and primitives (`SQLite + FTS5`, `PDFKit + Vision OCR`, `AES-256-GCM`, `XWingMLKEM768X25519`, `600,000-round PBKDF2-HMAC-SHA256`, `127.0.0.1 loopback MCP`, `Data Not Collected`).

---

## 3. Standardized Copy Blocks (Ready to Reuse Across Platforms)

### North Star Mission (`44` words — Canonical "Who We Are" Anchor)
> Curio gives everyday people, collectors, and small businesses one fast, private workspace on Mac, iPhone, and iPad to organize collections, notes, PDFs, barcodes, and physical storage—100% locally with zero accounts and zero subscriptions.

### One-Line Tagline (`18` words — GitHub Header, Social Bios, Directory Listings)
> Your private database, block notes, PDF archive, and physical inventory—built natively for Mac, iPhone, and iPad.

### Short Summary (`51` words — Product Directories, Release Blurbs, Meta Summaries)
> Curio is a local-first personal database and block notes workspace for Mac, iPhone, and iPad. Organize items, PDFs with offline OCR, and storage bins with 27 field types, live database embeds, on-device AI, Calendar alerts, printable QR box labels, and automatic end-to-end encrypted sync. Free up to 100 items per collection.

### Standard Overview (`108` words — Press Kit, GitHub Overview, Storefront Lead)
> Curio is a fast, local-first personal database, block-based notes workspace, and physical inventory organizer built natively in Liquid Glass for Mac, iPhone, and iPad. Keep home gear, warranties, PDF receipts, projects, tasting logs, media libraries, and private vaults structured in local SQLite—with 27 field types, offline Vision OCR, 62 formula functions, on-device AI schema and receipt tools, Calendar & Timeline expiry alerts, printable Avery QR storage labels, Barcode Studio, two-way Numbers and Excel sync, Notion ZIP import, 7 interactive widgets, and an opt-in Local macOS MCP Server. Zero accounts, zero telemetry, automatic Zero-QR encrypted sync, and one-time $12.99 Universal Pro ownership.

---

## 4. Cross-Platform Capability Matrix: Mac vs. iPhone vs. iPad (`v2.9.2`, Build `40`)

| Capability | Curio for Mac (`macOS 15.0+`) | Curio for iPhone (`iOS 18.0+`) | Curio for iPad (`iPadOS 18.0+`) |
|---|---|---|---|
| **Workspace Layout** | Three-column Liquid Glass workspace with `Workspace Home`, Bento headers, Quick-Filter chips, and in-place `Detail Inspector` (`⌘E`) | Five-slot Liquid Glass layout (`Home`, `Collections`, `Notes`, `Barcodes` + detached `Search`) with universal `+` menu and Home-bar Sync/Settings | Three-column `NavigationSplitView` with `Workspace Home`, Bento headers, and adaptive compact layout |
| **Inline Views & Dates** | `List`, `Gallery` (`⇧⌘G`), `Map` (`⇧⌘M`), `Table`, `Board`, `Calendar & Timeline` (expiry alerts, Apple Reminders, `.ics`), `Inline Dashboard`, and `Charts` | `List`, `Gallery`, `Map`, `Table`, `Board`, `Calendar & Timeline` (expiry alerts, Apple Reminders, `.ics`), `Inline Dashboard`, and `Charts` | `List`, `Gallery`, `Map`, `Table`, `Board`, `Calendar & Timeline` (expiry alerts, Apple Reminders, `.ics`), `Inline Dashboard`, and `Charts` |
| **27 Field Types & PDF OCR** | All 27 field types incl. `File / PDF` (Quick Look + offline Vision OCR), rich `Long Text`, repeating `Group` (21 types), and conditional visibility | All 27 field types incl. `File / PDF` (`VNDocumentCameraViewController` scan + offline Vision OCR), rich `Long Text`, repeating `Group`, and conditional visibility | All 27 field types incl. `File / PDF` (document scan + offline Vision OCR), rich `Long Text`, repeating `Group`, and conditional visibility |
| **Block Notes & Live Embeds** | Block-based `Quick Notes` (`⌥⌘N`) & `Notebooks` (`/` Slash menu, 13 block types), live `[[card]]` & `[[view]]` embeds, unified item `Linked Notes` | Block-based `Quick Notes` & `Notebooks` (`/` Slash menu, 13 block types), live `[[card]]` & `[[view]]` embeds, unified item `Linked Notes` | Block-based `Quick Notes` & `Notebooks` (`/` Slash menu, 13 block types), live `[[card]]` & `[[view]]` embeds, unified item `Linked Notes` |
| **On-Device AI & Local MCP** | On-device AI Schema Generator, Formula Assistant & Receipt/PDF Extractor + **Opt-in Local MCP Server** (`127.0.0.1` loopback, Touch ID gated) | On-device AI Schema Generator, Formula Assistant & Camera Receipt/Shelf Extractor (zero cloud uploads) | On-device AI Schema Generator, Formula Assistant & Camera Receipt/Shelf Extractor (zero cloud uploads) |
| **Storage, Lending & QR Labels** | `Room → Shelf → Box → Item` hierarchy, 1-click *Lent To / Due Back* tracking, printable Avery/A4 QR sticker sheets | `Room → Shelf → Box → Item` hierarchy, 1-tap *Lent To / Due Back* tracking, AirPrint/PDF Avery/A4 QR sticker sheets | `Room → Shelf → Box → Item` hierarchy, 1-tap *Lent To / Due Back* tracking, AirPrint/PDF Avery/A4 QR sticker sheets |
| **Barcode Studio & Catalogs** | Full-screen **Barcode Studio** (`⌥⌘B`: 14 ISO encoders, Vision+CoreML scanner & 20-standard decoder) + **Offline Catalog Packs** (`< 2 ms`) | Full-screen **Barcode Studio** (live camera + Vision/CoreML scanner, 14 encoders & 20-standard decoder) + **Offline Catalog Packs** (`< 2 ms`) | Full-screen **Barcode Studio** (live camera + Vision/CoreML scanner, 14 encoders & 20-standard decoder) + **Offline Catalog Packs** (`< 2 ms`) |
| **Widgets, Shortcuts & Imports** | 7 Desktop widgets + 6 Control Center controls (`macOS 26+`) + **53 Apple Shortcuts actions** + Numbers/Excel, Notion ZIP, CSV/TSV/MD/JSON | 7 Home/Lock Screen widgets + 6 Control Center controls + **53 Apple Shortcuts actions** + Numbers/Excel, Notion ZIP, CSV/TSV/MD/JSON | 7 Home/Lock Screen widgets + 6 Control Center controls + **53 Apple Shortcuts actions** + Numbers/Excel, Notion ZIP, CSV/TSV/MD/JSON |
| **App Lock, Vaults & Privacy** | Boots air-gapped, Touch ID App Lock (`⌃⇧⌘L`, `0s` option) & `AES-256-GCM` vaults (`⌃⌘L`), 45s `localOnly` clipboard, window & sheet capture shield | Boots air-gapped, Face ID App Lock & `AES-256-GCM` vaults, App Switcher blur & sheet scrub on lock, 45s `localOnly` clipboard | Boots air-gapped, Face ID/Touch ID App Lock & `AES-256-GCM` vaults, App Switcher blur & sheet scrub on lock, 45s `localOnly` clipboard |
| **Encrypted Device Sync** | Automatic **Zero-QR Same-Apple-ID Encrypted iCloud Sync** + optional QR-paired Local Wi-Fi P2P (`_curiosync._tcp`) or Blind Mailbox Folder | Automatic **Zero-QR Same-Apple-ID Encrypted iCloud Sync** + optional QR camera pairing for Local Wi-Fi P2P or Blind Mailbox Folder | Automatic **Zero-QR Same-Apple-ID Encrypted iCloud Sync** + optional QR camera pairing for Local Wi-Fi P2P or Blind Mailbox Folder |
| **Pricing** | **Curio Free** (up to 100 items/collection) · **Curio Pro** (`$12.99` one-time Universal Purchase + Family Sharing) | Included in **Curio Free** & the single `$12.99` **Curio Pro** Universal Purchase (+ Family Sharing) | Included in **Curio Free** & the single `$12.99` **Curio Pro** Universal Purchase (+ Family Sharing) |

---

## 5. Privacy & Security Proof Points (Plain English ↔ Technical Verification)

### A. Air-Gapped Boot & Zero Data Collection
- **Plain English:** *"Curio starts completely air-gapped with zero accounts, zero background connections, and zero analytics—you decide on first launch whether to stay strictly offline or turn on automatic encrypted sync."*
- **Technical Proof:** `NetworkBoundaryGuard.secureFetch` blocks outbound requests before socket creation (`0` pre-consent packets on launch, plus immediate cancellation of in-flight Apple Maps geocoding if Offline Mode toggles ON), streams responses with a strict `15 MB` cap, re-verifies DNS on every HTTP redirect, blocks private-IP SSRF when online lookups are enabled, and logs session requests in `Settings → Outbound Network Activity`. App Store Privacy Label: **Data Not Collected** (`NSPrivacyTracking = false`).

### B. Touch ID & Face ID Encrypted Collections & OCR Vaults
- **Plain English:** *"Locking a collection encrypts its items, PDFs, barcodes, and photos on disk and hides them from search, backlinks, alerts, and widgets until you unlock with Touch ID, Face ID, or your passphrase."*
- **Technical Proof:** Locked collections seal field values, `MediaVault` `.cenc` images, and up to `50 MB` PDF/file attachments with `CryptoKit` `AES-256-GCM` bound to contextual `(collectionID, documentID, fieldID)` AAD, derive `Encrypted Password` keys via `HKDF-SHA256`, purge plaintext tokens from `documents_fts` and Note backlink titles, exclude locked collections from local notification payloads, isolate synced `SavedBarcode` items, and run SQLite `PRAGMA secure_delete = ON`. Keys live in `kSecAttrAccessibleWhenUnlockedThisDeviceOnly` Keychain (backed by a **28-character Crockford Base32 decryption key**) or in volatile RAM via **600,000-round `PBKDF2-HMAC-SHA256`**.

### C. Automatic Zero-QR & QR-Paired Post-Quantum Encrypted Sync
- **Plain English:** *"Devices signed into your Apple Account discover and sync end-to-end encrypted changes automatically with zero QR scanning—or pair devices directly over local Wi-Fi or a shared folder with a QR code."*
- **Technical Proof:** Same-Apple-ID devices bootstrap automatically via synchronizable iCloud Keychain paired with hybrid post-quantum `XWingMLKEM768X25519` (`ML-KEM-768` + `X25519`) + `Ed25519` + `HKDF-SHA256` forward-secret ratcheted `AES-256-GCM` padded envelopes inside the user's private CloudKit zone (`CurioZeroKnowledgeZone`) or iCloud Drive. Optional QR pairing (`60-digit Safety Number`, `5,200` `SHA-512` rounds) supports cross-account or air-gapped **Local Wi-Fi & Hotspot Peer Sync** (Ed25519 challenge-response over `_curiosync._tcp`) and **Blind Mailbox Folders**, with streaming `<= 4 MB` paginated deltas and atomic per-field `HLC` commits. Collections marked **"Keep on this device only"** never enter sync envelopes.

### D. Privacy-Safe Shortcuts, Widgets, Share Sheet & Loopback Local MCP
- **Plain English:** *"Automate Curio with Apple Shortcuts, Share Sheet extensions, widgets, and optional local AI agents on Mac without ever leaking locked vaults or sending your database to the cloud."*
- **Technical Proof:** Full-App Lock (`isAppLockEnabled`) and per-collection locks enforce biometric gates across all 53 Shortcuts actions (`authorizeShortcutsAccess`), redact WidgetKit snapshots (`.privacySensitive()`), hide collection names from Share Sheet target catalogs while locked, defer incoming `curio://` links until unlock, bind the opt-in macOS MCP Server strictly to `127.0.0.1` loopback with 256-bit Keychain Bearer auth and locked-collection/secret redaction, copy sensitive credentials and Wi-Fi/2FA barcodes via 45-second expiring `localOnly` `ConcealedClipboard`, and scrub local `MetricKit` logs on-device in `ZeroTelemetryDiagnostics`.
