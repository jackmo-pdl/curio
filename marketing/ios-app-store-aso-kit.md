# Curio — iOS & iPadOS App Store ASO, Description & Custom Product Pages Kit (`v2.6.0`)

> **Release:** `v2.6.0` (Build `16` — Initial Universal iPhone & iPad Launch synced with Curio 2.6 for Mac)  
> **Platforms:** iOS 18.0+ & iPadOS 18.0+ (`TARGETED_DEVICE_FAMILY = "1,2"`, styled natively in iOS 27 Liquid Glass: 4-tab iPhone `TabView` + 3-column iPad `NavigationSplitView`)  
> **Bundle ID:** `com.curiodb.app` (Universal Purchase shared with Curio for Mac)  
> **Primary Category:** Productivity  
> **Secondary Category:** Business (or Utilities)  
> **Monetization:** Free Download (Unlimited collections, up to 100 documents/collection) + One-Time Universal Non-Consumable IAP (`com.curiodb.app.pro.lifetime` — **$12.99 USD**, unlocks iPhone, iPad & Mac with Apple Family Sharing, zero subscriptions)  
> **Privacy Nutrition Label:** **Data Not Collected** (`NSPrivacyTracking = false`, Offline Mode ON by default with `0` outbound packets on launch, zero third-party analytics or crash SDKs)

---

## 1. Default iOS & iPadOS Product Page Metadata (Character & Byte Validated)

| App Store Connect Field | Value | Length / Limit |
|---|---|---|
| **App Name (Title)** | `Curio: Database & Organizer` | `27 / 30` chars |
| **Subtitle** | `Inventory, Barcode & Mac Sync` | `29 / 30` chars |
| **Keywords (`en-US`)** | `offline,isbn,scanner,vault,collection,catalog,tracker,asset,book,vinyl,serial,sqlite,csv,table,list` | `99 / 100` UTF-8 bytes |
| **Bonus Secondary Locale (`es-MX` Keywords)** | `encrypted,project,gear,warranty,library,client,crm,kanban,sheet,spreadsheet,research,movie,local,db` | `99 / 100` UTF-8 bytes |
| **Promotional Text** | `Your private SQLite database on iPhone & iPad. Scan ISBNs and barcodes, lock vaults with Face ID, and sync with Mac via post-quantum QR encryption. Zero subscriptions.` | `167 / 170` chars |
| **Marketing URL** | `https://curiodb.app` | Valid HTTPS |
| **Support URL** | `https://curiodb.app/docs/` | Valid HTTPS |
| **Privacy Policy URL** | `https://curiodb.app/privacy.html` | Valid HTTPS |
| **Copyright** | `2026 Curio` | Valid |

### Mobile Keyword Architecture Notes
- **Mobile Search Intent Prioritization:** On iOS & iPadOS, high-converting search queries center on physical capture (`barcode`, `isbn`, `scanner`, `serial`), on-the-go asset/collection tracking (`inventory`, `collection`, `catalog`, `tracker`, `book`, `vinyl`, `gear`), private offline access (`offline`, `vault`, `encrypted`, `sqlite`, `local`), and desktop continuity (`mac`, `sync`). Placing `Inventory, Barcode & Mac Sync` in the 29-character Subtitle elevates `inventory`, `barcode`, `mac`, and `sync` to Subtitle ranking weight alongside `Curio`, `Database`, and `Organizer`.
- **Strict Zero-Duplication & Zero-Space Hygiene:** Neither `en-US` (`99 / 100` bytes) nor `es-MX` (`99 / 100` bytes) repeats any word or singular/plural stem from the Title (`curio`, `database`, `organizer`) or Subtitle (`inventory`, `barcode`, `mac`, `sync`), and the two keyword locales share zero overlapping tokens (`198` net-new UTF-8 bytes across `29` singular stems).
- **Guideline 2.3.7 Trademark Compliance:** Zero competitor app names or third-party brand marks are used in any metadata field.
- **High-Intent Mobile Query Matrix:** Indexes `barcode inventory`, `isbn book scanner`, `offline database`, `encrypted vault`, `mac database sync`, `vinyl catalog`, `home asset tracker`, `serial warranty tracker`, `sqlite table`, `ipad kanban organizer`, and `local crm`.

---

### 6-Frame Screenshot Storyboards (Matched to `visual-assets` Output Paths)

#### A. iPhone 6.9" Display (`marketing/screenshots/ios-iphone-6.9/` — `1320 × 2868` Opaque RGB, `hasAlpha: no`)
1. `01-ios-hero-collections.png`
   - **Headline:** *"Your personal database, now on iPhone."*
   - **Subcaption / Visual Focus:** iOS 27 Liquid Glass 4-tab workspace (`Collections`, `Pinned`, `Sync`, `Settings`) showing Client Projects, Studio Equipment, Personal Library, and Face ID Protected Vault counts.
2. `02-ios-qr-sync-safety.png`
   - **Headline:** *"Link with Mac via post-quantum QR sync."*
   - **Subcaption / Visual Focus:** Optical `curio-pair://v1` camera pairing, `XWingMLKEM768X25519` hybrid post-quantum key badge, linked MacBook Pro peer row, and verifiable 60-digit Safety Number sheet.
3. `03-ios-barcode-autofill.png`
   - **Headline:** *"Scan ISBNs and barcodes in one tap."*
   - **Subcaption / Visual Focus:** Live `VisionKit` optical viewfinder scanning an ISBN-13 / EAN / UPC barcode and auto-filling cover artwork, author/artist, and release year into a structured document.
4. `04-ios-privacy-faceid.png`
   - **Headline:** *"Offline by default. Locked with Face ID."*
   - **Subcaption / Visual Focus:** Zero-cloud Privacy & Security settings showing Offline Mode ON (`0` outbound packets), `AES-256-GCM` Face ID collection lock, 28-character Decryption Key, and App Switcher blur shield.
5. `05-ios-formulas-links.png`
   - **Headline:** *"22 field types, links, and live formulas."*
   - **Subcaption / Visual Focus:** Grouped Liquid Glass mobile document cards displaying relational backlinks, `{Link.Field}` AST formula outputs, Summary rollups, currency totals, and color-coded `Set` tags.
6. `06-ios-charts-views.png`
   - **Headline:** *"Lists, galleries, boards, and Swift Charts."*
   - **Subcaption / Visual Focus:** Interactive view switcher toggling between cover-art Gallery grid, Kanban status board, and native Swift Charts category replacement-value breakdowns.

#### B. iPad Pro 13" Display (`marketing/screenshots/ios-ipad-13/` — `2064 × 2752` Opaque RGB, `hasAlpha: no`)
1. `01-ipad-hero-collections.png`
   - **Headline:** *"Structured workspaces, built for iPad."*
   - **Subcaption / Visual Focus:** Full 3-column iPadOS 27 Liquid Glass `NavigationSplitView` showing Collections sidebar, searchable Document List with Summary card, and grouped Document Detail cards.
2. `02-ipad-qr-sync-safety.png`
   - **Headline:** *"Link with Mac via post-quantum QR sync."*
   - **Subcaption / Visual Focus:** iPad Sync Hub paired with Mac & iPhone, displaying Epoch status, `XWingMLKEM768X25519` device identity, Local Wi-Fi P2P toggle, and 60-digit Safety Numbers.
3. `03-ipad-barcode-autofill.png`
   - **Headline:** *"Scan ISBNs and barcodes in one tap."*
   - **Subcaption / Visual Focus:** iPad `VisionKit` barcode/ISBN scanner popover auto-filling structured library and studio asset fields alongside cover art.
4. `04-ipad-privacy-faceid.png`
   - **Headline:** *"Offline by default. Locked with Face ID."*
   - **Subcaption / Visual Focus:** iPad Privacy & Security pane highlighting Face ID / Touch ID `AES-256-GCM` locked collections, `"Keep on This Device Only"` toggle, GPS/EXIF photo scrubbing, and `.curioarchive` encrypted backups.
5. `05-ipad-formulas-links.png`
   - **Headline:** *"22 field types, links, and live formulas."*
   - **Subcaption / Visual Focus:** Side-by-side relational `Document` links, automatic `Inverse Relationship` backlinks, and live AST formula preview on iPad.
6. `06-ipad-charts-views.png`
   - **Headline:** *"Lists, galleries, boards, and Swift Charts."*
   - **Subcaption / Visual Focus:** Wide-canvas iPad Explorer showcasing multi-column lists, Kanban workflow lanes, and Swift Charts valuation analytics.

---

## 2. Full iOS & iPadOS App Store Description (`3,885 / 4,000` characters)

```text
Curio brings a fast, 100% local SQLite database and collection organizer natively to iPhone and iPad — styled in iOS 27 Liquid Glass with the exact same language, tools, and calm low-density design as Curio for Mac.

Catalog books and vinyl by scanning barcodes, walk rooms to photograph home or studio gear, manage client projects on iPad, and lock private documents behind Face ID — with zero accounts, zero cloud servers, zero telemetry, and zero subscriptions.

CRAFTED FOR IPHONE & IPAD WITH 1:1 MAC PARITY
• Adaptive Liquid Glass workspace: navigate with a clean 4-tab layout on iPhone (Collections, Pinned, Sync, Settings) and a full 3-column NavigationSplitView workspace on iPad.
• Familiar tools, zero clutter: identical Fields, Lists, Summary, Explorer (Table, Gallery, Board, and Swift Charts), and dedicated progressive-disclosure Settings subpages — searching thousands of documents in milliseconds with SQLite FTS5.

CAMERA BARCODE & ISBN AUTO-FILL
• Live VisionKit scanner: point your camera at any book ISBN, vinyl/CD EAN, or product UPC/Code-128 barcode to auto-fill cover art, creators, release years, and metadata in one tap from OpenLibrary, Google Books, Discogs, MusicBrainz, TMDB, iTunes, or Wikipedia.
• Privacy-first photo capture: attach cover art and gear photos via PhotosPicker with automatic GPS coordinate, camera serial, and EXIF timestamp stripping on import.

SIGNAL-INSPIRED POST-QUANTUM MAC SYNC
• Pair by QR code, not an account: link iPhone, iPad, and Mac in seconds via Scan QR Code or Show Pairing Code (curio-pair://v1) — neither Curio nor any server ever holds your keys.
• Hybrid post-quantum encryption: each device generates independent Ed25519 and XWingMLKEM768X25519 (ML-KEM-768 + X25519) keys in ThisDeviceOnly Keychain, verified on a dedicated 60-digit Safety Number page (5,200 SHA-512 rounds).
• Forward-secret & conflict-free: edits travel inside fixed-bucket (4 KB / 64 KB / 1 MB) LZFSE + AES-256-GCM padded envelopes with an HKDF-SHA256 chain ratchet and per-field Hybrid Logical Clock (HLC) Smart Merge — even after offline edits on both devices.
• Sync Transport & Options: sync over Local Wi-Fi or Hotspot P2P (_curiosync._tcp — active even while Internet Offline Mode stays ON) or an optional Blind Mailbox folder in Files (iCloud Drive ADP, Proton Drive, Syncthing, Dropbox, or NAS). Toggle "Keep on this device only" per collection and rotate epoch keys on Unlink.

22 FIELD TYPES, LINKS & LIVE FORMULAS
• Structured depth anywhere: Text, Rich/Long Text, Integer, Decimal, Currency, Checkbox, Rating, Date, Duration, List Item, Set, URL, Email, Phone, Color Swatch, Picture/Cover, and AES-256-GCM Encrypted Password.
• Connected documents & math: link Document and Documents across collections with automatic Inverse Relationship backlinks, Summary rollups, and live AST Formulas ({Link.Field}, LINK_SUM, IF, ROUND, DATE_DIFF).

ZERO-TRUST FACE ID VAULTS & LOCAL DIAGNOSTICS
• Offline Mode ON by default: zero outbound packets on launch and zero analytics SDKs.
• Protect with password / Face ID: locking a collection encrypts field values and MediaVault images on disk with AES-256-GCM and purges FTS5 tokens. Unlock via Face ID + your 28-character Decryption Key or a 600,000-round PBKDF2 RAM-only Passphrase.
• Mobile privacy shields: App Switcher blur shield ("Curio Protected"), 30-second expiring localOnly clipboard, SQLite PRAGMA secure_delete = ON, encrypted .curioarchive backups, and CSV/TSV/Markdown/JSON export.
• Local Diagnostics: MetricKit crash/hang reports are scrubbed of PII locally and inspected on a dedicated subpage before export.

ONE-TIME UNIVERSAL PURCHASE
• Free Forever: unlimited collections and up to 100 documents per collection with every feature unlocked.
• Curio Pro — Lifetime ($12.99 once): one Universal Purchase unlocks unlimited documents on iPhone, iPad, and Mac with Family Sharing.
```

---

## 3. iOS Custom Product Pages (CPPs) Strategy — 4 Mobile Storefronts

Each iOS Custom Product Page pairs 1-to-1 with a specialized landing page on `https://curiodb.app/product/*.html` and customizes Promotional Text (`<= 170` chars) plus Screenshot Frame Ordering from `marketing/screenshots/ios-iphone-6.9/` and `marketing/screenshots/ios-ipad-13/`.

### CPP 1: Power & Sync
- **Internal Name:** `iOS CPP 1 — Post-Quantum Mac Sync, Relational Links & Live Formulas`
- **PPID Slug:** `?ppid=ios-power-sync`
- **Website Pair:** `https://curiodb.app/product/ios-sync.html` (also supports `https://curiodb.app/product/automation-power.html` campaigns)
- **Target Search Ads / Campaign Keywords:** `mac sync database`, `relational database ipad`, `offline database sync`, `encrypted database iphone`, `local sqlite sync`
- **Custom Promotional Text (`163 / 170` chars):**
  `Pair iPhone, iPad, and Mac via post-quantum QR sync. 22 field types, live AST formulas, per-field HLC Smart Merge, 60-digit Safety Numbers, and zero cloud servers.`
- **Screenshot Order (`ios-iphone-6.9/` & `ios-ipad-13/`):**
  1. `02-ios-qr-sync-safety.png` / `02-ipad-qr-sync-safety.png` — *"Link with Mac via post-quantum QR sync."*
  2. `05-ios-formulas-links.png` / `05-ipad-formulas-links.png` — *"22 field types, links, and live formulas."*
  3. `01-ios-hero-collections.png` / `01-ipad-hero-collections.png` — *"Your personal database, now on iPhone."* / *"Structured workspaces, built for iPad."*
  4. `06-ios-charts-views.png` / `06-ipad-charts-views.png` — *"Lists, galleries, boards, and Swift Charts."*

### CPP 2: Mobile Inventory & Serials
- **Internal Name:** `iOS CPP 2 — Home & Studio Inventory, Barcode Serials & Warranties`
- **PPID Slug:** `?ppid=ios-inventory-serials`
- **Website Pair:** `https://curiodb.app/product/inventory-assets.html`
- **Target Search Ads / Campaign Keywords:** `home inventory iphone`, `equipment serial scanner`, `warranty tracker app`, `asset barcode scanner`, `studio gear organizer`
- **Custom Promotional Text (`159 / 170` chars):**
  `Walk rooms or studios with iPhone: scan serial barcodes, snap EXIF-scrubbed gear photos, track warranties, and sync replacement totals privately with your Mac.`
- **Screenshot Order (`ios-iphone-6.9/` & `ios-ipad-13/`):**
  1. `03-ios-barcode-autofill.png` / `03-ipad-barcode-autofill.png` — *"Scan ISBNs and barcodes in one tap."*
  2. `06-ios-charts-views.png` / `06-ipad-charts-views.png` — *"Lists, galleries, boards, and Swift Charts."*
  3. `01-ios-hero-collections.png` / `01-ipad-hero-collections.png` — *"Your personal database, now on iPhone."* / *"Structured workspaces, built for iPad."*
  4. `02-ios-qr-sync-safety.png` / `02-ipad-qr-sync-safety.png` — *"Link with Mac via post-quantum QR sync."*

### CPP 3: Zero-Cloud Face ID Vault
- **Internal Name:** `iOS CPP 3 — Offline SQLite, Face ID AES-256-GCM Vault & Zero Telemetry`
- **PPID Slug:** `?ppid=ios-privacy-vault`
- **Website Pair:** `https://curiodb.app/product/privacy-vault.html`
- **Target Search Ads / Campaign Keywords:** `offline vault iphone`, `private database app`, `face id organizer`, `local first notes database`, `zero cloud tracker`
- **Custom Promotional Text (`161 / 170` chars):**
  `Offline Mode ON by default with zero telemetry. Lock collections behind Face ID and AES-256-GCM encryption, blur the App Switcher, and hold your own 28-char key.`
- **Screenshot Order (`ios-iphone-6.9/` & `ios-ipad-13/`):**
  1. `04-ios-privacy-faceid.png` / `04-ipad-privacy-faceid.png` — *"Offline by default. Locked with Face ID."*
  2. `02-ios-qr-sync-safety.png` / `02-ipad-qr-sync-safety.png` — *"Link with Mac via post-quantum QR sync."*
  3. `01-ios-hero-collections.png` / `01-ipad-hero-collections.png` — *"Your personal database, now on iPhone."* / *"Structured workspaces, built for iPad."*
  4. `05-ios-formulas-links.png` / `05-ipad-formulas-links.png` — *"22 field types, links, and live formulas."*

### CPP 4: Books, Vinyl & Barcode Scanner
- **Internal Name:** `iOS CPP 4 — Camera ISBN & Vinyl Barcode Auto-Fill Catalog`
- **PPID Slug:** `?ppid=ios-books-barcode`
- **Website Pair:** `https://curiodb.app/product/collectors.html`
- **Target Search Ads / Campaign Keywords:** `isbn book scanner`, `vinyl collection scanner`, `book library catalog`, `movie collection tracker`, `media barcode app`
- **Custom Promotional Text (`158 / 170` chars):**
  `Point your iPhone camera at any book ISBN or vinyl barcode for 1-tap catalog auto-fill. Browse cover galleries offline and sync seamlessly with Curio for Mac.`
- **Screenshot Order (`ios-iphone-6.9/` & `ios-ipad-13/`):**
  1. `03-ios-barcode-autofill.png` / `03-ipad-barcode-autofill.png` — *"Scan ISBNs and barcodes in one tap."*
  2. `06-ios-charts-views.png` / `06-ipad-charts-views.png` — *"Lists, galleries, boards, and Swift Charts."*
  3. `01-ios-hero-collections.png` / `01-ipad-hero-collections.png` — *"Your personal database, now on iPhone."* / *"Structured workspaces, built for iPad."*
  4. `05-ios-formulas-links.png` / `05-ipad-formulas-links.png` — *"22 field types, links, and live formulas."*

---

## 4. Universal Purchase In-App Purchase Table (`com.curiodb.app.pro.lifetime`)

| IAP Field | Value | Validation |
|---|---|---|
| **Reference Name** | `Curio Pro - Lifetime` | Shared Universal Purchase under `com.curiodb.app` |
| **Product ID** | `com.curiodb.app.pro.lifetime` | Identical across iOS, iPadOS & macOS (`CurioProStore`) |
| **Type** | **Non-Consumable** (Universal) | Buy once on iPhone, iPad, or Mac — unlocks all platforms |
| **Price Schedule** | **$12.99 USD** (auto-equalized across 175 storefronts) | One-time payment, zero subscriptions |
| **Family Sharing** | **Turn ON** | Supported via `transaction.ownershipType == .familyShared` |
| **Promotional Image** | `marketing/screenshots/iap-curio-pro-1024x1024.png` | `PurchaseIntent.intents` listener enabled |
| **Display Name (`en-US`)** | `Curio Pro - Lifetime` | `20 / 30` chars |
| **Description (`en-US`)** | `Unlimited documents on Mac, iPhone & iPad.` | `42 / 45` chars (strictly ≤ 45 limit) |

### iOS & iPadOS App Review Notes (Paste into App Store Connect → iOS `v2.6.0` App Review Information)
```text
Curio 2.6 for iPhone & iPad is a native local-first SQLite database and collection organizer (Universal Purchase with Curio for Mac under com.curiodb.app). No account, login, or server is required.

1. Testing Free Tier vs. Universal Lifetime Pro IAP (com.curiodb.app.pro.lifetime):
   - Starter collections load automatically on first launch so you can test all 22 field types, relational links, live formulas, Galleries, Kanban Boards, and Swift Charts right away.
   - Free Tier includes unlimited collections and up to 100 documents per collection with all features unlocked.
   - To test the StoreKit 2 In-App Purchase screen immediately: open the "Settings" tab -> tap "Curio Pro" -> tap "Unlock Lifetime Pro — $12.99" (or "Restore Purchase").

2. Testing Camera ISBN/Barcode Auto-Fill (Including Simulator / No-Barcode Fallback):
   - Offline Mode is ON by default (0 outbound packets on launch). When invoking Catalog Auto-Fill for the first time, Curio asks explicit permission before querying public HTTPS catalog APIs (OpenLibrary, Discogs, TMDB, iTunes, Wikipedia).
   - Inside any collection, tap "+" -> "Scan ISBN / Barcode". On a physical iPhone/iPad with camera permission granted, VisionKit DataScannerViewController scans EAN-13, EAN-8, UPC-E, and Code-128 barcodes live.
   - Simulator / Manual Fallback: Beneath the camera card, use the "OR ENTER ISBN / QUERY" text field, enter "9780441172719" (Dune), and tap "Look Up Catalog" to test full catalog auto-fill without a physical barcode or camera.

3. Testing Post-Quantum QR Device Sync (Including Simulator / Manual URI Fallback):
   - Open the "Sync" tab (or Settings -> Privacy & Security -> Linked Devices & QR Sync). Tap "Show Pairing Code" to generate an optical curio-pair://v1 QR code locally using CoreImage CIQRCodeGenerator, or tap "Scan QR Code".
   - Simulator / Manual URI Fallback: Inside the QR scanner sheet, use the "OR PASTE PAIRING URI" field and "Link Device" button to paste a curio-pair://v1 URI generated on another device/Mac without needing live camera access.

4. Face ID & Local Diagnostics:
   - Face ID ("Protect with password / Face ID"), the 28-character Decryption Key, and the RAM-only Passphrase in Settings -> Privacy & Security are completely optional.
   - Local Diagnostics (Settings -> Privacy & Security -> Local Diagnostics) records Apple MetricKit crash/hang reports strictly locally and displays the PII-scrubbed plain text on its own subpage for user inspection; zero telemetry is ever uploaded.
```

---

## 5. iOS Product Page Optimization (PPO) A/B Experiment Plan

Per Apple App Store Connect PPO best practices (predefined metric, eligible traffic, minimum detectable effect, horizon, multiple-variant correction, and stopping rule):
- **Primary Metric:** Impression-to-Install Conversion Rate (`CVR`) on iOS & iPadOS App Store Search traffic.
- **Hypothesis:** Mobile searchers arriving on queries like `barcode inventory`, `isbn scanner`, and `book catalog` convert at a higher rate (`>= 10%` relative MDE) when Frame 2 highlights 1-tap physical camera capture (`03-ios-barcode-autofill.png`) ahead of Mac QR Sync (`02-ios-qr-sync-safety.png`), or when privacy-first searchers see Face ID zero-cloud locks (`04-ios-privacy-faceid.png`) in Frame 2.
- **Variants (`33.3% / 33.3% / 33.3%` equal split across iPhone 6.9" & iPad 13" sets):**
  - **Control (Sync-Forward Default):** `01-hero-collections` → `02-qr-sync-safety` → `03-barcode-autofill` → `04-privacy-faceid` → `05-formulas-links` → `06-charts-views`.
  - **Treatment A (Camera Barcode Second):** `01-hero-collections` → `03-barcode-autofill` → `02-qr-sync-safety` → `04-privacy-faceid` → `05-formulas-links` → `06-charts-views`.
  - **Treatment B (Face ID Zero-Cloud Vault Second):** `01-hero-collections` → `04-privacy-faceid` → `03-barcode-autofill` → `02-qr-sync-safety` → `05-formulas-links` → `06-charts-views`.
- **Stopping Rule & Statistical Guardrails:** Run for a fixed minimum horizon of `14` full days (two complete weekday/weekend cycles) AND `>= 2,000` impressions per arm; evaluate at `90%` family-wise confidence using Holm-Bonferroni correction across the two treatments before human sign-off and promotion to the Default Product Page.
