# Curio — Mac App Store ASO, Description & Custom Product Pages Kit (`v2.9.1`)

> **Release:** `v2.9.1` (Build `26` — Mac, iPhone, and iPad Universal Purchase)  
> **Platform:** macOS 15.0+ (styled natively in macOS Liquid Glass, paired with Universal iOS 18.0+ / iPadOS 18.0+ app)  
> **Bundle ID:** `com.curiodb.app` (`https://apps.apple.com/app/curio/id6834726486`)  
> **Primary Category:** Productivity  
> **Secondary Category:** Business (or Utilities)  
> **Monetization:** **Curio Free** (`$0` forever — unlimited collections, up to 100 items per collection, every feature unlocked) + **Curio Pro** (`com.curiodb.app.pro.lifetime` — **$12.99 USD one-time** Universal Purchase across Mac, iPhone, and iPad with Apple Family Sharing, zero subscriptions)  
> **Privacy Nutrition Label:** **Data Not Collected** (`NSPrivacyTracking = false`, Offline Mode ON by default with `0` outbound connections on launch, zero third-party analytics or crash SDKs)

---

## 1. Default Mac App Store Metadata (Character & Byte Validated)

| App Store Connect Field | Value | Length / Limit |
|---|---|---|
| **App Name (Title)** | `Curio: Database & Organizer` | `27 / 30` chars |
| **Subtitle** | `Projects, Lists, Maps & Sync` | `28 / 30` chars |
| **Keywords (`en-US`)** | `offline,private,vault,collection,inventory,tracker,home,gear,place,subscription,table,chart,formula` | `99 / 100` UTF-8 bytes |
| **Bonus Secondary Locale (`es-MX` Keywords)** | `catalog,board,spreadsheet,csv,budget,bill,warranty,asset,client,crm,barcode,isbn,book,recipe,widget` | `99 / 100` UTF-8 bytes |
| **Promotional Text** | `A private home for everything you track on Mac, iPhone, and iPad. Six views, 25 field types, Maps, 62 formula functions, Touch ID locks & QR sync. Free up to 100 items.` | `168 / 170` chars |
| **Marketing URL** | `https://curiodb.app` | Valid HTTPS |
| **Support URL** | `https://curiodb.app/docs/` | Valid HTTPS |
| **Privacy Policy URL** | `https://curiodb.app/privacy.html` | Valid HTTPS |
| **Copyright** | `2026 Curio` | Valid |

### Keyword Architecture Notes
- **Everyday Desktop Search Intent:** `en-US` leads with approachable, high-volume everyday searches across all English storefronts (`offline`, `private`, `vault`, `collection`, `inventory`, `tracker`, `home`, `gear`, `place`, `subscription`, `table`, `chart`, `formula`), while `es-MX` adds a second 99-byte U.S. storefront index covering boards, spreadsheets, budgets, warranties, clients, and mobile barcode continuity (`catalog`, `board`, `spreadsheet`, `csv`, `budget`, `bill`, `warranty`, `asset`, `client`, `crm`, `barcode`, `isbn`, `book`, `recipe`, `widget`).
- **Zero Duplication Rule:** Apple indexes Title + Subtitle + Keywords together. Every token and singular/plural stem already present in the Title (`curio`, `database`, `organizer`) and Subtitle (`projects`, `lists`, `maps`, `sync`) is strictly omitted from both Keywords fields so every byte earns net-new search combinations (`198` net-new UTF-8 bytes across `28` distinct stems).
- **Guideline 2.3.7 Trademark Safety:** Zero competitor app names or third-party trademarks appear in Title, Subtitle, or Keywords.
- **Singular & Comma-Compact Formatting:** Comma-separated with zero spaces (`offline,private,vault,...`), using singular stems that match singular and plural English App Store queries automatically.

### 7-Slide Mac Screenshot Set & Creative Assets (`AppStoreConnectScreenshots/` — Opaque RGB)

#### A. Mac Desktop Display (`AppStoreConnectScreenshots/macOS-Mac-2880x1800/`, `2880 × 1800`)

| Slide | Filename | Story & Feature Focus |
|---|---|---|
| **1** | `01_Organize_Everything_Locally.png` | Three-column Mac workspace showcasing `Home & Gear`, `Favorite Places`, `Subscriptions`, `Projects`, and `Private Vault` |
| **2** | `02_Six_Views_One_Click.png` | Switch any collection between `List`, `Gallery`, `Map` (Apple Maps), `Table`, `Board`, and `Charts` |
| **3** | `03_Custom_Fields_And_Structure.png` | `25 field types`, repeating groups, and smart rules that show or hide fields automatically |
| **4** | `04_Linked_Items_And_Live_Totals.png` | Connected items across projects, receipts, and gear with backlinks, summary totals, and `62 built-in formula functions` |
| **5** | `05_Charts_And_Spreadsheets.png` | Interactive `Charts`, sortable `Table` view, two-way copy/paste with Apple Numbers & Excel, and open `CSV`/`Markdown`/`JSON` |
| **6** | `06_Private_QR_Device_Sync.png` | Pair `Mac, iPhone, and iPad` with a quick QR scan—no account required |
| **7** | `07_Offline_And_TouchID_Vault.png` | `Offline Mode` on by default (`Data Not Collected`), GPS-stripped photos, `Touch ID` locked collections, and encrypted `.curioarchive` backups |

#### B. App Store Creative Assets (`AppStoreConnectScreenshots/Creative-Assets/`)

| Placement | Aspect & Canvas | Art Safe Area | Asset Filenames |
|---|---|---|---|
| **Product Page Header** | `21:9` (`3840 × 1646`) | `1646 × 661` | `iOS_Product_Page_Header_3840x1646.png`, `iOS_Product_Page_Header_Poster_3840x1646.png`, `iOS_Product_Page_Header_3840x1646_60fps.mp4` / `.mov` |
| **Search Results** | `3:2` (`3840 × 2560`) | `2168 × 1030` | `iOS_Search_Results_3840x2560.png`, `iOS_Search_Results_Poster_3840x2560.png`, `iOS_Search_Results_3840x2560_60fps.mp4` / `.mov` |

---

## 2. Full Mac App Store Description (`1,865 / 4,000` characters)

```text
Curio is a private, local-first home for everything that’s important to you—from home gear, favorite places, and recurring bills to active projects and personal vaults. Built natively for Mac, iPhone, and iPad with no accounts, no cloud servers, and no subscriptions.

SIX WAYS TO SEE YOUR STUFF
• Spacious three-column workspace on Mac and iPad, paired with a clean four-tab layout on iPhone.
• Switch between 6 views—List, Gallery, Map (Apple Maps), Table, Board, and Charts—with instant search and in-place editing.

SHAPED AROUND WHAT YOU TRACK
• 25 field types—text, photos, currencies, ratings, dates, checkboxes, map addresses, passwords, code blocks, repeating groups, and smart rules that show or hide fields automatically.

CONNECTED ITEMS & LIVE TOTALS
• Link items across collections—like tasks to projects or receipts to gear—with automatic two-way backlinks and summary totals.
• 62 built-in formula functions handle budgets, renewals, and countdowns.

QUICK CAPTURE, SPREADSHEETS & SHORTCUTS
• Save Web Clips and images via the Save to Curio Share Sheet, auto-fill catalogs offline, and scan barcodes on iPhone and iPad.
• Copy and paste two-way with Apple Numbers and Excel, pin interactive Widgets, and automate with 52 Apple Shortcuts actions.
• Import and export open CSV, Markdown, JSON, and encrypted .curioarchive backups.

PRIVATE BY DEFAULT & QR DEVICE SYNC
• Offline Mode is on by default (Data Not Collected) and strips GPS metadata from imported photos.
• Lock sensitive collections with Touch ID or Face ID, and pair Mac, iPhone, and iPad with a quick QR scan—no account required.

SIMPLE ONE-TIME PRICING
• Curio Free ($0 forever): unlimited collections, up to 100 items per collection, every feature unlocked.
• Curio Pro ($12.99 one-time): single Universal Purchase across Mac, iPhone, and iPad with Family Sharing—zero subscriptions.
```

---

## 3. Custom Product Pages (CPPs) Strategy — 5 Mac Storefronts

Each Custom Product Page pairs 1-to-1 with a live use-case page on `https://curiodb.app` and uses standardized vocabulary (`items`, `25 field types`, `62 built-in formula functions`, `52 Apple Shortcuts actions`, `Mac, iPhone, and iPad`).

### CPP 1: Projects, Spreadsheets & Shortcuts
- **Internal Name:** `Mac CPP 1 — Projects, Linked Items, Formulas & Shortcuts`
- **PPID Slug:** `?ppid=research-and-projects`
- **Website Pair:** `https://curiodb.app/for/research-and-projects.html`
- **Target Keywords:** `project database mac`, `client organizer mac`, `apple shortcuts database`, `spreadsheet database`, `project tracker mac`, `research organizer mac`
- **Custom Promotional Text (`157 / 170` chars):**
  `25 field types, 62 formula functions, two-way linked items, 52 Apple Shortcuts actions, Numbers & Excel copy/paste, and QR sync across Mac, iPhone, and iPad.`
- **Recommended Frame Lead (`AppStoreConnectScreenshots/macOS-Mac-2880x1800/`):**
  `04_Linked_Items_And_Live_Totals.png` → `05_Charts_And_Spreadsheets.png` → `02_Six_Views_One_Click.png` → `06_Private_QR_Device_Sync.png`

### CPP 2: Home & Gear Inventory
- **Internal Name:** `Mac CPP 2 — Home & Gear Inventory, Warranties & Insurance CSVs`
- **PPID Slug:** `?ppid=home-inventory`
- **Website Pair:** `https://curiodb.app/for/home-inventory.html`
- **Target Keywords:** `home inventory mac`, `asset tracker mac`, `gear tracker`, `warranty tracker`, `receipt organizer mac`, `home appliance database`
- **Custom Promotional Text (`159 / 170` chars):**
  `Track home gear, serial numbers, receipts, and warranties on Mac, iPhone, and iPad. Strip photo GPS metadata and export clean insurance CSVs in a single click.`
- **Recommended Frame Lead (`AppStoreConnectScreenshots/macOS-Mac-2880x1800/`):**
  `01_Organize_Everything_Locally.png` → `03_Custom_Fields_And_Structure.png` → `05_Charts_And_Spreadsheets.png` → `07_Offline_And_TouchID_Vault.png`

### CPP 3: Subscriptions, Budgets & Touch ID Vaults
- **Internal Name:** `Mac CPP 3 — Offline Mode, Touch ID Vaults & Subscription Tracker`
- **PPID Slug:** `?ppid=subscriptions-and-vaults`
- **Website Pair:** `https://curiodb.app/security.html` & `https://curiodb.app/for/subscriptions-and-vaults.html`
- **Target Keywords:** `offline database mac`, `local organizer mac`, `private vault mac`, `touch id organizer`, `subscription tracker mac`, `bill renewal tracker`
- **Custom Promotional Text (`156 / 170` chars):**
  `Offline Mode is on by default and collects zero data. Track recurring bills without a bank login, lock vaults with Touch ID, and sync privately via QR scan.`
- **Recommended Frame Lead (`AppStoreConnectScreenshots/macOS-Mac-2880x1800/`):**
  `07_Offline_And_TouchID_Vault.png` → `05_Charts_And_Spreadsheets.png` → `06_Private_QR_Device_Sync.png` → `01_Organize_Everything_Locally.png`

### CPP 4: Books, Media & Personal Collections
- **Internal Name:** `Mac CPP 4 — Books, Media, Offline Catalogs & Visual Galleries`
- **PPID Slug:** `?ppid=vinyl-and-books`
- **Website Pair:** `https://curiodb.app/for/vinyl-and-books.html`
- **Target Keywords:** `book catalog mac`, `collection organizer mac`, `movie database mac`, `media tracker`, `library organizer`, `hobby catalog mac`
- **Custom Promotional Text (`157 / 170` chars):**
  `Organize books, films, and personal collections across Mac, iPhone, and iPad. Auto-fill offline, scan barcodes on iPhone, and own Curio Pro with one payment.`
- **Recommended Frame Lead (`AppStoreConnectScreenshots/macOS-Mac-2880x1800/`):**
  `02_Six_Views_One_Click.png` → `01_Organize_Everything_Locally.png` → `06_Private_QR_Device_Sync.png` → `05_Charts_And_Spreadsheets.png`

### CPP 5: Favorite Places, Tasting Logs & Hobbies
- **Internal Name:** `Mac CPP 5 — Favorite Places on Apple Maps, Tasting Logs & Hobbies`
- **PPID Slug:** `?ppid=places-and-collections`
- **Website Pair:** `https://curiodb.app/for/tasting-journals.html` & `https://curiodb.app/for/watches-and-hobbies.html`
- **Target Keywords:** `favorite places map mac`, `coffee log app`, `travel places organizer`, `tasting journal mac`, `hobby database mac`
- **Custom Promotional Text (`156 / 170` chars):**
  `Pin favorite places on Apple Maps, keep recipes and tasting notes, and shape custom collections with 25 field types, repeating groups, and smart visibility.`
- **Recommended Frame Lead (`AppStoreConnectScreenshots/macOS-Mac-2880x1800/`):**
  `02_Six_Views_One_Click.png` → `03_Custom_Fields_And_Structure.png` → `01_Organize_Everything_Locally.png` → `05_Charts_And_Spreadsheets.png`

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

### Mac App Review Notes (Paste into App Store Connect → macOS `v2.9.1` App Review Information)
```text
Curio 2.9.1 is a local-first personal database and organizer for Mac (Universal Purchase with Curio for iPhone and iPad under bundle ID com.curiodb.app). No account, login, or external server is required.

1. Testing Curio Free vs. Curio Pro Universal IAP (com.curiodb.app.pro.lifetime):
   - Starter collections load automatically on first launch so you can explore all 25 field types, Repeating Groups, Conditional Visibility, Apple Maps, Swift Charts, and linked items immediately.
   - Curio Free includes unlimited collections and up to 100 items per collection with every feature unlocked.
   - To test the StoreKit 2 In-App Purchase screen immediately: click the Settings gear icon in the top-left toolbar (or press Command-Comma) -> select "Curio Pro" -> click "Unlock Lifetime Pro — $12.99" (or "Restore Purchase").

2. Testing Offline Catalog Packs & Optional Online Catalog Auto-Fill:
   - Offline Mode is ON by default (0 outbound connections on launch).
   - Built-in Offline Catalog Packs allow instant local catalog auto-fill even while Offline Mode stays ON. Invoking online HTTPS catalog providers prompts for explicit user consent first.

3. Testing Local Wi-Fi Peer Sync (Bonjour _curiosync._tcp) & Encrypted Transports:
   - Open Settings -> Privacy & Security -> Linked Devices & QR Sync -> click "Show Pairing Code" to generate a local pairing QR code (or paste a pairing URI).
   - On macOS App Sandbox, com.apple.security.network.server is used solely for Network.framework NWListener (_curiosync._tcp) when the user enables Local Wi-Fi & Hotspot Peer Sync between their own linked Mac, iPhone, and iPad devices.

4. Touch ID Vaults & Local Diagnostics:
   - Touch ID collection locks ("Protect with password / Touch ID") and RAM-only passphrases are completely optional. Local Diagnostics uses Apple MetricKit strictly on-device; zero telemetry is ever uploaded.
```

---

## 5. Mac Product Page Optimization (PPO) A/B Experiment Plan (`v2.9.1`)

- **Primary Metric:** Impression-to-Install Conversion Rate (`CVR`) on Mac App Store Search + Browse traffic.
- **Hypothesis:** Promoting multi-device QR continuity (`06_Private_QR_Device_Sync.png`) or Touch ID zero-cloud privacy (`07_Offline_And_TouchID_Vault.png`) into Slide 2 right after the three-column workspace hero increases install CVR by `>= 8%` relative MDE over leading with the six-views switcher second.
- **Variants (`33.3% / 33.3% / 33.3%` equal split across the 7-slide Mac set):**
  - **Control:** `01_Organize_Everything_Locally.png` → `02_Six_Views_One_Click.png` → `03_Custom_Fields_And_Structure.png` → `04_Linked_Items_And_Live_Totals.png` → `05_Charts_And_Spreadsheets.png` → `06_Private_QR_Device_Sync.png` → `07_Offline_And_TouchID_Vault.png`.
  - **Treatment A (Device Sync Second):** `01_Organize_Everything_Locally.png` → `06_Private_QR_Device_Sync.png` → `02_Six_Views_One_Click.png` → `03_Custom_Fields_And_Structure.png` → `04_Linked_Items_And_Live_Totals.png` → `05_Charts_And_Spreadsheets.png` → `07_Offline_And_TouchID_Vault.png`.
  - **Treatment B (Touch ID Privacy Second):** `01_Organize_Everything_Locally.png` → `07_Offline_And_TouchID_Vault.png` → `06_Private_QR_Device_Sync.png` → `02_Six_Views_One_Click.png` → `03_Custom_Fields_And_Structure.png` → `04_Linked_Items_And_Live_Totals.png` → `05_Charts_And_Spreadsheets.png`.
- **Stopping Rule:** Fixed minimum horizon of `14` full days AND `>= 1,500` impressions per arm; evaluate at `90%` family-wise confidence with Holm-Bonferroni correction before human review and promotion.
