# Curio — iOS & iPadOS App Store ASO, Description & Custom Product Pages Kit (`v2.9.1`)

> **Release:** `v2.9.1` (Build `36` — Mac, iPhone, and iPad Universal Purchase)  
> **Platforms:** iOS 18.0+ & iPadOS 18.0+ (`TARGETED_DEVICE_FAMILY = "1,2"`, styled natively in Liquid Glass: four-tab iPhone layout + spacious three-column iPad workspace, paired with Mac)  
> **Bundle ID:** `com.curiodb.app` (`https://apps.apple.com/app/curio/id6834726486`)  
> **Primary Category:** Productivity  
> **Secondary Category:** Business (or Utilities)  
> **Monetization:** **Curio Free** (`$0` forever — unlimited collections and notebooks, up to 100 items per collection, every feature unlocked) + **Curio Pro** (`com.curiodb.app.pro.lifetime` — **$12.99 USD one-time** Universal Purchase across Mac, iPhone, and iPad with Apple Family Sharing, zero subscriptions)  
> **Privacy Nutrition Label:** **Data Not Collected** (`NSPrivacyTracking = false`, Offline Mode ON by default with `0` outbound connections on launch, zero third-party analytics or crash SDKs)

---

## 1. Default iOS & iPadOS Product Page Metadata (Character & Byte Validated)

| App Store Connect Field | Value | Length / Limit |
|---|---|---|
| **App Name (Title)** | `Curio: Database & Organizer` | `27 / 30` chars |
| **Subtitle (Universal)** | `Projects, Lists, Maps & Sync` | `28 / 30` chars |
| **Keywords (`en-US`)** | `offline,private,vault,collection,inventory,tracker,home,gear,place,subscription,barcode,scanner,book` | `100 / 100` UTF-8 bytes |
| **Bonus Secondary Locale (`es-MX` Keywords)** | `catalog,table,board,chart,formula,spreadsheet,csv,budget,bill,warranty,asset,isbn,recipe,widget,note` | `100 / 100` UTF-8 bytes |
| **Promotional Text** | `Track home items, orders & notes offline on Mac, iPhone, and iPad. Skip fragile spreadsheets: 26 field types, Barcode Studio, Maps & live Charts. Free up to 100 items.` | `167 / 170` chars |
| **Marketing URL** | `https://curiodb.app` | Valid HTTPS |
| **Support URL** | `https://curiodb.app/docs/` | Valid HTTPS |
| **Privacy Policy URL** | `https://curiodb.app/privacy.html` | Valid HTTPS |
| **Copyright** | `2026 Curio` | Valid |

### Mobile Keyword Architecture Notes
- **Everyday Mobile Search Intent:** `en-US` leads with warm, high-volume everyday queries across all English storefronts (`offline`, `private`, `vault`, `collection`, `inventory`, `tracker`, `home`, `gear`, `place`, `subscription`, `barcode`, `scanner`, `book`), while `es-MX` adds a second 100-byte U.S. storefront index covering structured views, budgets, warranties, spreadsheets, and widgets (`catalog`, `table`, `board`, `chart`, `formula`, `spreadsheet`, `csv`, `budget`, `bill`, `warranty`, `asset`, `isbn`, `recipe`, `widget`, `note`).
- **Strict Zero-Duplication Hygiene:** Neither `en-US` (`100 / 100` bytes) nor `es-MX` (`100 / 100` bytes) repeats any word or singular/plural stem from the shared Universal Title (`curio`, `database`, `organizer`) or Subtitle (`projects`, `lists`, `maps`, `sync`), and the two locales share zero overlapping tokens (`200` net-new UTF-8 bytes across `28` distinct stems).
- **Guideline 2.3.7 Trademark Compliance:** Zero competitor app names or third-party trademarks appear in any metadata field.

### 7-Slide Screenshot Sets & Creative Assets (`AppStoreConnectScreenshots/` — Opaque RGB, Zero Watch Sets)

#### A. iPhone 18 Pro Max 6.9" Display (`AppStoreConnectScreenshots/iOS-iPhone-6.9/`, `1320 × 2868`)

| Slide | Filename | Story & Feature Focus |
|---|---|---|
| **1** | `01_Organize_Everything_Locally.png` | *"Your Everyday & Small-Business Inventory—100% Offline."* — Four-tab Liquid Glass iPhone workspace showcasing `Home & Gear`, `Shop Stock & Orders`, `Places & Restaurants`, `Subscriptions`, `Projects`, and `Private Vault` |
| **2** | `02_Gallery_And_Apple_Maps.png` | *"See Items Across Galleries, Boards, Maps & Charts."* — Visual `Gallery` cards, `Board` stages, `Map` pins on Apple Maps, and live Swift `Charts` |
| **3** | `03_Barcode_Scanner_AutoFill.png` | *"Scan Barcodes, SKUs & Catalogs—Even Offline."* — Full-screen `Barcode Studio` camera scanner and sub-2 ms `Offline Catalog Packs` for everyday items, books, and eBay stock |
| **4** | `04_Linked_Items_And_Live_Totals.png` | Two-way linked items across collections with live summary totals and `62 built-in formula functions` |
| **5** | `05_Interactive_Charts_And_Tables.png` | Inline `Charts` and sortable `Table` views for inventory margins, budgets, recurring bills, and home gear |
| **6** | `06_Private_QR_Device_Sync.png` | Account-free Encrypted QR device sync across `Mac, iPhone, and iPad` |
| **7** | `07_Offline_And_FaceID_Vault.png` | `Offline Mode` on by default (`Data Not Collected`), GPS-stripped photos, and `Face ID` locked collections |

#### B. iPad Pro 13" Display (`AppStoreConnectScreenshots/iPadOS-iPad-13/`, `2752 × 2064`)

| Slide | Filename | Story & Feature Focus |
|---|---|---|
| **1** | `01_Three_Column_Workspace.png` | *"Replace Scattered Notes & Fragile Spreadsheets."* — Spacious three-column iPad workspace with `Pinned items`, `Quick Notes`, everyday and small-business collections, and in-place editing |
| **2** | `02_Gallery_Maps_And_Boards.png` | *"Track Stock, Orders & Places Across 6 Inline Views."* — Switch inline between `List`, `Gallery`, `Map` (Apple Maps), `Table`, `Board`, and `Charts` |
| **3** | `03_Barcode_And_Custom_Fields.png` | *"Barcode Studio + 26 Field Types, Zero Cloud Lock-In."* — Camera `Barcode Studio` capture plus `26 field types`, repeating `Group` fields, and conditional visibility rules |
| **4** | `04_Linked_Items_And_Live_Totals.png` | Connected items across orders, projects, receipts, and gear with backlinks and `62 built-in formula functions` |
| **5** | `05_Swift_Charts_And_Spreadsheets.png` | Interactive `Charts`, sortable `Table` view, and two-way copy/paste with Apple Numbers & Excel |
| **6** | `06_Private_QR_Device_Sync.png` | Quick Encrypted QR device sync across `Mac, iPhone, and iPad` with no account required |
| **7** | `07_Offline_And_FaceID_Vault.png` | `Offline Mode` on by default (`Data Not Collected`) and `Face ID` / `Touch ID` locked vaults |

#### C. App Store Creative Assets (`AppStoreConnectScreenshots/Creative-Assets/`)

| Placement | Aspect & Canvas | Art Safe Area | Asset Filenames |
|---|---|---|---|
| **Product Page Header** | `21:9` (`3840 × 1646`) | `1646 × 661` | `iOS_Product_Page_Header_3840x1646.png`, `iOS_Product_Page_Header_Poster_3840x1646.png`, `iOS_Product_Page_Header_3840x1646_60fps.mp4` / `.mov` |
| **Search Results** | `3:2` (`3840 × 2560`) | `2168 × 1030` | `iOS_Search_Results_3840x2560.png`, `iOS_Search_Results_Poster_3840x2560.png`, `iOS_Search_Results_3840x2560_60fps.mp4` / `.mov` |

---

## 2. Full iOS & iPadOS App Store Description (`2,645 / 4,000` characters)

```text
Curio gives everyday people and small businesses one private, local workspace on Mac, iPhone, and iPad to inventory what matters, connect every detail, and see live analytics at a glance. Built to replace scattered notes, fragile spreadsheets, and monthly cloud subscriptions, Curio keeps your items, barcodes, notes, and numbers 100% yours.

FROM EVERYDAY INVENTORY TO SMALL BUSINESS
• Track household gear, warranties, collectibles, saved places, recurring bills, and active projects—or manage shop stock, SKU catalogs, and eBay orders in one native Liquid Glass workspace.
• Clean four-tab layout on iPhone (Collections, Sync, Settings, Search) and a spacious three-column workspace on Regular-width iPad and Mac.

6 INLINE VIEWS & LIVE ANALYTICS
• Switch any collection between 6 inline views—List, Gallery, Map (Apple Maps), Table, Board, and Charts (Swift Charts)—with instant FTS5 search, Pinned items, and 1-tap inline updates.
• Compute profit margins, stock counts, insured values, budgets, and renewal dates automatically with 62 built-in formula functions and live summary totals.

26 FIELD TYPES & CONNECTED NOTES
• Shape collections with 26 field types—including Barcode / QR Code, Currency, Address / Map, Code Block, Encrypted Password, repeating Group fields, relational Document / Documents links, Summary, and Formula—plus conditional field visibility.
• Link items across collections—like eBay orders to inventory SKUs or receipts to home gear—and write Quick Notes and Notebooks with two-way [[Document]] links.

BARCODE STUDIO, SPREADSHEETS & SHORTCUTS
• Point and scan products, books, serials, and shipping labels in full-screen Barcode Studio—paired with sub-2 ms Offline Catalog Packs that work with zero signal.
• Save Web Clips and Share to Note via the Save to Curio Share Sheet, sync two-way with Apple Numbers and Excel, pin interactive Widgets, and automate with 53 Apple Shortcuts actions.
• Import and export open CSV, TSV, Markdown, JSON, and encrypted .curioarchive backups.

OFFLINE BY DEFAULT & ENCRYPTED QR SYNC
• Offline Mode is ON by default (0 outbound packets on launch; Data Not Collected) and strips GPS/EXIF metadata from imported photos.
• Protect sensitive collections on disk with Touch ID and Face ID collection locks (AES-256-GCM), and sync directly across Mac, iPhone, and iPad via account-free Encrypted QR device sync.

SIMPLE ONE-TIME OWNERSHIP
• Curio Free ($0 forever): unlimited collections and notebooks, up to 100 items per collection, every feature unlocked.
• Curio Pro ($12.99 one-time): single Universal Purchase across Mac, iPhone, and iPad with Family Sharing—zero subscriptions.
```

---

## 3. iOS Custom Product Pages (CPPs) Strategy — 4 Mobile Storefronts

Each iOS Custom Product Page pairs 1-to-1 with a live use-case page on `https://curiodb.app` and uses standardized vocabulary (`items`, `Pinned items`, `26 field types`, `62 built-in formula functions`, `6 inline views`, `53 Apple Shortcuts actions`, `Mac, iPhone, and iPad`).

### CPP 1: Projects, Formulas & Mac QR Sync
- **Internal Name:** `iOS CPP 1 — Mac QR Sync, Connected Items & 62 Formula Functions`
- **PPID Slug:** `?ppid=ios-research-and-projects`
- **Website Pair:** `https://curiodb.app/for/research-and-projects.html`
- **Target Keywords:** `mac sync database`, `project organizer ipad`, `offline database sync`, `private project tracker`, `spreadsheet organizer`
- **Custom Promotional Text (`152 / 170` chars):**
  `Pair Mac, iPhone, and iPad with a quick QR scan. 26 field types, 62 formula functions, linked items, 53 Apple Shortcuts actions, and zero cloud servers.`
- **Recommended Frame Lead (`iOS-iPhone-6.9/` & `iPadOS-iPad-13/`):**
  `06_Private_QR_Device_Sync.png` → `04_Linked_Items_And_Live_Totals.png` → `05_Interactive_Charts_And_Tables.png` / `05_Swift_Charts_And_Spreadsheets.png`

### CPP 2: Home, Gear & Small-Business Inventory
- **Internal Name:** `iOS CPP 2 — Home, Gear & Small-Business Inventory, Barcodes & Charts`
- **PPID Slug:** `?ppid=ios-home-inventory`
- **Website Pair:** `https://curiodb.app/for/home-inventory.html`
- **Target Keywords:** `home inventory iphone`, `small business inventory app`, `gear tracker app`, `warranty tracker app`, `barcode inventory scanner`, `ebay inventory tracker`
- **Custom Promotional Text (`155 / 170` chars):**
  `Inventory home gear, shop stock, and orders on Mac, iPhone, and iPad: scan barcodes in Barcode Studio, attach GPS-stripped receipts, and chart live totals.`
- **Recommended Frame Lead (`iOS-iPhone-6.9/` & `iPadOS-iPad-13/`):**
  `01_Organize_Everything_Locally.png` / `01_Three_Column_Workspace.png` → `03_Barcode_Scanner_AutoFill.png` / `03_Barcode_And_Custom_Fields.png` → `05_Interactive_Charts_And_Tables.png` / `05_Swift_Charts_And_Spreadsheets.png`

### CPP 3: Subscriptions & Face ID Private Vault
- **Internal Name:** `iOS CPP 3 — Offline Mode, Face ID Vaults & Subscription Tracker`
- **PPID Slug:** `?ppid=ios-subscriptions-and-vaults`
- **Website Pair:** `https://curiodb.app/security.html` & `https://curiodb.app/for/subscriptions-and-vaults.html`
- **Target Keywords:** `offline vault iphone`, `private organizer app`, `face id vault`, `subscription tracker offline`, `bill renewal tracker`
- **Custom Promotional Text (`156 / 170` chars):**
  `Offline Mode is on by default and collects zero data. Track recurring bills without linking a bank, lock personal vaults with Face ID, and sync via QR scan.`
- **Recommended Frame Lead (`iOS-iPhone-6.9/` & `iPadOS-iPad-13/`):**
  `07_Offline_And_FaceID_Vault.png` → `05_Interactive_Charts_And_Tables.png` / `05_Swift_Charts_And_Spreadsheets.png` → `06_Private_QR_Device_Sync.png`

### CPP 4: Saved Places, Books & Barcode Studio
- **Internal Name:** `iOS CPP 4 — Apple Maps Places, Barcode Studio Auto-Fill & Galleries`
- **PPID Slug:** `?ppid=ios-vinyl-and-books`
- **Website Pair:** `https://curiodb.app/for/vinyl-and-books.html`
- **Target Keywords:** `saved places map`, `isbn book scanner`, `book library catalog`, `offline catalog scanner`, `personal collection app`
- **Custom Promotional Text (`155 / 170` chars):**
  `Pin saved places on Apple Maps, scan book and SKU barcodes offline in Barcode Studio, browse photo galleries, and sync via QR across Mac, iPhone, and iPad.`
- **Recommended Frame Lead (`iOS-iPhone-6.9/` & `iPadOS-iPad-13/`):**
  `02_Gallery_And_Apple_Maps.png` / `02_Gallery_Maps_And_Boards.png` → `03_Barcode_Scanner_AutoFill.png` / `03_Barcode_And_Custom_Fields.png` → `06_Private_QR_Device_Sync.png`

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

### iOS & iPadOS App Review Notes (Paste into App Store Connect → iOS `v2.9.1` Build `36` App Review Information)
```text
Curio 2.9.1 (Build 36) is a local-first personal database and inventory organizer across Mac, iPhone, and iPad (Universal Purchase under com.curiodb.app). No account, login, or external server is required.

1. Testing Curio Free vs. Curio Pro Universal IAP (com.curiodb.app.pro.lifetime):
   - Starter collections load automatically on first launch so you can test all 26 field types, Barcode Studio, Quick Notes & Notebooks with [[Document]] links, Repeating Groups, Conditional Visibility, 6 inline views (List, Gallery, Map, Table, Board, Charts), and 62 built-in formula functions right away.
   - Curio Free includes unlimited collections and notebooks and up to 100 items per collection with every feature unlocked.
   - To test the StoreKit 2 In-App Purchase screen: open the "Settings" tab -> tap "Curio Pro" -> tap "Unlock Lifetime Pro — $12.99" (or "Restore Purchase").

2. Testing Camera ISBN/Barcode Auto-Fill & Offline Catalog Packs (Including Simulator Fallback):
   - Offline Mode is ON by default (0 outbound connections on launch). Built-in Offline Catalog Packs provide sub-2 ms local catalog lookup even while Offline Mode stays ON; querying online HTTPS catalog APIs prompts for explicit user consent first.
   - Inside any catalog-enabled collection, tap "Collection Options" (•••) -> "Scan Barcode" (or tap "+" on the Collections tab -> "Scan Barcode"). Beneath the live camera card, you can also enter "9780441172719" (Dune) in the manual ISBN/query field without needing a physical barcode.

3. Testing Encrypted QR Device Sync & Local Network Peer Sync (Bonjour _curiosync._tcp):
   - Open the "Sync" tab -> tap "Show Pairing Code" to generate a local pairing QR code, or tap "Scan QR Code" (which includes a manual URI paste fallback).
   - When Local Wi-Fi & Hotspot Peer Sync is enabled in Sync settings, Curio uses Network.framework (NWListener & NWBrowser for _curiosync._tcp) solely for direct end-to-end encrypted sync between the user's own linked Mac, iPhone, and iPad devices on the local network.

4. Face ID, Share Sheet Web Clips, Widgets & Local Diagnostics:
   - Face ID collection locks ("Protect with password / Face ID") are optional. Share Sheet Web Clips and Home Screen / Control Center widgets store data locally inside the App Group container and redact locked collections automatically. Zero telemetry is ever transmitted.
```

---

## 5. iOS Product Page Optimization (PPO) A/B Experiment Plan (`v2.9.1`)

- **Primary Metric:** Impression-to-Install Conversion Rate (`CVR`) on iOS & iPadOS App Store Search traffic.
- **Hypothesis:** Mobile searchers arriving on everyday queries like `home inventory`, `subscription tracker`, `barcode scanner`, and `private vault` convert at a higher rate (`>= 10%` relative MDE) when Slide 2 highlights instant camera barcode auto-fill (`03_Barcode_Scanner_AutoFill.png`) or Face ID zero-cloud privacy (`07_Offline_And_FaceID_Vault.png`).
- **Variants (`33.3% / 33.3% / 33.3%` equal split across iPhone 6.9" & iPad 13" 7-slide sets):**
  - **Control:** Default 7-slide sequence (`01` through `07`).
  - **Treatment A (Barcode & Custom Fields Second):** Move `03_Barcode_Scanner_AutoFill.png` / `03_Barcode_And_Custom_Fields.png` to Slide 2 (`01` → `03` → `02` → `04` → `05` → `06` → `07`).
  - **Treatment B (Offline & Face ID Vault Second):** Move `07_Offline_And_FaceID_Vault.png` to Slide 2 (`01` → `07` → `02` → `03` → `04` → `05` → `06`).
- **Stopping Rule:** Run for a fixed minimum horizon of `14` full days AND `>= 2,000` impressions per arm; evaluate at `90%` family-wise confidence using Holm-Bonferroni correction before human review and promotion.
