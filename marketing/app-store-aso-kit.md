# Curio — Mac App Store ASO, Description & Custom Product Pages Kit (`v2.9.2`, Build `40`)

> **Release:** `v2.9.2` (Build `40` — Mac, iPhone, and iPad Universal Purchase)  
> **Platform:** macOS 15.0+ (styled natively in macOS Liquid Glass, paired with Universal iOS 18.0+ / iPadOS 18.0+ app)  
> **Bundle ID:** `com.curiodb.app` (`https://apps.apple.com/app/curio/id6834726486`)  
> **Primary Category:** Productivity  
> **Secondary Category:** Business (or Utilities)  
> **Monetization:** **Curio Free** (`$0` forever — unlimited collections and notebooks, up to 100 items per collection, every feature unlocked) + **Curio Pro** (`com.curiodb.app.pro.lifetime` — **$12.99 USD one-time** Universal Purchase across Mac, iPhone, and iPad with Apple Family Sharing, zero subscriptions)  
> **Privacy Nutrition Label:** **Data Not Collected** (`NSPrivacyTracking = false`, boots air-gapped with `0` pre-consent outbound packets, zero third-party analytics or crash SDKs)

---

## 1. Default Mac App Store Metadata (Character & Byte Validated)

| App Store Connect Field | Value | Length / Limit |
|---|---|---|
| **App Name (Title)** | `Curio: Database & Organizer` | `27 / 30` chars |
| **Subtitle (Universal)** | `Inventory, Notes, Maps & Sync` | `29 / 30` chars |
| **Keywords (`en-US`)** | `offline,private,vault,collection,tracker,project,table,chart,formula,calendar,pdf,ocr,mcp,csv,home` | `98 / 100` UTF-8 bytes |
| **Bonus Secondary Locale (`es-MX` Keywords)** | `list,catalog,board,spreadsheet,barcode,qr,label,storage,receipt,warranty,subscription,book,widget,ai` | `100 / 100` UTF-8 bytes |
| **Promotional Text** | `Organize collections, PDFs & block notes locally on Mac, iPhone, and iPad. On-device AI schemas, Calendar alerts, QR box labels, auto-encrypted sync & Local MCP. Free!` | `167 / 170` chars |
| **Marketing URL** | `https://curiodb.app` | Valid HTTPS |
| **Support URL** | `https://curiodb.app/docs/` | Valid HTTPS |
| **Privacy Policy URL** | `https://curiodb.app/privacy.html` | Valid HTTPS |
| **Copyright** | `2026 Curio` | Valid |

### Keyword Architecture Notes
- **Everyday & Power-User Desktop Search Intent:** `en-US` captures high-volume desktop searches across all English storefronts (`offline`, `private`, `vault`, `collection`, `tracker`, `project`, `table`, `chart`, `formula`, `calendar`, `pdf`, `ocr`, `mcp`, `csv`, `home`), while `es-MX` adds a second 100-byte U.S. storefront index covering lists, boards, spreadsheets, barcodes, storage labels, receipts, warranties, widgets, and on-device AI (`list`, `catalog`, `board`, `spreadsheet`, `barcode`, `qr`, `label`, `storage`, `receipt`, `warranty`, `subscription`, `book`, `widget`, `ai`).
- **Zero Duplication Rule:** Apple indexes Title + Subtitle + Keywords together. Every token and singular/plural stem already present in the Title (`curio`, `database`, `organizer`) and Subtitle (`inventory`, `notes`, `maps`, `sync`) is strictly omitted from both Keywords fields so every byte earns net-new search combinations (`198` net-new UTF-8 bytes across `29` distinct stems).
- **Guideline 2.3.7 Trademark Safety:** Zero competitor app names or third-party trademarks appear in Title, Subtitle, or Keywords.
- **Singular & Comma-Compact Formatting:** Comma-separated with zero spaces (`offline,private,vault,...`), using singular stems that match singular and plural English App Store queries automatically.

### 7-Slide Mac Screenshot Set & Creative Assets (`AppStoreConnectScreenshots/` — Opaque RGB)

#### A. Mac Desktop Display (`AppStoreConnectScreenshots/macOS-Mac-2880x1800/`, `2880 × 1800`)

| Slide | Filename | Story & Feature Focus |
|---|---|---|
| **1** | `01_Organize_Everything_Locally.png` | *"Organize Everything. Own It Locally."* — Three-column Liquid Glass Mac workspace with `Workspace Home`, `Home & Gear`, `Shop Stock & Orders`, `Receipts`, `Projects`, and `Private Vault` with `Pinned items` |
| **2** | `02_Block_Notes_And_Live_Embeds.png` | *"Notes Meet Your Database."* — Block-based Note with `/` Slash command menu, interactive checklists, collapsible toggles, live `[[card:...]]` item preview card, and embedded `[[view:...]]` filtered table |
| **3** | `03_PDF_OCR_And_27_Fields.png` | *"27 Field Types, PDF OCR & Barcode Studio."* — `File / PDF` receipt/warranty attachment with Quick Look + offline Vision OCR search, `Barcode / QR Code`, repeating `Group` fields, and conditional field visibility |
| **4** | `04_Views_Calendar_And_Formulas.png` | *"8 Inline Views, Calendar Alerts & 62 Formulas."* — Switch inline between `List`, `Gallery`, `Map` (Apple Maps), `Table`, `Board`, `Calendar & Timeline` (expiry alerts & Apple Reminders), `Inline Dashboard`, and Swift `Charts` |
| **5** | `05_OnDevice_AI_And_Local_MCP.png` | *"Describe It. Curio Builds It On-Device."* — On-device AI schema & formula generator (zero cloud badge) + opt-in loopback Local macOS MCP Server (`127.0.0.1`, Touch ID gated) |
| **6** | `06_Storage_Bins_And_QR_Labels.png` | *"Track Every Box. Print QR Labels."* — `Room → Shelf → Box → Item` spatial storage hierarchy, 1-click *Lent To / Due Back* tracking, and multi-up Avery/A4 QR box sticker sheets |
| **7** | `07_Auto_Sync_And_TouchID_Vault.png` | *"Auto-Encrypted Sync. Zero Subscriptions."* — Zero-QR Same-Apple-ID Encrypted iCloud Sync across Mac, iPhone, and iPad + Touch ID App & Vault Lock (`AES-256-GCM`) + `$12.99 once` callout |

#### B. App Store Creative Assets (`AppStoreConnectScreenshots/Creative-Assets/`)

| Placement | Aspect & Canvas | Art Safe Area | Asset Filenames |
|---|---|---|---|
| **Product Page Header** | `21:9` (`3840 × 1646`) | `1646 × 661` | `iOS_Product_Page_Header_3840x1646.png`, `iOS_Product_Page_Header_Poster_3840x1646.png`, `iOS_Product_Page_Header_3840x1646_60fps.mp4` / `.mov` |
| **Search Results** | `3:2` (`3840 × 2560`) | `2168 × 1030` | `iOS_Search_Results_3840x2560.png`, `iOS_Search_Results_Poster_3840x2560.png`, `iOS_Search_Results_3840x2560_60fps.mp4` / `.mov` |

---

## 2. Full Mac App Store Description (`3,842 / 4,000` characters · `3,890` UTF-8 bytes)

```text
Curio gives everyday people, collectors, and small businesses one fast, private workspace on Mac, iPhone, and iPad to organize collections, notes, PDFs, barcodes, and physical storage—100% locally with zero accounts and zero subscriptions.

Built natively in macOS Liquid Glass on local SQLite with instant full-text search, Curio replaces scattered notes, fragile spreadsheets, and monthly cloud apps so your items and numbers stay completely yours.

SPACIOUS MAC WORKSPACE & INLINE VIEWS
• Manage home gear, warranties, receipts, research, saved places, recurring bills, projects, or shop stock and orders in a keyboard-friendly three-column Mac workspace with Workspace Home, Pinned items, Bento summaries, and Quick-Filter chips.
• Switch any collection inline between List, Gallery, Apple Map, sortable and groupable Table, Kanban Board, Calendar & Timeline, Inline Dashboard, and live Swift Charts.

27 FIELD TYPES, PDF OCR & 62 FORMULA FUNCTIONS
• Structure collections with 27 field types—including File / PDF with Quick Look preview and offline Vision OCR search, Barcode / QR Code, rich-text Long Text, Address / Map, Currency, Code Block, Encrypted Password, repeating Group fields, relational links, Summary rollups, and Formulas—plus conditional visibility.
• Compute profit margins, insured totals, budgets, and renewal dates with 62 built-in formula functions and live rollups.

BLOCK-BASED NOTES & LIVE DATABASE EMBEDS
• Write in Quick Notes and Notebooks using an 18-command "/" Slash block editor—headings, checklists, collapsible toggles, callouts, quotes, syntax-highlighted code blocks, dividers, and barcodes.
• Embed live item preview cards and filtered collection views inside notes, link items two-way with [[Document]] mentions, manage Linked Notes beneath any item, and promote highlighted text into a collection item in one click.

ON-DEVICE AI & OPT-IN LOCAL MCP SERVER
• Describe a collection in plain English to generate fields, formulas, and expiry alerts locally, draft validated formulas, and extract receipt totals, dates, and barcodes from photos or PDFs with zero cloud uploads.
• Opt-in Local macOS MCP Server (127.0.0.1 loopback only, Keychain Bearer auth, gated by App Lock and Touch ID) lets Claude Desktop and Cursor query or update unlocked collections privately with one-click config export.

STORAGE BINS, LENDING, CALENDAR & BARCODE STUDIO
• Map physical spaces (Room > Shelf > Box > Item), track loaned items with Due Back alerts and history logs, and print multi-up Avery or A4 QR box sticker sheets directly from Mac.
• Track warranties, renewals, and deadlines in Calendar & Timeline view with local notifications, Apple Reminders handoff, and .ics export.
• Scan, decode 20 standards offline, and batch-generate 14 ISO 1D/2D barcode formats in Barcode Studio—paired with sub-2 ms Offline Catalog Packs.

AUTOMATIC ZERO-QR ENCRYPTED SYNC & TOUCH ID VAULTS
• Boots air-gapped with zero telemetry (Data Not Collected) and strips GPS/EXIF metadata from imported photos.
• Stay 100% offline or enable Zero-QR Encrypted iCloud Sync across your Apple Account with post-quantum end-to-end encryption—plus QR-paired Local Wi-Fi sync and Blind Mailbox Folders.
• Lock the full app or specific collections with Touch ID (AES-256-GCM) and export encrypted .curioarchive backups.

SPREADSHEETS, WIDGETS & SHORTCUTS
• Copy and paste two-way with Apple Numbers and Excel, import Notion ZIP archives, CSV, TSV, Markdown, and JSON, clip pages via Save to Curio, pin 7 interactive Desktop widgets, and automate with 53 Apple Shortcuts actions.

SIMPLE ONE-TIME OWNERSHIP
• Curio Free ($0 forever): unlimited collections and notebooks, up to 100 items per collection, every feature unlocked.
• Curio Pro ($12.99 one-time): Universal Purchase across Mac, iPhone, and iPad with Family Sharing—zero subscriptions.
```

---

## 3. Custom Product Pages (CPPs) Strategy — 5 Mac Storefronts

Each Custom Product Page pairs 1-to-1 with a live use-case page on `https://curiodb.app` and uses standardized vocabulary (`items`, `Pinned items`, `27 field types`, `62 built-in formula functions`, `53 Apple Shortcuts actions`, `Mac, iPhone, and iPad`).

### CPP 1: Projects, Spreadsheets, Local MCP & Shortcuts
- **Internal Name:** `Mac CPP 1 — Projects, Formulas, Block Notes, Local MCP & Shortcuts`
- **PPID Slug:** `?ppid=research-and-projects`
- **Website Pair:** `https://curiodb.app/for/research-and-projects.html`
- **Target Keywords:** `project database mac`, `client organizer mac`, `apple shortcuts database`, `spreadsheet database`, `local mcp mac`, `research organizer mac`
- **Custom Promotional Text (`157 / 170` chars):**
  `27 field types, PDF OCR, 62 formula functions, block notes with live embeds, 53 Apple Shortcuts, Numbers & Excel copy/paste, Local MCP & auto-encrypted sync.`
- **Recommended Frame Lead (`AppStoreConnectScreenshots/macOS-Mac-2880x1800/`):**
  `02_Block_Notes_And_Live_Embeds.png` → `04_Views_Calendar_And_Formulas.png` → `05_OnDevice_AI_And_Local_MCP.png` → `07_Auto_Sync_And_TouchID_Vault.png`

### CPP 2: Home Storage, QR Box Labels & Small-Business Inventory
- **Internal Name:** `Mac CPP 2 — Home Storage, Avery QR Box Labels, Lending & Inventory`
- **PPID Slug:** `?ppid=home-inventory`
- **Website Pair:** `https://curiodb.app/for/home-inventory.html`
- **Target Keywords:** `home inventory mac`, `storage bin qr labels`, `small business inventory mac`, `asset tracker mac`, `warranty tracker`, `receipt ocr mac`
- **Custom Promotional Text (`155 / 170` chars):**
  `Map Room > Shelf > Box > Item storage, scan receipts with offline OCR, track loaned gear with Due Back alerts, and print Avery or A4 QR box sticker sheets.`
- **Recommended Frame Lead (`AppStoreConnectScreenshots/macOS-Mac-2880x1800/`):**
  `06_Storage_Bins_And_QR_Labels.png` → `03_PDF_OCR_And_27_Fields.png` → `01_Organize_Everything_Locally.png` → `07_Auto_Sync_And_TouchID_Vault.png`

### CPP 3: Subscriptions, Calendar Alerts & Touch ID Vaults
- **Internal Name:** `Mac CPP 3 — Offline Mode, Calendar Alerts, Touch ID Vaults & Renewals`
- **PPID Slug:** `?ppid=subscriptions-and-vaults`
- **Website Pair:** `https://curiodb.app/security.html` & `https://curiodb.app/for/subscriptions-and-vaults.html`
- **Target Keywords:** `offline database mac`, `local organizer mac`, `private vault mac`, `touch id organizer`, `subscription tracker mac`, `bill renewal tracker`
- **Custom Promotional Text (`156 / 170` chars):**
  `Boots air-gapped with zero tracking. Track renewals with Calendar alerts, lock vaults with Touch ID, and turn on Zero-QR post-quantum encrypted iCloud sync.`
- **Recommended Frame Lead (`AppStoreConnectScreenshots/macOS-Mac-2880x1800/`):**
  `07_Auto_Sync_And_TouchID_Vault.png` → `04_Views_Calendar_And_Formulas.png` → `03_PDF_OCR_And_27_Fields.png` → `01_Organize_Everything_Locally.png`

### CPP 4: Books, Media & Personal Collections
- **Internal Name:** `Mac CPP 4 — Books, Media, Barcode Studio & Visual Galleries`
- **PPID Slug:** `?ppid=vinyl-and-books`
- **Website Pair:** `https://curiodb.app/for/vinyl-and-books.html`
- **Target Keywords:** `book catalog mac`, `collection organizer mac`, `movie database mac`, `media tracker`, `library organizer`, `hobby catalog mac`
- **Custom Promotional Text (`158 / 170` chars):**
  `Catalog books, media, and collector items on Mac, iPhone, and iPad. Scan in Barcode Studio, auto-fill offline, chart value, and own Curio Pro for $12.99 once.`
- **Recommended Frame Lead (`AppStoreConnectScreenshots/macOS-Mac-2880x1800/`):**
  `01_Organize_Everything_Locally.png` → `03_PDF_OCR_And_27_Fields.png` → `04_Views_Calendar_And_Formulas.png` → `07_Auto_Sync_And_TouchID_Vault.png`

### CPP 5: Block Notes, Live Database Embeds & On-Device AI
- **Internal Name:** `Mac CPP 5 — Local Block Notes, Live Collection Embeds & On-Device AI`
- **PPID Slug:** `?ppid=notes-and-database`
- **Website Pair:** `https://curiodb.app/for/tasting-journals.html` & `https://curiodb.app/for/watches-and-hobbies.html`
- **Target Keywords:** `offline notes database mac`, `block notes mac`, `local workspace mac`, `markdown database mac`, `on device ai organizer mac`
- **Custom Promotional Text (`152 / 170` chars):**
  `Write block-based Notes with / commands, embed live collection cards and filtered tables, generate schemas on-device with AI, and keep every file local.`
- **Recommended Frame Lead (`AppStoreConnectScreenshots/macOS-Mac-2880x1800/`):**
  `02_Block_Notes_And_Live_Embeds.png` → `05_OnDevice_AI_And_Local_MCP.png` → `01_Organize_Everything_Locally.png` → `07_Auto_Sync_And_TouchID_Vault.png`

---

## 4. Universal In-App Purchase Setup (`com.curiodb.app.pro.lifetime`)

| IAP Field | Value | Validation |
|---|---|---|
| **Reference Name** | `Curio Pro - Lifetime` | Shared Universal Purchase across Mac, iPhone, and iPad |
| **Product ID** | `com.curiodb.app.pro.lifetime` | Matches `CurioProStore.lifetimeProductID` & `Curio.storekit` |
| **Type** | **Non-Consumable** (Universal) | Single purchase unlocks Mac, iPhone, and iPad permanently |
| **Price Schedule** | **$12.99 USD** (auto-equalized across 175 storefronts) | One-time payment, zero subscriptions |
| **Family Sharing** | **Turn ON** | Supported via `transaction.ownershipType == .familyShared` |
| **Display Name (`en-US`)** | `Curio Pro - Lifetime` | `20 / 30` chars |
| **Description (`en-US`)** | `Unlimited items on Mac, iPhone, and iPad.` | `41 / 45` chars (strictly ≤ 45 limit) |

### Mac App Review Notes (Paste into App Store Connect → macOS App Review Information)
```text
Curio is a local-first personal database, block notes workspace, and inventory organizer across Mac, iPhone, and iPad (Universal Purchase under bundle ID com.curiodb.app). No account, login, or external server is required.

1. Testing Curio Free vs. Curio Pro Universal IAP (com.curiodb.app.pro.lifetime):
   - A Getting Started guide collection loads automatically on first launch so you can explore all 27 field types (including File / PDF with offline Vision OCR), block-based Notes & Notebooks with live [[card]] and [[view]] embeds, unified Linked Notes, Barcode Studio, On-Device AI schema & formula tools, Spatial Storage & Avery QR labels, Calendar & Timeline view with expiry alerts, Inline Dashboard, and 62 built-in formula functions immediately.
   - Curio Free includes unlimited collections and notebooks and up to 100 items per collection with every feature unlocked.
   - To test the StoreKit 2 In-App Purchase screen immediately: click the Settings gear icon (or press Command-Comma) -> select "Curio Pro" -> click "Unlock Lifetime Pro — $12.99" (or "Restore Purchase").

2. Testing First-Run Welcome, Offline Mode & Automatic Zero-QR Encrypted Sync:
   - Curio boots air-gapped with zero pre-consent outbound connections. On first launch, the Welcome sheet lets the user pick "Encrypted Sync & Clips" (enabling automatic Zero-QR Same-Apple-ID Encrypted iCloud Sync) or "Strict Offline Air-Gap".
   - Built-in Offline Catalog Packs allow instant local catalog auto-fill even while Offline Mode stays ON. Invoking online HTTPS catalog providers prompts for explicit user consent first.

3. Testing Local Wi-Fi Peer Sync (Bonjour _curiosync._tcp) & Opt-In Local MCP Server:
   - Open Settings -> Sync to view automatic Same-Apple-ID Encrypted iCloud Sync or generate/paste a QR pairing code for Local Wi-Fi & Hotspot Peer Sync (_curiosync._tcp) or Blind Mailbox Folder sync.
   - On macOS App Sandbox, com.apple.security.network.server is used solely for Network.framework NWListener (_curiosync._tcp) when the user enables Local Wi-Fi Peer Sync, and for the opt-in Local MCP Server bound strictly to loopback 127.0.0.1 with 256-bit Keychain Bearer auth and Touch ID / App Lock enforcement.

4. Touch ID Vaults, Reminders, Notifications & Local Diagnostics:
   - Full-App Touch ID Lock, per-collection AES-256-GCM locks, local Date expiry notifications (UNUserNotificationCenter), and Apple Reminders handoff (EventKit) are all optional and user-initiated. Local Diagnostics uses Apple MetricKit strictly on-device; zero telemetry is ever uploaded.
```

---

## 5. Mac Product Page Optimization (PPO) A/B Experiment Plan (`v2.9.2`, Build `40`)

- **Primary Metric:** Impression-to-Install Conversion Rate (`CVR`) on Mac App Store Search + Browse traffic.
- **Hypothesis:** Promoting Block Notes + Live Database Embeds (`02_Block_Notes_And_Live_Embeds.png`) or On-Device AI + Local MCP (`05_OnDevice_AI_And_Local_MCP.png`) directly into Slide 2 increases install CVR by `>= 8%` relative MDE over leading with multi-view tables second.
- **Variants (`33.3% / 33.3% / 33.3%` equal split across the 7-slide Mac set):**
  - **Control:** `01_Organize_Everything_Locally.png` → `02_Block_Notes_And_Live_Embeds.png` → `03_PDF_OCR_And_27_Fields.png` → `04_Views_Calendar_And_Formulas.png` → `05_OnDevice_AI_And_Local_MCP.png` → `06_Storage_Bins_And_QR_Labels.png` → `07_Auto_Sync_And_TouchID_Vault.png`.
  - **Treatment A (On-Device AI & Local MCP Second):** `01` → `05` → `02` → `03` → `04` → `06` → `07`.
  - **Treatment B (Auto-Encrypted Sync & Touch ID Privacy Second):** `01` → `07` → `02` → `03` → `04` → `05` → `06`.
- **Stopping Rule:** Fixed minimum horizon of `14` full days AND `>= 1,500` impressions per arm; evaluate at `90%` family-wise confidence with Holm-Bonferroni correction before human review and promotion.
