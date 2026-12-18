# Curio — iOS & iPadOS App Store ASO, Description & Custom Product Pages Kit (`v2.9.1`)

> **Release:** `v2.9.1` (Build `26` — iPhone & iPad Universal Purchase synced with Curio 2.9.1 for Mac)  
> **Platforms:** iOS 18.0+ & iPadOS 18.0+ (`TARGETED_DEVICE_FAMILY = "1,2"`, styled natively in Liquid Glass: four-tab iPhone layout + spacious three-column iPad workspace)  
> **Bundle ID:** `com.curiodb.app` (`https://apps.apple.com/app/curio/id6834726486`)  
> **Primary Category:** Productivity  
> **Secondary Category:** Business (or Utilities)  
> **Monetization:** **Curio Free** (`$0` forever — unlimited collections, up to 100 items per collection, every feature unlocked) + **Curio Pro** (`com.curiodb.app.pro.lifetime` — **$12.99 USD one-time** Universal Purchase across iPhone, iPad, and Mac with Apple Family Sharing, zero subscriptions)  
> **Privacy Nutrition Label:** **Data Not Collected** (`NSPrivacyTracking = false`, Offline Mode ON by default with `0` outbound connections on launch, zero third-party analytics or crash SDKs)

---

## 1. Default iOS & iPadOS Product Page Metadata (Character & Byte Validated)

| App Store Connect Field | Value | Length / Limit |
|---|---|---|
| **App Name (Title)** | `Curio: Database & Organizer` | `27 / 30` chars |
| **Subtitle (Universal)** | `Projects, Lists, Maps & Sync` | `28 / 30` chars |
| **Keywords (`en-US`)** | `offline,private,vault,collection,inventory,tracker,home,gear,place,subscription,barcode,scanner,book` | `100 / 100` UTF-8 bytes |
| **Bonus Secondary Locale (`es-MX` Keywords)** | `catalog,table,board,chart,formula,spreadsheet,csv,budget,bill,warranty,asset,isbn,recipe,widget,note` | `100 / 100` UTF-8 bytes |
| **Promotional Text** | `A private home for everything you track on iPhone, iPad, and Mac. Six views, 25 field types, Apple Maps, barcode scan, Face ID locks & QR sync. Free up to 100 items.` | `165 / 170` chars |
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
| **1** | `01_Organize_Everything_Locally.png` | Four-tab iPhone home showcasing `Home & Gear`, `Favorite Places`, `Subscriptions`, `Projects`, and `Private Vault` |
| **2** | `02_Gallery_And_Apple_Maps.png` | Visual `Gallery` cards and interactive `Map` pins on Apple Maps for places and collections |
| **3** | `03_Barcode_Scanner_AutoFill.png` | Point-and-scan camera barcode auto-fill for books and everyday items—works even offline |
| **4** | `04_Linked_Items_And_Live_Totals.png` | Two-way linked items across collections with live summary totals and `62 built-in formula functions` |
| **5** | `05_Interactive_Charts_And_Tables.png` | Inline `Charts` and sortable `Table` views for budgets, recurring bills, and home gear |
| **6** | `06_Private_QR_Device_Sync.png` | Account-free QR pairing across `iPhone, iPad, and Mac` |
| **7** | `07_Offline_And_FaceID_Vault.png` | `Offline Mode` on by default (`Data Not Collected`), GPS-stripped photos, and `Face ID` locked collections |

#### B. iPad Pro 13" Display (`AppStoreConnectScreenshots/iPadOS-iPad-13/`, `2752 × 2064`)

| Slide | Filename | Story & Feature Focus |
|---|---|---|
| **1** | `01_Three_Column_Workspace.png` | Spacious three-column iPad workspace with `Pinned items`, everyday collections, and in-place editing |
| **2** | `02_Gallery_Maps_And_Boards.png` | Switch inline between `Gallery`, `Map` (Apple Maps), and `Board` views |
| **3** | `03_Barcode_And_Custom_Fields.png` | Camera barcode capture plus `25 field types`, repeating groups, and smart visibility rules |
| **4** | `04_Linked_Items_And_Live_Totals.png` | Connected items across projects, receipts, and gear with backlinks and `62 built-in formula functions` |
| **5** | `05_Swift_Charts_And_Spreadsheets.png` | Interactive `Charts`, sortable `Table` view, and two-way copy/paste with Apple Numbers & Excel |
| **6** | `06_Private_QR_Device_Sync.png` | Quick QR device pairing across `iPhone, iPad, and Mac` with no account required |
| **7** | `07_Offline_And_FaceID_Vault.png` | `Offline Mode` on by default (`Data Not Collected`) and `Face ID` / `Touch ID` locked vaults |

#### C. App Store Creative Assets (`AppStoreConnectScreenshots/Creative-Assets/`)

| Placement | Aspect & Canvas | Art Safe Area | Asset Filenames |
|---|---|---|---|
| **Product Page Header** | `21:9` (`3840 × 1646`) | `1646 × 661` | `iOS_Product_Page_Header_3840x1646.png`, `iOS_Product_Page_Header_Poster_3840x1646.png`, `iOS_Product_Page_Header_3840x1646_60fps.mp4` / `.mov` |
| **Search Results** | `3:2` (`3840 × 2560`) | `2168 × 1030` | `iOS_Search_Results_3840x2560.png`, `iOS_Search_Results_Poster_3840x2560.png`, `iOS_Search_Results_3840x2560_60fps.mp4` / `.mov` |

---

## 2. Full iOS & iPadOS App Store Description (`1,860 / 4,000` characters)

```text
Curio is a private, local-first home for everything that’s important to you—from home gear, favorite places, and recurring bills to active projects and personal vaults. Built natively for iPhone, iPad, and Mac with no accounts, no cloud servers, and no subscriptions.

SIX WAYS TO SEE YOUR STUFF
• Switch between 6 views—List, Gallery, Map (Apple Maps), Table, Board, and Charts—with instant search and in-place editing.
• Clean four-tab layout on iPhone and a spacious three-column workspace on iPad and Mac.

SHAPED AROUND WHAT YOU TRACK
• 25 field types—text, photos, currencies, ratings, dates, checkboxes, map addresses, passwords, code blocks, repeating groups, and smart rules that show or hide fields automatically.

CONNECTED ITEMS & LIVE TOTALS
• Link items across collections—like tasks to projects or receipts to gear—with automatic two-way backlinks and summary totals.
• 62 built-in formula functions handle budgets, renewals, and countdowns.

QUICK CAPTURE, SPREADSHEETS & SHORTCUTS
• Point-and-scan camera barcode auto-fill for books and products—works even offline.
• Save Web Clips and images via the Save to Curio Share Sheet, pin interactive Widgets, and automate with 52 Apple Shortcuts actions.
• Copy and paste two-way with Apple Numbers and Excel, plus open CSV, Markdown, JSON, and encrypted .curioarchive backups.

PRIVATE BY DEFAULT & QR DEVICE SYNC
• Offline Mode is on by default (Data Not Collected) and strips GPS metadata from imported photos.
• Lock sensitive collections with Face ID or Touch ID, and pair iPhone, iPad, and Mac with a quick QR scan—no account required.

SIMPLE ONE-TIME PRICING
• Curio Free ($0 forever): unlimited collections, up to 100 items per collection, every feature unlocked.
• Curio Pro ($12.99 one-time): single Universal Purchase across iPhone, iPad, and Mac with Family Sharing—zero subscriptions.
```

---

## 3. iOS Custom Product Pages (CPPs) Strategy — 4 Mobile Storefronts

Each iOS Custom Product Page pairs 1-to-1 with a live use-case page on `https://curiodb.app` and uses standardized vocabulary (`items`, `25 field types`, `62 built-in formula functions`, `52 Apple Shortcuts actions`, `iPhone, iPad, and Mac`).

### CPP 1: Projects, Formulas & Mac QR Sync
- **Internal Name:** `iOS CPP 1 — Mac QR Sync, Connected Items & 62 Formula Functions`
- **PPID Slug:** `?ppid=ios-research-and-projects`
- **Website Pair:** `https://curiodb.app/for/research-and-projects.html`
- **Target Keywords:** `mac sync database`, `project organizer ipad`, `offline database sync`, `private project tracker`, `spreadsheet organizer`
- **Custom Promotional Text (`152 / 170` chars):**
  `Pair iPhone, iPad, and Mac with a quick QR scan. 25 field types, 62 formula functions, linked items, 52 Apple Shortcuts actions, and zero cloud servers.`
- **Recommended Frame Lead (`iOS-iPhone-6.9/` & `iPadOS-iPad-13/`):**
  `06_Private_QR_Device_Sync.png` → `04_Linked_Items_And_Live_Totals.png` → `05_Interactive_Charts_And_Tables.png` / `05_Swift_Charts_And_Spreadsheets.png`

### CPP 2: Home & Gear Inventory
- **Internal Name:** `iOS CPP 2 — Home & Gear Inventory, Barcodes & Warranties`
- **PPID Slug:** `?ppid=ios-home-inventory`
- **Website Pair:** `https://curiodb.app/for/home-inventory.html`
- **Target Keywords:** `home inventory iphone`, `gear tracker app`, `warranty tracker app`, `barcode inventory scanner`, `appliance receipt organizer`
- **Custom Promotional Text (`155 / 170` chars):**
  `Catalog home gear room by room on iPhone: scan barcodes, attach GPS-stripped receipt photos, track warranties, and sync totals privately with iPad and Mac.`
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

### CPP 4: Favorite Places, Books & Barcode Auto-Fill
- **Internal Name:** `iOS CPP 4 — Apple Maps Places, Camera Barcode Auto-Fill & Galleries`
- **PPID Slug:** `?ppid=ios-vinyl-and-books`
- **Website Pair:** `https://curiodb.app/for/vinyl-and-books.html`
- **Target Keywords:** `favorite places map`, `isbn book scanner`, `book library catalog`, `offline catalog scanner`, `personal collection app`
- **Custom Promotional Text (`154 / 170` chars):**
  `Pin favorite places on Apple Maps, scan book and product barcodes in one tap—even completely offline—browse photo galleries, and sync seamlessly with Mac.`
- **Recommended Frame Lead (`iOS-iPhone-6.9/` & `iPadOS-iPad-13/`):**
  `02_Gallery_And_Apple_Maps.png` / `02_Gallery_Maps_And_Boards.png` → `03_Barcode_Scanner_AutoFill.png` / `03_Barcode_And_Custom_Fields.png` → `06_Private_QR_Device_Sync.png`

---

## 4. Universal Purchase In-App Purchase Table (`com.curiodb.app.pro.lifetime`)

| IAP Field | Value | Validation |
|---|---|---|
| **Reference Name** | `Curio Pro - Lifetime` | Shared Universal Purchase under `com.curiodb.app` |
| **Product ID** | `com.curiodb.app.pro.lifetime` | Identical across iOS, iPadOS, and macOS (`CurioProStore`) |
| **Type** | **Non-Consumable** (Universal) | Buy once on iPhone, iPad, or Mac — unlocks all platforms |
| **Price Schedule** | **$12.99 USD** (auto-equalized across 175 storefronts) | One-time payment, zero subscriptions |
| **Family Sharing** | **Turn ON** | Supported via `transaction.ownershipType == .familyShared` |
| **Display Name (`en-US`)** | `Curio Pro - Lifetime` | `20 / 30` chars |
| **Description (`en-US`)** | `Unlimited items on Mac, iPhone, and iPad.` | `41 / 45` chars (strictly ≤ 45 limit) |

### iOS & iPadOS App Review Notes (Paste into App Store Connect → iOS `v2.9.1` App Review Information)
```text
Curio 2.9.1 for iPhone & iPad is a local-first personal database and organizer (Universal Purchase with Curio for Mac under com.curiodb.app). No account, login, or external server is required.

1. Testing Curio Free vs. Curio Pro Universal IAP (com.curiodb.app.pro.lifetime):
   - Starter collections load automatically on first launch so you can test all 25 field types, Repeating Groups, Conditional Visibility, Apple Maps, Galleries, Boards, and Swift Charts right away.
   - Curio Free includes unlimited collections and up to 100 items per collection with every feature unlocked.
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
