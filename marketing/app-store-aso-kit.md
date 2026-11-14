# Curio — Mac App Store ASO, SEO & Custom Product Pages Kit (`v2.4.0`)

> **Platform:** macOS 15.0+ (Universal / Apple Silicon Native)  
> **Bundle ID:** `com.curiodb.app`  
> **Primary Category:** Productivity  
> **Secondary Category:** Business (or Utilities)  
> **Monetization:** Free Download (Unlimited collections, up to 100 documents/collection) + One-Time Non-Consumable IAP (`com.curiodb.app.pro.lifetime` — **$12.99**, Family Sharing enabled, zero subscriptions)  
> **Privacy Nutrition Label:** **Data Not Collected** (`NSPrivacyTracking = false`, Offline Mode ON by default, zero third-party SDKs)

---

## 1. Default App Store Product Page Metadata (Character & Byte Validated)

| App Store Connect Field | Value | Length / Limit |
|---|---|---|
| **App Name (Title)** | `Curio: Database & Organizer` | `27 / 30` chars |
| **Subtitle** | `Projects, Assets, Docs & Lists` | `30 / 30` chars |
| **Keywords (en-US)** | `collection,catalog,tracker,offline,sqlite,table,kanban,client,crm,csv,vault,sheet,gear,book,vinyl,db` | `100 / 100` UTF-8 bytes |
| **Bonus Secondary Locale (`es-MX` Keywords)** | `spreadsheet,inventory,vendor,contract,serial,warranty,library,media,album,movie,research,note,local` | `99 / 100` UTF-8 bytes |
| **Promotional Text** | `Structure client projects, equipment, vendors, contracts, and personal libraries in a fast, 100% local Mac database. Free up to 100 records per collection.` | `155 / 170` chars |
| **Marketing URL** | `https://curiodb.app` | Valid HTTPS |
| **Support URL** | `https://curiodb.app/docs/` | Valid HTTPS |
| **Privacy Policy URL** | `https://curiodb.app/privacy.html` | Valid HTTPS |
| **Copyright** | `2026 Curio` | Valid |

### Keyword Architecture Notes
- **Zero Duplication Rule:** Apple indexes Title + Subtitle + Keywords together. Words already in the Title (`curio`, `database`, `organizer`) and Subtitle (`projects`, `assets`, `docs`, `lists`) are **omitted** from the 100-byte Keywords field so every byte earns net-new search combinations (`collection` moves cleanly into Keywords while `Organizer` anchors the Title for broader business + everyday search intent).
- **Guideline 2.3.7 Trademark Safety:** Third-party competitor app names are excluded from the Keywords field to prevent App Review metadata rejection.
- **Singular Tokenization:** Singular nouns (`collection`, `client`, `sheet`, `table`, `gear`, `book`, `vault`) match both singular and plural English App Store queries automatically.
- **US Storefront Double-Indexing (`es-MX`):** Adding `Spanish (Mexico)` localization in App Store Connect indexes a **second** 100-byte Keywords field across the U.S. App Store (`spreadsheet,inventory,vendor,contract,serial,warranty,...`), nearly doubling your indexed keyword capacity to ~200 bytes.
- **High-Intent Combinatorial Coverage:** Combines into `client database`, `project tracker`, `asset organizer`, `offline crm`, `csv database`, `local spreadsheet`, `sqlite database`, `equipment inventory`, `vendor tracker`, `kanban organizer`, `private vault`, and `collection catalog`.

### Default Product Page Screenshot Sequence (`marketing/screenshots/default/` — `2880 × 1800` Opaque RGB)
1. `01-hero-workspace.png` — *"Everything you track, structured."* (3-column workspace with Client Projects, nested Clients & Contacts, summary rollups, and live formula inspector)
2. `02-formulas-relationships.png` — *"Connected records and live formulas."* (Relational backlinks & contract value rollups across Clients & Contacts)
3. `03-explorer-charts.png` — *"Tables, boards, and visual insights."* (Explorer modal with native Swift Charts comparing Equipment & Assets replacement value)
4. `04-templates-csv.png` — *"Start from templates or import CSV."* (New Collection template gallery + 1-click CSV/TSV import)
5. `05-privacy-security.png` — *"Local by default. Locked with Touch ID."* (Privacy & Security settings showing Offline Mode ON, AES-256 auto-lock, and Touch ID Protected Collections)
6. `06-shortcuts-automation.png` — *"Automate with Shortcuts and spreadsheets."* (12 Siri & Apple Shortcuts actions + spreadsheet upsert sync over Software & Vendors)

---

## 2. Full App Store Description (`3,678 / 4,000` characters)

```text
Curio is a fast, native Mac database and structured workspace for organizing everything you run and keep. Track client projects, contacts, studio equipment, software vendors, contracts, warranties, research notes, and personal libraries in one calm, focused app — stored 100% locally on your Mac with zero accounts, zero cloud lock-in, and zero subscriptions.

Whether you are managing active client deliverables and budgets, logging hardware serial numbers and replacement values, or organizing everyday home warranties and reading notes, Curio feels immediate from the first click and scales to tens of thousands of records in milliseconds.

BUILT FOR STRUCTURED WORK & EVERYDAY CLARITY

• Instant Native Speed: Engineered in Swift 6 on a normalized SQLite3 + FTS5 full-text search engine. Launch instantly, resize columns smoothly, and search across every collection in under a millisecond.
• 22 Structured Field Types: Text, Long Text, Integer, Decimal, Currency, Checkbox, Star Rating, Date, Duration, Select, Multi-Select Tags, URL, Email, Phone, Color, Cover Image, Encrypted Secret (AES-256-GCM), Document Link, Multi-Document Links, Automatic Backlinks, Live Formula, and Summary Rollup.
• Connected Records & Live Formulas: Link Projects to Clients, Equipment to Team Members, or Notes to Sources. Pull values across linked records with REF() and {Link.Field} expressions, view automatic two-way backlinks, and pin live Sum, Average, Median, Min, Max, or Count totals to any collection.
• Four Perspectives in One Click: Work in Curio's focused 3-Column workspace, or open Explorer to sort multi-column Tables, organize status across Kanban Boards, browse visual Galleries, and compare metrics in native Swift Charts.
• Templates, Spreadsheets & Auto-Fill: Start from ready-made templates or import any CSV/TSV spreadsheet with automatic field detection. Round-trip rows cleanly with Apple Numbers, Microsoft Excel, and Google Sheets (Command-Shift-C / Option-Command-V), or optionally auto-fill books and media from OpenLibrary, iTunes, MusicBrainz, Wikipedia, Discogs, TMDB, and Google Books.

PRIVATE & OFFLINE BY DEFAULT

• Zero Cloud Servers: Curio requires no login, runs no external servers, and includes zero analytics or tracking SDKs. Offline Mode is enabled by default, blocking all outbound network connections unless you choose to use Online Catalog Auto-Fill.
• Touch ID & AES-256-GCM Encryption: Lock sensitive collections behind Touch ID or your passphrase so records and attachments are encrypted at rest on disk, and protect individual credentials with Keychain-backed Secret fields.
• Complete Data Ownership: Export CSV, TSV, Markdown tables, portable JSON archives, or password-encrypted .curioarchive backups anytime.

NATIVE MAC AUTOMATION

• Siri & Apple Shortcuts: Automate workflows with 12 built-in Shortcuts actions — Add Document, Update Document, Find Documents, Get Field or Formula JSON, Calculate Collection Summary, Sync Spreadsheet, and more.
• Universal Deep Links: Reference any record by its stable Short ID or capture new items from Apple Notes, Reminders, Raycast, or Obsidian with curio:// URLs.

SIMPLE ONE-TIME PRICING

• Curio Free ($0 forever): Create unlimited collections and sub-collections with up to 100 documents per collection — every field type, formula, chart, Touch ID lock, and Shortcut is included.
• Curio Pro ($12.99 once): Unlock unlimited documents in every collection permanently with a single one-time purchase, including Apple Family Sharing across your Macs.

Privacy Policy: https://curiodb.app/privacy.html
Terms of Use: https://curiodb.app/terms.html
Documentation & Guides: https://curiodb.app/docs/
```

### What's New Text (For Updates After Initial Release — `474 / 4,000` characters)
> *Note: On your very first submission to App Store Connect, Apple hides the "What's New" field and only shows the main Description above. Save this block for your first post-launch update.*
```text
• Curio Pro - Lifetime ($12.99 once): Enjoy unlimited collections with up to 100 documents per collection free forever, or unlock unlimited records everywhere with a single one-time purchase (Family Sharing included).
• Unified Settings & Spreadsheets Hub: Streamlined CSV, TSV, Markdown, JSON, and encrypted .curioarchive backup workflows.
• 12 Siri & Apple Shortcuts Actions: Pre-built starter actions for spreadsheet sync, live formula queries, and quick record capture.
```

---

## 3. Custom Product Pages (CPPs) Strategy — 4 Specialized Storefronts

Apple App Store Connect allows up to **35 Custom Product Pages**, each with a dedicated shareable `?ppid=` URL, custom **Promotional Text**, custom **Screenshot Set/Order**, and matching website landing page for cohesive Apple Search Ads, social, and newsletter campaigns.

### CPP 1: Power Users, Teams & Client Workflows
- **Internal Name:** `Power Users — Formulas, Shortcuts & Schema`
- **Website Pair:** `https://curiodb.app/product/automation-power.html`
- **Target Search Ads / Campaign Keywords:** `relational database mac`, `client database mac`, `apple shortcuts database`, `spreadsheet database`, `project tracker mac`
- **Custom Promotional Text (`167 / 170` chars):**
  `22 field types, live AST formulas, relational backlinks, Swift Charts, 12 Siri Shortcuts, curio:// deep links, and two-way spreadsheet upsert sync for power workflows.`
- **Screenshot Sequence (`marketing/screenshots/cpp-automation-power/`):**
  1. `01-power-hero.png` — *"Connected records and live formulas."*
  2. `02-power-shortcuts.png` — *"Automate with Apple Shortcuts."*
  3. `03-power-charts.png` — *"Multi-column tables, boards, and charts."*
  4. `04-power-autofill.png` — *"22 field types, formulas, and rollups."*

### CPP 2: Equipment, Studio Gear & Asset Tracking
- **Internal Name:** `Inventory — Studio Equipment, Warranties & Home Assets`
- **Website Pair:** `https://curiodb.app/product/inventory-assets.html`
- **Target Search Ads / Campaign Keywords:** `asset tracker mac`, `gear tracker`, `warranty tracker`, `serial number log`, `studio asset database`, `home inventory mac`
- **Custom Promotional Text (`167 / 170` chars):**
  `Track workstations, studio gear, warranties, receipts, and serial numbers on your Mac. Instant replacement value rollups, formulas, and 1-click CSV spreadsheet export.`
- **Screenshot Sequence (`marketing/screenshots/cpp-inventory-assets/`):**
  1. `01-inventory-hero.png` — *"Track equipment, serials, and value."*
  2. `02-inventory-charts.png` — *"Instant asset and category breakdowns."*
  3. `03-inventory-privacy.png` — *"Keep policies and serials offline."*
  4. `04-inventory-export.png` — *"One-click CSV exports and backups."*

### CPP 3: Privacy & Zero-Cloud Vault
- **Internal Name:** `Privacy — Local SQLite Vault & Encrypted Secrets`
- **Website Pair:** `https://curiodb.app/product/privacy-vault.html`
- **Target Search Ads / Campaign Keywords:** `offline database mac`, `local database mac`, `private database`, `encrypted organizer`, `local first app`, `sqlite mac`
- **Custom Promotional Text (`163 / 170` chars):**
  `Your database belongs on your Mac, not a cloud server. 100% local SQLite storage, Touch ID collection locks, AES-256 secret fields, and zero telemetry or accounts.`
- **Screenshot Sequence (`marketing/screenshots/cpp-privacy-vault/`):**
  1. `01-privacy-hero.png` — *"Local by default. Locked with Touch ID."*
  2. `02-privacy-workspace.png` — *"Everything stays on your Mac."*
  3. `03-privacy-charts.png` — *"22 field types, including AES-256 secrets."*
  4. `04-privacy-portability.png` — *"Portable CSV exports and encrypted backups."*

### CPP 4: Reading, Research & Personal Libraries
- **Internal Name:** `Libraries — Books, Research Notes & Everyday Collections`
- **Website Pair:** `https://curiodb.app/product/collectors.html`
- **Target Search Ads / Campaign Keywords:** `book catalog mac`, `research organizer`, `vinyl collection app`, `movie database`, `media tracker`
- **Custom Promotional Text (`159 / 170` chars):**
  `Organize books, research notes, vinyl, and personal libraries on your Mac. Instant search, optional catalog auto-fill, cover galleries, and zero subscriptions.`
- **Screenshot Sequence (`marketing/screenshots/cpp-collectors/`):**
  1. `01-collectors-hero.png` — *"Every book, note, and library, organized."*
  2. `02-collectors-autofill.png` — *"Instant search across every collection."*
  3. `03-collectors-charts.png` — *"Gallery grids, tables, and visual stats."*
  4. `04-collectors-links.png` — *"Start from templates or build your own."*

---

## 4. In-App Purchase App Store Connect Setup (`com.curiodb.app.pro.lifetime`)

| IAP Field | Value | Validation |
|---|---|---|
| **Reference Name** | `Curio Pro - Lifetime` | Internal identifier |
| **Product ID** | `com.curiodb.app.pro.lifetime` | Matches `CurioProStore.lifetimeProductID` & `Curio.storekit` |
| **Type** | **Non-Consumable** | One-time permanent unlock |
| **Price Schedule** | **$12.99 USD** (auto-equalized globally across 175 storefronts) | Zero recurring charges |
| **Family Sharing** | **Turn ON** | Handled in `CurioProStore` (`transaction.ownershipType == .familyShared`) |
| **App Store Promotion** | **Enabled** (`iap-curio-pro-1024x1024.png`) | Supported via `PurchaseIntent.intents` listener in `CurioProStore` |
| **Display Name (en-US)** | `Curio Pro - Lifetime` | `20 / 30` chars |
| **Description (en-US)** | `Unlimited documents in every collection.` | `40 / 45` chars (strictly ≤ 45 limit) |

### App Review Notes (Paste into App Store Connect → App Review Information)
```text
Curio is a native local-first database and organizer for macOS. No login or account is required.

Testing Free Tier vs. Curio Pro In-App Purchase (com.curiodb.app.pro.lifetime):
1. Launch Curio — starter collections are created automatically on first launch so you can explore fields, formulas, charts, and linked documents right away.
2. Free Tier includes unlimited collections and up to 100 documents per collection.
3. To view and test the StoreKit 2 In-App Purchase screen immediately without creating 100 documents: click the gear icon (Settings) in the top-left toolbar -> click "Curio Pro", then click "Unlock Lifetime Pro — $12.99" (or "Restore Purchase").
4. Touch ID is optional and used only if a user chooses to lock a private collection locally on their Mac.
5. Offline Mode is enabled by default for privacy; Online Catalog Auto-Fill (Command-K -> Auto-Fill) queries public catalog APIs over HTTPS only after explicit user consent.
```

---

## 5. Product Page Optimization (PPO) A/B Experiment Plan

Per Apple App Store Connect PPO requirements:
- **Primary Metric:** Impression-to-Install Conversion Rate (`CVR`) on macOS App Store Search traffic.
- **Hypothesis:** Surfacing *"Local by default. Locked with Touch ID."* (`05-privacy-security.png`) in Frame 2 right after the 3-column workspace hero lifts install conversion among business and privacy-conscious Mac searchers compared to showing Formulas & Relationships second.
- **Variants:**
  - **Control (Default):** `01-hero-workspace` → `02-formulas-relationships` → `03-explorer-charts` → `04-templates-csv` → `05-privacy-security` → `06-shortcuts-automation`.
  - **Treatment A:** `01-hero-workspace` → `05-privacy-security` → `02-formulas-relationships` → `03-explorer-charts` → `04-templates-csv` → `06-shortcuts-automation`.
- **Stopping Rule & Parameters:** 50% / 50% split, `90%` confidence threshold, minimum `14` full days (two weekly cycles) and at least `1,000` impressions per arm before concluding.
