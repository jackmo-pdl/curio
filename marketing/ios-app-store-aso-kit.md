# Curio — iOS & iPadOS App Store ASO, Description & Custom Product Pages Kit (`v2.9.2`, Build `40`)

> **Release:** `v2.9.2` (Build `40` — Mac, iPhone, and iPad Universal Purchase)  
> **Platforms:** iOS 18.0+ & iPadOS 18.0+ (`TARGETED_DEVICE_FAMILY = "1,2"`, styled natively in Liquid Glass: five-slot iPhone layout `Home / Collections / Notes / Barcodes + detached Search` + spacious three-column iPad workspace, paired with Mac)  
> **Bundle ID:** `com.curiodb.app` (`https://apps.apple.com/app/curio/id6834726486`)  
> **Primary Category:** Productivity  
> **Secondary Category:** Business (or Utilities)  
> **Monetization:** **Curio Free** (`$0` forever — unlimited collections and notebooks, up to 100 items per collection, every feature unlocked) + **Curio Pro** (`com.curiodb.app.pro.lifetime` — **$12.99 USD one-time** Universal Purchase across Mac, iPhone, and iPad with Apple Family Sharing, zero subscriptions)  
> **Privacy Nutrition Label:** **Data Not Collected** (`NSPrivacyTracking = false`, boots air-gapped with `0` pre-consent outbound packets, zero third-party analytics or crash SDKs)

---

## 1. Default iOS & iPadOS Product Page Metadata (Character & Byte Validated)

| App Store Connect Field | Value | Length / Limit |
|---|---|---|
| **App Name (Title)** | `Curio: Database & Organizer` | `27 / 30` chars |
| **Subtitle (Universal)** | `Inventory, Notes, Maps & Sync` | `29 / 30` chars |
| **Keywords (`en-US`)** | `offline,private,vault,collection,tracker,home,barcode,scanner,pdf,ocr,calendar,chart,formula,project` | `100 / 100` UTF-8 bytes |
| **Bonus Secondary Locale (`es-MX` Keywords)** | `list,catalog,table,board,receipt,storage,box,label,qr,subscription,warranty,book,isbn,widget,csv,ai` | `99 / 100` UTF-8 bytes |
| **Promotional Text** | `Organize items, PDFs & block notes locally on Mac, iPhone, and iPad. On-device AI schemas & receipt scan, Calendar alerts, QR box labels & auto-encrypted sync. Free!` | `165 / 170` chars |
| **Marketing URL** | `https://curiodb.app` | Valid HTTPS |
| **Support URL** | `https://curiodb.app/docs/` | Valid HTTPS |
| **Privacy Policy URL** | `https://curiodb.app/privacy.html` | Valid HTTPS |
| **Copyright** | `2026 Curio` | Valid |

### Mobile Keyword Architecture Notes
- **Everyday Mobile Search Intent:** `en-US` leads with high-volume mobile queries across all English storefronts (`offline`, `private`, `vault`, `collection`, `tracker`, `home`, `barcode`, `scanner`, `pdf`, `ocr`, `calendar`, `chart`, `formula`, `project`), while `es-MX` adds a second 99-byte U.S. storefront index covering lists, views, receipts, storage bins, QR labels, warranties, books, widgets, CSVs, and on-device AI (`list`, `catalog`, `table`, `board`, `receipt`, `storage`, `box`, `label`, `qr`, `subscription`, `warranty`, `book`, `isbn`, `widget`, `csv`, `ai`).
- **Strict Zero-Duplication Hygiene:** Neither `en-US` (`100 / 100` bytes) nor `es-MX` (`99 / 100` bytes) repeats any word or singular/plural stem from the shared Universal Title (`curio`, `database`, `organizer`) or Subtitle (`inventory`, `notes`, `maps`, `sync`), and the two locales share zero overlapping tokens (`199` net-new UTF-8 bytes across `30` distinct stems).
- **Guideline 2.3.7 Trademark Compliance:** Zero competitor app names or third-party trademarks appear in any metadata field.

### 7-Slide Screenshot Sets & Creative Assets (`AppStoreConnectScreenshots/` — Opaque RGB, Zero Watch Sets)

#### A. iPhone 18 Pro Max 6.9" Display (`AppStoreConnectScreenshots/iOS-iPhone-6.9/`, `1320 × 2868`)

| Slide | Filename | Story & Feature Focus |
|---|---|---|
| **1** | `01_Organize_Everything_Locally.png` | *"Organize Everything. Own It Locally."* — Five-slot Liquid Glass iPhone navigation (`Home`, `Collections`, `Notes`, `Barcodes` + detached `Search`) with `Workspace Home`, `Home & Gear`, `Receipts`, `Projects`, and `Private Vault` |
| **2** | `02_Block_Notes_And_Live_Embeds.png` | *"Notes Meet Your Database."* — Block-based Note with `/` Slash menu, interactive checklists, live `[[card:...]]` item preview card, and embedded `[[view:...]]` filtered collection table |
| **3** | `03_Receipt_PDF_And_Barcode_Scan.png` | *"Scan Receipts, PDFs & Barcodes Offline."* — Multi-page document/receipt camera scan with offline Vision OCR + `Barcode Studio` auto-filling fields in under 2 ms |
| **4** | `04_Views_Calendar_And_Alerts.png` | *"8 Inline Views, Calendar Alerts & Formulas."* — `Calendar & Timeline` warranty/renewal view with Apple Reminders handoff, `Apple Maps` pins, `Kanban Board`, and live Swift `Charts` |
| **5** | `05_OnDevice_AI_Schema_Studio.png` | *"Describe It. Curio Builds It On-Device."* — On-device AI turning plain English into typed fields, formulas, and expiry alerts with zero cloud uploads |
| **6** | `06_Storage_Bins_And_QR_Labels.png` | *"Track Every Box. Print QR Labels."* — `Room → Shelf → Box → Item` spatial storage, 1-tap *Lent To / Due Back* check-out, and Avery/A4 QR sticker sheet AirPrint preview |
| **7** | `07_Auto_Sync_And_FaceID_Vault.png` | *"Auto-Encrypted Sync. Zero Subscriptions."* — Zero-QR Same-Apple-ID Encrypted iCloud Sync across Mac, iPhone, and iPad + Face ID lock + `$12.99 once` callout |

#### B. iPad Pro 13" Display (`AppStoreConnectScreenshots/iPadOS-iPad-13/`, `2752 × 2064`)

| Slide | Filename | Story & Feature Focus |
|---|---|---|
| **1** | `01_Three_Column_Workspace.png` | *"Organize Everything. Own It Locally."* — Spacious three-column Liquid Glass iPad workspace with `Workspace Home`, `Pinned items`, Bento summaries, and in-place editing |
| **2** | `02_Block_Notes_And_Live_Embeds.png` | *"Notes Meet Your Database."* — Split-view block-based Note with `/` menu, interactive checklists, toggles, live `[[card:...]]` previews, and embedded `[[view:...]]` tables |
| **3** | `03_Receipt_PDF_And_Barcode_Scan.png` | *"27 Field Types, PDF OCR & Barcode Studio."* — `File / PDF` attachments with offline OCR search, `Barcode Studio` camera capture, repeating `Group` fields, and conditional visibility |
| **4** | `04_Views_Calendar_And_Alerts.png` | *"8 Inline Views, Calendar Alerts & 62 Formulas."* — Inline `List`, `Gallery`, `Map` (Apple Maps), `Table`, `Board`, `Calendar & Timeline`, `Inline Dashboard`, and Swift `Charts` |
| **5** | `05_OnDevice_AI_Schema_Studio.png` | *"Describe It. Curio Builds It On-Device."* — On-device AI schema generation, formula assistant, and receipt extraction with zero cloud servers |
| **6** | `06_Storage_Bins_And_QR_Labels.png` | *"Track Every Box. Print QR Labels."* — `Room → Shelf → Box → Item` spatial storage, 1-tap lending tracker, and multi-up Avery/A4 QR box sticker sheet export |
| **7** | `07_Auto_Sync_And_FaceID_Vault.png` | *"Auto-Encrypted Sync. Zero Subscriptions."* — Automatic Zero-QR Encrypted iCloud Sync across Mac, iPhone, and iPad + Face ID/Touch ID vaults + `$12.99 once` |

#### C. App Store Creative Assets (`AppStoreConnectScreenshots/Creative-Assets/`)

| Placement | Aspect & Canvas | Art Safe Area | Asset Filenames |
|---|---|---|---|
| **Product Page Header** | `21:9` (`3840 × 1646`) | `1646 × 661` | `iOS_Product_Page_Header_3840x1646.png`, `iOS_Product_Page_Header_Poster_3840x1646.png`, `iOS_Product_Page_Header_3840x1646_60fps.mp4` / `.mov` |
| **Search Results** | `3:2` (`3840 × 2560`) | `2168 × 1030` | `iOS_Search_Results_3840x2560.png`, `iOS_Search_Results_Poster_3840x2560.png`, `iOS_Search_Results_3840x2560_60fps.mp4` / `.mov` |

---

## 2. Full iOS & iPadOS App Store Description (`3,812 / 4,000` characters · `3,862` UTF-8 bytes)

```text
Curio gives everyday people, collectors, and small businesses one fast, private workspace on Mac, iPhone, and iPad to organize collections, notes, PDFs, barcodes, and physical storage—100% locally with zero accounts and zero subscriptions.

Built natively in Liquid Glass on local SQLite with instant full-text search, Curio replaces scattered notes, fragile spreadsheets, and monthly cloud apps so your items and numbers stay completely yours.

ONE NATIVE WORKSPACE & INLINE VIEWS
• Track home gear, warranties, receipts, collectibles, saved places, recurring bills, projects, or small-business stock and orders.
• Fast five-slot iPhone navigation (Home, Collections, Notes, Barcodes, plus detached Search) and a spacious three-column workspace on iPad and Mac.
• Switch any collection inline between List, Gallery, Apple Map, sortable and groupable Table, Kanban Board, Calendar & Timeline, Inline Dashboard, and live Swift Charts.

27 FIELD TYPES, PDF OCR & 62 FORMULA FUNCTIONS
• Structure collections with 27 field types—including File / PDF with offline Vision OCR search, Barcode / QR Code, rich-text Long Text, Address / Map, Currency, Code Block, Encrypted Password, repeating Group fields, relational links, Summary rollups, and Formulas—plus conditional visibility.
• Scan multi-page receipts, manuals, and warranties into PDF fields and search every word offline.
• Compute profit margins, insured totals, budgets, and renewal dates with 62 built-in formula functions.

BLOCK-BASED NOTES & LIVE DATABASE EMBEDS
• Write in Quick Notes and Notebooks with a "/" Slash block editor (18 commands: headings, checklists, collapsible toggles, callouts, quotes, code blocks, dividers, and barcodes).
• Embed live item preview cards and filtered collection tables inside notes, link items two-way with [[Document]] mentions, attach Linked Notes beneath any item, and turn highlighted note text into a structured item in one tap.

ON-DEVICE AI & RECEIPT SCANNING
• Describe a collection in plain English to generate typed fields, picklists, formulas, and date alerts automatically—100% on-device with zero cloud uploads.
• Draft validated formulas from plain English, or snap a receipt, document, or shelf to auto-fill titles, totals, dates, and barcodes.

STORAGE BINS, LENDING, CALENDAR & BARCODE STUDIO
• Map physical storage (Room > Shelf > Box > Item), track loaned items with Due Back alerts and history logs, and print Avery or A4 QR box sticker sheets via AirPrint or PDF.
• Track warranties, renewals, and due dates in Calendar & Timeline view with local notifications, 1-tap Apple Reminders handoff, and .ics export.
• Scan 24 barcode formats in Barcode Studio, decode 20 standards offline, batch-generate 14 ISO formats, and auto-fill in under 2 ms with Offline Catalog Packs.

AUTOMATIC ZERO-QR ENCRYPTED SYNC & PRIVATE VAULTS
• Boots air-gapped with zero tracking (Data Not Collected) and strips GPS/EXIF metadata from imported photos.
• Stay strictly offline or enable automatic Zero-QR Encrypted iCloud Sync across your Apple Account with post-quantum end-to-end encryption—plus QR pairing for Local Wi-Fi sync or Blind Mailbox Folders.
• Lock the full app or specific collections with Face ID and Touch ID (AES-256-GCM) and save encrypted .curioarchive backups.

WIDGETS, SHORTCUTS & OPEN FORMATS
• Pin 7 interactive widgets and 6 Control Center controls, clip pages or notes via Save to Curio, automate with 53 Apple Shortcuts actions, and import/export CSV, TSV, Markdown, JSON, Apple Numbers, Excel, and Notion ZIP workspaces.

SIMPLE ONE-TIME OWNERSHIP
• Curio Free ($0 forever): unlimited collections and notebooks, up to 100 items per collection, every feature unlocked.
• Curio Pro ($12.99 one-time): Universal Purchase across Mac, iPhone, and iPad with Family Sharing—zero subscriptions.
```

---

## 3. iOS Custom Product Pages (CPPs) Strategy — 4 Mobile Storefronts

Each iOS Custom Product Page pairs 1-to-1 with a live use-case page on `https://curiodb.app` and uses standardized vocabulary (`items`, `Pinned items`, `27 field types`, `62 built-in formula functions`, `53 Apple Shortcuts actions`, `Mac, iPhone, and iPad`).

### CPP 1: Auto-Encrypted Mac Sync, Formulas & Shortcuts
- **Internal Name:** `iOS CPP 1 — Auto-Encrypted Mac Sync, Block Notes & 62 Formulas`
- **PPID Slug:** `?ppid=ios-research-and-projects`
- **Website Pair:** `https://curiodb.app/for/research-and-projects.html`
- **Target Keywords:** `mac sync database`, `project organizer ipad`, `offline database sync`, `private project tracker`, `spreadsheet organizer`
- **Custom Promotional Text (`158 / 170` chars):**
  `Auto-encrypted Zero-QR sync across Mac, iPhone, and iPad. 27 field types, PDF OCR, block notes with live embeds, 62 formula functions, and 53 Apple Shortcuts.`
- **Recommended Frame Lead (`iOS-iPhone-6.9/` & `iPadOS-iPad-13/`):**
  `07_Auto_Sync_And_FaceID_Vault.png` → `02_Block_Notes_And_Live_Embeds.png` → `04_Views_Calendar_And_Alerts.png`

### CPP 2: Home Storage, Avery QR Box Labels & Receipt OCR
- **Internal Name:** `iOS CPP 2 — Home Storage Bins, QR Box Labels, Receipt OCR & Lending`
- **PPID Slug:** `?ppid=ios-home-inventory`
- **Website Pair:** `https://curiodb.app/for/home-inventory.html`
- **Target Keywords:** `home inventory iphone`, `storage box qr label app`, `receipt scanner ocr offline`, `warranty tracker app`, `barcode inventory scanner`, `small business inventory app`
- **Custom Promotional Text (`157 / 170` chars):**
  `Map Room > Shelf > Box > Item storage, scan receipts & barcodes offline, track loaned items with Due Back alerts, and print Avery QR box labels via AirPrint.`
- **Recommended Frame Lead (`iOS-iPhone-6.9/` & `iPadOS-iPad-13/`):**
  `06_Storage_Bins_And_QR_Labels.png` → `03_Receipt_PDF_And_Barcode_Scan.png` → `01_Organize_Everything_Locally.png` / `01_Three_Column_Workspace.png`

### CPP 3: Calendar Alerts, Renewals & Face ID Private Vault
- **Internal Name:** `iOS CPP 3 — Offline Mode, Calendar Alerts, Face ID Vaults & Bills`
- **PPID Slug:** `?ppid=ios-subscriptions-and-vaults`
- **Website Pair:** `https://curiodb.app/security.html` & `https://curiodb.app/for/subscriptions-and-vaults.html`
- **Target Keywords:** `offline vault iphone`, `private organizer app`, `face id vault`, `subscription tracker offline`, `bill renewal tracker`, `warranty expiry reminder`
- **Custom Promotional Text (`154 / 170` chars):**
  `Starts air-gapped with zero data collection. Track bills with Calendar & Reminder alerts, lock vaults with Face ID, and sync privately without an account.`
- **Recommended Frame Lead (`iOS-iPhone-6.9/` & `iPadOS-iPad-13/`):**
  `07_Auto_Sync_And_FaceID_Vault.png` → `04_Views_Calendar_And_Alerts.png` → `03_Receipt_PDF_And_Barcode_Scan.png`

### CPP 4: Block Notes, Live Database Embeds & On-Device AI
- **Internal Name:** `iOS CPP 4 — Block Notes, Live Collection Embeds & On-Device AI`
- **PPID Slug:** `?ppid=ios-notes-and-database`
- **Website Pair:** `https://curiodb.app/for/vinyl-and-books.html`
- **Target Keywords:** `offline notes database`, `block notes iphone`, `markdown notes database`, `on device ai organizer`, `personal collection app`
- **Custom Promotional Text (`151 / 170` chars):**
  `Write block-based Notes with / commands, embed live item cards and filtered tables, scan receipts with on-device AI, and own Curio Pro for $12.99 once.`
- **Recommended Frame Lead (`iOS-iPhone-6.9/` & `iPadOS-iPad-13/`):**
  `02_Block_Notes_And_Live_Embeds.png` → `05_OnDevice_AI_Schema_Studio.png` → `03_Receipt_PDF_And_Barcode_Scan.png`

---

## 4. Universal Purchase In-App Purchase Table (`com.curiodb.app.pro.lifetime`)

| IAP Field | Value | Validation |
|---|---|---|
| **Reference Name** | `Curio Pro - Lifetime` | Shared Universal Purchase under `com.curiodb.app` |
| **Product ID** | `com.curiodb.app.pro.lifetime` | Identical across iOS, iPadOS, and macOS (`CurioProStore`) |
| **Type** | **Non-Consumable** (Universal) | Buy once on Mac, iPhone, or iPad — unlocks Mac, iPhone, and iPad |
| **Price Schedule** | **$12.99 USD** (auto-equalized across 175 storefronts) | One-time payment, zero subscriptions |
| **Family Sharing** | **Turn ON** | Supported via `transaction.ownershipType == .familyShared` |
| **Display Name (`en-US`)** | `Curio Pro - Lifetime` | `20 / 30` chars |
| **Description (`en-US`)** | `Unlimited items on Mac, iPhone, and iPad.` | `41 / 45` chars (strictly ≤ 45 limit) |

### iOS & iPadOS App Review Notes (Paste into App Store Connect → iOS App Review Information)
```text
Curio is a local-first personal database, block notes workspace, and inventory organizer across Mac, iPhone, and iPad (Universal Purchase under com.curiodb.app). No account, login, or external server is required.

1. Testing Curio Free vs. Curio Pro Universal IAP (com.curiodb.app.pro.lifetime):
   - A Getting Started guide collection loads automatically on first launch so you can explore all 27 field types (including File / PDF with offline Vision OCR and camera document scanning), block-based Notes & Notebooks with live [[card]] and [[view]] embeds, unified Linked Notes, Barcode Studio, On-Device AI schema & receipt tools, Spatial Storage & Avery QR labels, Calendar & Timeline view with expiry alerts, Inline Dashboard, and 62 built-in formula functions right away.
   - Curio Free includes unlimited collections and notebooks and up to 100 items per collection with every feature unlocked.
   - To test the StoreKit 2 In-App Purchase screen: tap the Settings gear icon in the Home top bar (or open Settings in the iPad sidebar) -> tap "Curio Pro" -> tap "Unlock Lifetime Pro — $12.99" (or "Restore Purchase").

2. Testing Camera Receipt/PDF Scan, Barcode Auto-Fill & Offline Catalog Packs (Including Simulator Fallback):
   - Curio boots air-gapped with zero pre-consent outbound connections. Built-in Offline Catalog Packs provide sub-2 ms local catalog lookup even while Offline Mode stays ON; querying online HTTPS catalog APIs prompts for explicit user consent first.
   - Open the "Barcodes" tab (or tap "+" -> "Scan Barcode") to test Barcode Studio. Beneath the live camera card, you can also enter "9780441172719" (Dune) in the manual ISBN/query field without needing a physical barcode.

3. Testing Automatic Zero-QR Encrypted Sync & Local Network Peer Sync (Bonjour _curiosync._tcp):
   - On first launch, the Welcome sheet lets the user choose "Encrypted Sync & Clips" (enabling automatic Zero-QR Same-Apple-ID Encrypted iCloud Sync) or "Strict Offline Air-Gap".
   - Open Sync from the Home top bar (or iPad sidebar) to view Same-Apple-ID Encrypted iCloud Sync, or generate/scan a QR pairing code (with manual URI paste fallback) for Local Wi-Fi & Hotspot Peer Sync (_curiosync._tcp via Network.framework) or Blind Mailbox Folder sync.

4. Face ID, Reminders, Notifications, Share Sheet, Widgets & Local Diagnostics:
   - Full-App Face ID / Touch ID Lock, per-collection AES-256-GCM locks, local Date expiry notifications (UNUserNotificationCenter), and Apple Reminders handoff (EventKit) are optional and user-initiated. Share Sheet captures and the 7 Home Screen / Lock Screen widgets + 6 Control Center controls store data locally inside the App Group container and redact locked collections automatically. Zero telemetry is ever transmitted.
```

---

## 5. iOS Product Page Optimization (PPO) A/B Experiment Plan (`v2.9.2`, Build `40`)

- **Primary Metric:** Impression-to-Install Conversion Rate (`CVR`) on iOS & iPadOS App Store Search traffic.
- **Hypothesis:** Mobile searchers arriving on everyday queries like `home inventory`, `receipt scanner`, `block notes`, and `private vault` convert at a higher rate (`>= 10%` relative MDE) when Slide 2 highlights offline Receipt/PDF OCR + Barcode scanning (`03_Receipt_PDF_And_Barcode_Scan.png`) or Storage Bins + Printable QR Box Labels (`06_Storage_Bins_And_QR_Labels.png`).
- **Variants (`33.3% / 33.3% / 33.3%` equal split across iPhone 6.9" & iPad 13" 7-slide sets):**
  - **Control:** Default 7-slide sequence (`01` through `07`, leading with Block Notes + Live Embeds in Slide 2).
  - **Treatment A (Receipt/PDF OCR & Barcode Scan Second):** `01` → `03` → `02` → `04` → `05` → `06` → `07`.
  - **Treatment B (Storage Bins & Printable QR Labels Second):** `01` → `06` → `03` → `02` → `04` → `05` → `07`.
- **Stopping Rule:** Run for a fixed minimum horizon of `14` full days AND `>= 2,000` impressions per arm; evaluate at `90%` family-wise confidence using Holm-Bonferroni correction before human review and promotion.
