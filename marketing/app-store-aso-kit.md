# Curio — Mac App Store ASO, SEO & Custom Product Pages Kit (`v2.6.0`)

> **Release:** `v2.6.0` (Build `16` — macOS + Universal Purchase Continuity with iPhone & iPad)  
> **Platform:** macOS 15.0+ (Universal / Apple Silicon Native; styled natively in macOS 27 Liquid Glass, paired with Universal iOS / iPadOS 18.0+ companion app)  
> **Bundle ID:** `com.curiodb.app`  
> **Primary Category:** Productivity  
> **Secondary Category:** Business (or Utilities)  
> **Monetization:** Free Download (Unlimited collections, up to 100 documents/collection) + One-Time Universal Non-Consumable IAP (`com.curiodb.app.pro.lifetime` — **$12.99 USD**, unlocks Mac, iPhone & iPad with Apple Family Sharing, zero subscriptions)  
> **Privacy Nutrition Label:** **Data Not Collected** (`NSPrivacyTracking = false`, Offline Mode ON by default with `0` outbound packets on launch, zero third-party analytics or crash SDKs)

---

## 1. Default App Store Product Page Metadata (Character & Byte Validated)

| App Store Connect Field | Value | Length / Limit |
|---|---|---|
| **App Name (Title)** | `Curio: Database & Organizer` | `27 / 30` chars |
| **Subtitle** | `Projects, Assets, Docs & Lists` | `30 / 30` chars |
| **Keywords (`en-US`)** | `collection,catalog,tracker,offline,sqlite,sync,table,kanban,client,crm,csv,vault,sheet,gear,book,db` | `99 / 100` UTF-8 bytes |
| **Bonus Secondary Locale (`es-MX` Keywords)** | `spreadsheet,inventory,encrypted,barcode,isbn,serial,warranty,vendor,contract,vinyl,media,note,local` | `99 / 100` UTF-8 bytes |
| **Promotional Text** | `New in 2.6: Curio for iPhone & iPad with zero-cloud post-quantum QR sync. Organize projects, gear, and libraries in a local SQLite database. Free up to 100 documents.` | `166 / 170` chars |
| **Marketing URL** | `https://curiodb.app` | Valid HTTPS |
| **Support URL** | `https://curiodb.app/docs/` | Valid HTTPS |
| **Privacy Policy URL** | `https://curiodb.app/privacy.html` | Valid HTTPS |
| **Copyright** | `2026 Curio` | Valid |

### Keyword Architecture Notes
- **Zero Duplication Rule:** Apple indexes Title + Subtitle + Keywords together. Every token and stem already present in the Title (`curio`, `database`, `organizer`) and Subtitle (`projects`, `assets`, `docs`, `lists`) is **strictly omitted** from both 100-byte Keywords fields so every byte earns net-new search combinations.
- **Guideline 2.3.7 Trademark Safety:** Zero third-party or competitor trademarks appear anywhere in Title, Subtitle, or Keywords.
- **Singular & Comma-Compact Formatting:** Comma-separated with zero spaces (`collection,catalog,tracker,...`), using singular stems (`collection`, `client`, `sheet`, `table`, `gear`, `book`, `vault`) that match singular and plural English App Store queries automatically.
- **US Storefront Double-Indexing (`es-MX`):** Adding `Spanish (Mexico)` localization in App Store Connect indexes a **second** non-overlapping 99-byte Keywords field across the U.S. App Store (`spreadsheet,inventory,encrypted,barcode,isbn,serial,warranty,...`), expanding indexed search tokens to `198` UTF-8 bytes across `29` distinct high-intent stems.
- **2.6 Cross-Device Combinatorial Coverage:** Combines cleanly into `offline database`, `encrypted database`, `database sync`, `local organizer`, `sqlite database`, `client crm`, `project tracker`, `asset inventory`, `barcode catalog`, `isbn book catalog`, `equipment serial tracker`, `csv spreadsheet`, and `private vault`.

### Default Product Page Screenshot Sequence (`marketing/screenshots/default/` — `2880 × 1800` Opaque RGB)
1. `01-hero-workspace.png` — *"Everything you track, structured."* (3-column Liquid Glass workspace with Client Projects, nested Clients & Contacts, summary rollups, and live formula inspector)
2. `02-formulas-relationships.png` — *"Connected records and live formulas."* (Relational backlinks & contract value rollups across Clients & Contacts)
3. `03-explorer-charts.png` — *"Tables, boards, and visual insights."* (Explorer modal with native Swift Charts comparing Equipment & Assets replacement value)
4. `04-templates-csv.png` — *"Start from templates or import CSV."* (New Collection template gallery + 1-click CSV/TSV import)
5. `05-privacy-security.png` — *"Local by default. Locked with Touch ID."* (Privacy & Security settings showing Offline Mode ON, AES-256-GCM auto-lock, 28-character Decryption Key, and Touch ID Protected Collections)
6. `06-shortcuts-automation.png` — *"Automate with Shortcuts and spreadsheets."* (12 Siri & Apple Shortcuts actions + two-way spreadsheet upsert sync over Software & Vendors)
7. `07-qr-sync-ios.png` — *"Sync privately with iPhone & iPad."* (Mac Linked Devices & QR Sync sheet showing `XWingMLKEM768X25519` post-quantum optical pairing QR code, 60-digit Safety Numbers, and synced iPhone companion)

---

## 2. Full Mac App Store Description (`3,925 / 4,000` characters)

```text
Curio is a fast, local-first database and collection organizer crafted natively in Liquid Glass for Mac — now paired with Curio for iPhone & iPad through zero-cloud, post-quantum encrypted QR sync.

Structure client projects, studio gear, home inventory, contracts, books, vinyl, research notes, and private vaults in one calm, low-density SQLite workspace. No accounts, no cloud lag, no telemetry, and no subscriptions.

THREE-COLUMN LIQUID GLASS WORKSPACE
• Master–List–Detail flow: browse collections, nested sub-collections, Saved Views, and inline Pinned documents in the sidebar; filter instantly via SQLite FTS5 search and customizable Summary cards; inspect clean grouped cards in a collapsible detail pane.
• 120Hz Explorer & Swift Charts: switch between resizable multi-column Table (⌘1), Gallery (⌘2), Board (⌘3), and Swift Charts views.

22 FIELD TYPES, RELATIONAL LINKS & LIVE FORMULAS
• Complete schema toolkit: Text, Rich/Long Text, Integer, Decimal, Currency, Checkbox, Rating, Date, Duration, List Item, Set, URL, Email, Phone, Color Swatch, Picture/Cover, and AES-256-GCM Encrypted Password.
• Connected documents & rollups: link Document and Documents across collections with automatic Inverse Relationship backlinks and Summary rollups.
• Live AST Formula engine: compute values with {Link.Field} dot-notation, LINK_SUM, LINK_MIN/MAX, IF, AND/OR, ROUND, DAYS_UNTIL, and DATE_DIFF.

ONE-CLICK CATALOG AUTO-FILL (⌘K)
• Pull cover artwork, creators, ISBNs, and release years on demand from OpenLibrary, Google Books, Discogs, MusicBrainz, TMDB, iTunes, Wikipedia, or custom HTTPS JSON endpoints.

SHORTCUTS, SPREADSHEETS & LOCAL API
• 12 Siri & Apple Shortcuts actions plus curio:// deep links for instant automation.
• Two-way spreadsheet sync: copy TSV tables (⇧⌘C), paste-and-upsert Numbers or Excel rows by Short ID or Title (⌥⌘V), and import/export CSV, TSV, Markdown, or JSON.
• Opt-in Local Data Bridge: query unlocked collections on 127.0.0.1 with Keychain HMAC-SHA256 bearer tokens.

NEW: IPHONE & IPAD APP + SIGNAL-INSPIRED POST-QUANTUM SYNC
• 1:1 Mac & iOS parity: identical Fields, Lists, Summary, Explorer, and calm subpage Settings across Mac, iPhone, and iPad.
• Optical QR pairing: link devices via Scan QR Code or Show Pairing Code (curio-pair://v1) — zero accounts or servers.
• Post-quantum security: per-device Ed25519 and hybrid XWingMLKEM768X25519 (ML-KEM-768 + X25519) keys in ThisDeviceOnly Keychain, verified with 60-digit Safety Numbers (5,200 SHA-512 rounds).
• Forward-secret envelopes: edits sync in fixed-bucket (4 KB / 64 KB / 1 MB) LZFSE + AES-256-GCM padded envelopes with an HKDF-SHA256 chain ratchet and per-field Hybrid Logical Clock (HLC) Smart Merge.
• Flexible transports: sync over Local Wi-Fi / Hotspot P2P (_curiosync._tcp, active even while Offline Mode is ON) or a Blind Mailbox folder (iCloud Drive ADP, Proton Drive, Syncthing, Dropbox, or NAS). Mark collections "Keep on this device only" and rotate epoch keys on Unlink.

ZERO-TRUST PRIVACY & LOCAL DIAGNOSTICS
• Offline Mode ON by default: zero outbound connections on launch (verifiable in Little Snitch or LuLu).
• True at-rest vaults: locking a collection encrypts field values and MediaVault thumbnails with AES-256-GCM and purges FTS5 tokens on disk. Unlock via Touch ID + your 28-character Decryption Key, or a 600,000-round PBKDF2 RAM-only Passphrase.
• Forensic hygiene: SQLite PRAGMA secure_delete = ON, encrypted .curioarchive backups, automatic GPS/EXIF photo stripping, and 30-second expiring concealed clipboard.
• Local Diagnostics: MetricKit crash/hang logs are scrubbed of PII and inspected on a dedicated subpage before export.

FAIR UNIVERSAL PRICING
• Free Forever: unlimited collections and up to 100 documents per collection with every feature unlocked.
• Curio Pro — Lifetime ($12.99 once): one Universal Purchase unlocks unlimited documents on Mac, iPhone, and iPad with Family Sharing.
```

---

## 3. Custom Product Pages (CPPs) Strategy — 5 Specialized Storefronts

Apple App Store Connect allows up to **35 Custom Product Pages**, each with a dedicated shareable `?ppid=` URL, custom **Promotional Text** (`<= 170` chars), custom **Screenshot Set/Order**, and a 1-to-1 paired website landing page (`https://curiodb.app/product/*.html`) for cohesive Apple Search Ads, social, and newsletter campaigns.

### CPP 1: Power Users, Teams & Client Workflows
- **Internal Name:** `Power Users — Formulas, Shortcuts, Schema & HLC Sync`
- **PPID Slug:** `?ppid=automation-power`
- **Website Pair:** `https://curiodb.app/product/automation-power.html`
- **Target Search Ads / Campaign Keywords:** `relational database mac`, `client database mac`, `apple shortcuts database`, `spreadsheet database`, `project tracker mac`, `offline relational sync`
- **Custom Promotional Text (`147 / 170` chars):**
  `22 field types, live AST formulas, relational backlinks, 12 Siri Shortcuts, spreadsheet upsert, and post-quantum sync across Mac, iPhone, and iPad.`
- **Screenshot Sequence (`marketing/screenshots/cpp-automation-power/`):**
  1. `01-power-hero.png` — *"Connected records and live formulas."*
  2. `02-power-shortcuts.png` — *"Automate with Apple Shortcuts."*
  3. `03-power-charts.png` — *"Multi-column tables, boards, and charts."*
  4. `04-power-autofill.png` — *"22 field types, formulas, and rollups."*

### CPP 2: Equipment, Studio Gear & Asset Tracking
- **Internal Name:** `Inventory — Studio Equipment, Warranties & Mobile Capture`
- **PPID Slug:** `?ppid=inventory-assets`
- **Website Pair:** `https://curiodb.app/product/inventory-assets.html`
- **Target Search Ads / Campaign Keywords:** `asset tracker mac`, `gear tracker`, `warranty tracker`, `serial number log`, `studio asset database`, `home inventory mac`
- **Custom Promotional Text (`158 / 170` chars):**
  `Log studio gear, serials, receipts, and warranties on Mac, iPhone, and iPad. Strip photo GPS metadata, scan barcodes, and export 1-click CSV insurance sheets.`
- **Screenshot Sequence (`marketing/screenshots/cpp-inventory-assets/`):**
  1. `01-inventory-hero.png` — *"Track equipment, serials, and value."*
  2. `02-inventory-charts.png` — *"Instant asset and category breakdowns."*
  3. `03-inventory-privacy.png` — *"Keep policies and serials offline."*
  4. `04-inventory-export.png` — *"One-click CSV exports and backups."*

### CPP 3: Privacy & Zero-Cloud Vault
- **Internal Name:** `Privacy — Local SQLite Vault, AES-256-GCM & Post-Quantum Sync`
- **PPID Slug:** `?ppid=privacy-vault`
- **Website Pair:** `https://curiodb.app/product/privacy-vault.html`
- **Target Search Ads / Campaign Keywords:** `offline database mac`, `local database mac`, `private database`, `encrypted organizer`, `local first app`, `sqlite mac`, `zero cloud sync`
- **Custom Promotional Text (`155 / 170` chars):**
  `Offline by default with zero cloud servers. Lock SQLite vaults with Touch ID, AES-256-GCM keys, and sync with iPhone & iPad via post-quantum QR encryption.`
- **Screenshot Sequence (`marketing/screenshots/cpp-privacy-vault/`):**
  1. `01-privacy-hero.png` — *"Local by default. Locked with Touch ID."*
  2. `02-privacy-workspace.png` — *"Everything stays on your Mac."*
  3. `03-privacy-charts.png` — *"22 field types, including AES-256 secrets."*
  4. `04-privacy-portability.png` — *"Portable CSV exports and encrypted backups."*

### CPP 4: Reading, Research & Personal Libraries
- **Internal Name:** `Libraries — Books, Vinyl, Camera ISBN & Everyday Collections`
- **PPID Slug:** `?ppid=collectors`
- **Website Pair:** `https://curiodb.app/product/collectors.html`
- **Target Search Ads / Campaign Keywords:** `book catalog mac`, `research organizer`, `vinyl collection app`, `movie database`, `media tracker`, `isbn catalog mac`
- **Custom Promotional Text (`162 / 170` chars):**
  `Catalog books, vinyl, cinema, and research across Mac, iPhone, and iPad. Scan ISBNs with your camera, auto-fill cover art, and own Pro once with no subscriptions.`
- **Screenshot Sequence (`marketing/screenshots/cpp-collectors/`):**
  1. `01-collectors-hero.png` — *"Every book, note, and library, organized."*
  2. `02-collectors-autofill.png` — *"Instant search across every collection."*
  3. `03-collectors-charts.png` — *"Gallery grids, tables, and visual stats."*
  4. `04-collectors-links.png` — *"Start from templates or build your own."*

### CPP 5: Mac + iPhone Post-Quantum Sync (New in `v2.6.0`)
- **Internal Name:** `Ecosystem — Mac, iPhone & iPad Signal-Inspired Post-Quantum QR Sync`
- **PPID Slug:** `?ppid=ios-sync`
- **Website Pair:** `https://curiodb.app/product/ios-sync.html`
- **Target Search Ads / Campaign Keywords:** `mac iphone database sync`, `encrypted local sync`, `offline database iphone mac`, `local wifi sync app`, `private organizer mac ios`
- **Custom Promotional Text (`163 / 170` chars):**
  `Pair Mac, iPhone, and iPad by scanning a QR code. Signal-inspired XWing post-quantum encryption, 60-digit Safety Numbers, local Wi-Fi P2P, and zero cloud accounts.`
- **Screenshot Sequence (Curated Order from `marketing/screenshots/default/`):**
  1. `07-qr-sync-ios.png` — *"Sync privately with iPhone & iPad."*
  2. `05-privacy-security.png` — *"Local by default. Locked with Touch ID."*
  3. `01-hero-workspace.png` — *"Everything you track, structured."*
  4. `02-formulas-relationships.png` — *"Connected records and live formulas."*

---

## 4. Universal In-App Purchase Setup (`com.curiodb.app.pro.lifetime`)

| IAP Field | Value | Validation |
|---|---|---|
| **Reference Name** | `Curio Pro - Lifetime` | Shared Universal Purchase across macOS, iOS & iPadOS |
| **Product ID** | `com.curiodb.app.pro.lifetime` | Matches `CurioProStore.lifetimeProductID` & `Curio.storekit` |
| **Type** | **Non-Consumable** (Universal) | Single purchase unlocks Mac, iPhone & iPad permanently |
| **Price Schedule** | **$12.99 USD** (auto-equalized globally across 175 storefronts) | Zero recurring charges |
| **Family Sharing** | **Turn ON** | Handled in `CurioProStore` (`transaction.ownershipType == .familyShared`) |
| **App Store Promotion** | **Enabled** (`marketing/screenshots/iap-curio-pro-1024x1024.png`) | Review shot: `marketing/screenshots/iap-review-curio-pro-2880x1800.png` |
| **Display Name (`en-US`)** | `Curio Pro - Lifetime` | `20 / 30` chars |
| **Description (`en-US`)** | `Unlimited documents on Mac, iPhone & iPad.` | `42 / 45` chars (strictly ≤ 45 limit) |

### App Review Notes (Paste into App Store Connect → macOS `v2.6.0` App Review Information)
```text
Curio 2.6 is a native local-first database and organizer for macOS (with Universal Purchase continuity for iPhone and iPad under bundle ID com.curiodb.app). No login, account, or backend server is required.

1. Testing Free Tier vs. Universal Curio Pro IAP (com.curiodb.app.pro.lifetime):
   - Starter collections load automatically on first launch so you can explore all 22 field types, AST formulas, Swift Charts, and linked documents right away.
   - Free Tier includes unlimited collections, up to 100 documents per collection, and every feature (including encrypted QR sync).
   - To test the StoreKit 2 In-App Purchase screen immediately without creating 100 documents: click the gear icon (Settings) in the top-left toolbar -> click "Curio Pro" -> click "Unlock Lifetime Pro — $12.99" (or "Restore Purchase"). One purchase unlocks Mac, iPhone, and iPad.

2. Offline Mode & Optional Online Catalog Auto-Fill:
   - Offline Mode is ON by default for privacy (0 outbound packets on launch).
   - Invoking Online Catalog Auto-Fill (Command-K -> Auto-Fill) prompts for explicit user consent before querying public HTTPS catalog APIs (OpenLibrary, Discogs, TMDB, iTunes, Wikipedia).

3. Touch ID Vaults & Signal-Inspired QR Sync (New in 2.6):
   - Touch ID, the 28-character Decryption Key, and the RAM-only Master Passphrase are completely optional in Settings -> Privacy & Security.
   - To inspect Optical QR Pairing & 60-Digit Safety Numbers: open Settings -> Privacy & Security -> Linked Devices & QR Sync -> click "Show Code" to generate a curio-pair://v1 QR payload (or paste a peer URI to test without a camera). Local Wi-Fi peer discovery (_curiosync._tcp) and optional user-selected Blind Mailbox folder sync require zero cloud accounts.
   - Local Diagnostics (Settings -> Privacy & Security -> Diagnostics) uses Apple MetricKit locally on device only; nothing is ever transmitted automatically.
```

---

## 5. Product Page Optimization (PPO) A/B Experiment Plan (`v2.6.0`)

Per Apple App Store Connect PPO guidelines (predefined primary metric, eligible traffic, minimum detectable effect, horizon, multiple-comparison adjustment, and stopping rule — no repeated p-value peeking):
- **Primary Metric:** Impression-to-Install Conversion Rate (`CVR`) on macOS App Store Search + Browse impressions.
- **Hypothesis:** Promoting cross-device continuity (*"Sync privately with iPhone & iPad."* — `07-qr-sync-ios.png`) or zero-cloud security (*"Local by default. Locked with Touch ID."* — `05-privacy-security.png`) into Frame 2 right after the 3-column workspace hero increases install CVR by `>= 8%` relative MDE compared to showing Formulas & Relationships second.
- **Variants (`33.3% / 33.3% / 33.3%` equal split):**
  - **Control (Default 7-Frame):** `01-hero-workspace` → `02-formulas-relationships` → `03-explorer-charts` → `04-templates-csv` → `05-privacy-security` → `06-shortcuts-automation` → `07-qr-sync-ios`.
  - **Treatment A (Ecosystem Continuity Second):** `01-hero-workspace` → `07-qr-sync-ios` → `02-formulas-relationships` → `03-explorer-charts` → `05-privacy-security` → `04-templates-csv` → `06-shortcuts-automation`.
  - **Treatment B (Zero-Cloud Privacy Second):** `01-hero-workspace` → `05-privacy-security` → `07-qr-sync-ios` → `02-formulas-relationships` → `03-explorer-charts` → `04-templates-csv` → `06-shortcuts-automation`.
- **Stopping Rule & Statistical Guardrails:** Fixed horizon of `14` full days (two complete weekly cycles) AND at least `1,500` impressions per arm before evaluation; `90%` family-wise confidence threshold with Holm-Bonferroni correction across the two treatments versus Control. Human review and explicit publication sign-off required before applying winning treatment to Default Page.
