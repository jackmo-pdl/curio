# Curio 2.6 — Unified Brand, Encryption & Cross-Platform Messaging Guide (`v2.6.0`)

This canonical copy and architecture reference keeps every Curio storefront, website landing page, changelog, press kit, and review note aligned on facts, tone, pricing, and cryptographic guarantees across **Mac**, **iPhone**, and **iPad**.

---

## 1. Canonical Release & Brand Facts (`v2.6.0`, Build `16`)

| Attribute | Canonical Value |
|---|---|
| **Product Name** | **Curio** (`Curio 2.6` / `v2.6.0`, Build `16`) |
| **App Store Title** | `Curio: Database & Organizer` |
| **Bundle Identifier** | `com.curiodb.app` (Universal Purchase across macOS, iOS & iPadOS) |
| **Supported Platforms** | **macOS 15.0+** (Universal Apple Silicon Native) · **iOS 18.0+** · **iPadOS 18.0+** |
| **Design Language** | Native macOS & iOS 27 **Liquid Glass** (strict separation of floating functional glass controls and calm, legible grouped content cards) |
| **Free Tier** | **Free Forever** — unlimited collections & nested sub-collections, up to **100 documents per collection**, **100% of features unlocked** (including QR sync, Face ID/Touch ID vaults, Swift Charts, and Siri Shortcuts) |
| **Pro Unlock** | **Curio Pro — Lifetime (`$12.99 USD` one-time)** · `com.curiodb.app.pro.lifetime` (Universal App Store Purchase unlocks Mac, iPhone & iPad with Apple Family Sharing; Direct `.dmg` uses offline-verifiable `Ed25519` `CURIO1.…` Keychain license key) |
| **Subscriptions / Upsells** | **Zero** recurring subscriptions, cloud storage tiers, AI token meters, or nag screens |
| **Default Network Posture** | **Offline Mode ON by default** (`0` outbound HTTP/DNS packets on launch; verifiable in Little Snitch / LuLu) |
| **Privacy Nutrition Label** | **Data Not Collected** (`NSPrivacyTracking = false`, zero analytics SDKs, zero remote crash uploaders) |

### Editorial Voice & 1:1 Cross-Platform Parity Principles
1. **Calm Apple-Native Craft & Low-Density Progressive Disclosure:** Write like an Apple first-party studio release note — crisp verbs, concrete nouns, generous breathing room, and zero wall-of-text footers. Both the Mac and iOS apps share the same low-density interface discipline: clean single-purpose rows on primary screens, with deeper explanations (`Linked Devices & QR Sync`, `Vault Decryption Key`, `Outbound Network Activity`, `Local Diagnostics`, `Verifiable Privacy Proof`, `Quick Guide`) living on dedicated subpages.
2. **Exact 1:1 Mac & iOS Verbiage:** Always use identical terminology across macOS, iOS, and iPadOS — **`Document` / `Documents`** (`New document`, `Edit document`, `Delete document`, `Up to 100 documents per collection` — never `Record`/`Records`), **`Pinned`** (`Pin`, `Unpin`, `Pinned` — never `Favorites`), **`Fields`**, **`Lists`**, **`Summary`**, **`Explorer`** (`Table`, `Gallery`, `Board`, `Charts`), `"Protect with password / Touch ID"` ↔ `"Protect with password / Face ID"`, `"Keep on this device only"`, `"Auto fill from online catalog"`, and identical `Settings` groups (`Spreadsheets, Import & Export`, `Siri & Apple Shortcuts`, `URL & Automation`, `Catalog API Keys`, `Lists`, `Privacy & Security`, `Storage Usage`, `Curio Pro`, `Quick Guide`).
3. **Verifiable Proof Over Vague Promises:** Never say *"military-grade encryption"* or *"we take your privacy seriously."* Name the exact primitive and how the user can verify it (`AES-256-GCM` with `collectionID:fieldID` AAD, `XWingMLKEM768X25519`, `PRAGMA secure_delete = ON`, `0` packets in Little Snitch).
4. **Everyday Approachability + Technical Depth:** Pair plain-English outcomes first (*"Pair your Mac and iPhone by scanning a QR code — no account needed"*) with exact technical architecture second for researchers and engineers.

---

## 2. Word-Count Validated Elevator Pitches

### 15-Word Pitch (`15` words — Bios, Social Profiles, Directory Taglines)
> Curio is a local-first database for Mac, iPhone, and iPad with zero-cloud post-quantum QR sync.

### 50-Word Pitch (`50` words — Newsletter Blurbs, Product Hunt, Press Summaries)
> Curio is a native Liquid Glass personal database for Mac, iPhone, and iPad. Organize projects, studio gear, books, and encrypted vaults locally in SQLite with 22 field types, live formulas, camera barcode auto-fill, and Signal-inspired post-quantum QR sync. Free forever up to 100 documents per collection, or $12.99 once everywhere.

### 100-Word Pitch (`100` words — Press Releases, Podcast Reads, Launch Announcements)
> Curio is a fast, local-first database and collection organizer built natively in Liquid Glass with identical design and terminology across Mac, iPhone, and iPad. Structure client projects, studio gear, books, vinyl, and private documents in an auditable on-device SQLite workspace featuring 22 field types, relational backlinks, live AST formulas, Explorer Swift Charts, Siri Shortcuts, and camera barcode auto-fill. Offline Mode is enabled by default with zero accounts, servers, or telemetry. Lock collections behind Touch ID or Face ID with AES-256-GCM keys, sync via Signal-inspired post-quantum QR encryption, and start free forever, or unlock Universal Lifetime Pro everywhere for $12.99 once.

---

## 3. Cross-Platform Feature Matrix: Mac vs. iPhone vs. iPad (`v2.6.0`)

| Capability | Curio for Mac (`macOS 15.0+`) | Curio for iPhone (`iOS 18.0+`) | Curio for iPad (`iPadOS 18.0+`) |
|---|---|---|---|
| **Primary Navigation** | 3-Column Master–List–Detail Liquid Glass workspace + unified `46pt` top bar (`⌘K` global search) | 4-Tab Liquid Glass `TabView` (`Collections`, `Pinned`, `Sync`, `Settings`) + calm subpage `NavigationStack` | 3-Column `NavigationSplitView` in Regular width + adaptive 4-tab layout in Compact split/Slide Over |
| **1:1 Collection Tools & Views** | `Fields`, `Lists`, `Summary`, and 120Hz `Explorer` (`Table` `⌘1`, `Gallery` `⌘2`, `Board` `⌘3`, `Charts`) | Identical `Fields`, `Lists`, `Summary`, and `Explorer` (`Table`, `Gallery`, `Board`, `Charts`) | Identical `Fields`, `Lists`, `Summary`, and wide-canvas `Explorer` (`Table`, `Gallery`, `Board`, `Charts`) |
| **Database & Search Engine** | Shared `CurioCore` normalized SQLite3 + instant `FTS5` full-text index | Shared `CurioCore` normalized SQLite3 + instant `FTS5` full-text index | Shared `CurioCore` normalized SQLite3 + instant `FTS5` full-text index |
| **22 Structured Field Types** | Full authoring & inspection (`Text` through `Formula`, `Summary`, `Inverse Relationship`, `Encrypted Password`) | Full authoring, inline `Lists` picklists, relational `Document` picker & live AST formula evaluation | Full authoring, inline `Lists` picklists, relational `Document` picker & live AST formula evaluation |
| **Catalog Auto-Fill** | `⌘K` Command Palette (`OpenLibrary`, `Google Books`, `Discogs`, `MusicBrainz`, `TMDB`, `iTunes`, `Wikipedia`, Custom HTTPS JSON) | **Live `VisionKit` Camera Scanner** (`EAN-13`, `EAN-8`, `UPC-E`, `Code-128` ISBN/barcode) + manual query lookup | **Live `VisionKit` Camera Scanner** (`EAN-13`, `EAN-8`, `UPC-E`, `Code-128` ISBN/barcode) + manual query lookup |
| **Photo & Media Capture** | Drag-and-drop / Finder import into content-addressed `MediaVault` with automatic GPS/EXIF stripping | Native `PhotosPicker` capture/import with automatic GPS coordinate, camera serial & EXIF timestamp stripping | Native `PhotosPicker` capture/import with automatic GPS coordinate, camera serial & EXIF timestamp stripping |
| **At-Rest Vault Locks** | `"Protect with password / Touch ID"` + 28-char Decryption Key OR 600k-round `PBKDF2` RAM-only Passphrase; `⌃⌘L` instant lock | `"Protect with password / Face ID"` + 28-char Decryption Key OR 600k-round `PBKDF2` RAM-only Passphrase | `"Protect with password / Face ID"` (or Touch ID) + 28-char Decryption Key OR 600k-round `PBKDF2` RAM-only Passphrase |
| **Screen & Clipboard Shields** | Optional `NSWindow.sharingType = .none` screen-recording block, inactive blur, 30s concealed clipboard | App Switcher blur shield (`"Curio Protected"`) & 30s expiring `UIPasteboard.localOnly` secret copies | App Switcher blur shield (`"Curio Protected"`) & 30s expiring `UIPasteboard.localOnly` secret copies |
| **Post-Quantum QR Sync** | `Linked Devices & QR Sync` (`Show Pairing Code` / URI pair, dedicated 60-digit Safety Number subpage, `Sync Transport & Options`) | `Sync` tab & `Linked Devices & QR Sync` (`Scan QR Code` / `Show Pairing Code`, Safety Number subpage, `Sync Transport & Options`) | `Sync` tab & `Linked Devices & QR Sync` (`Scan QR Code` / `Show Pairing Code`, Safety Number subpage, `Sync Transport & Options`) |
| **Settings Architecture** | Calm Apple System Settings groups (`Spreadsheets, Import & Export`, `Siri & Apple Shortcuts`, `Privacy & Security`, `Quick Guide`, etc.) | Exact 1:1 Settings groups & separate progressive-disclosure subpages matching Mac | Exact 1:1 Settings groups & separate progressive-disclosure subpages matching Mac |
| **Import, Export & Backups** | CSV, TSV, Markdown, JSON, two-way Numbers/Excel upsert (`⇧⌘C` / `⌥⌘V`) & encrypted `.curioarchive` | CSV, TSV, Markdown, JSON export/import & passphrase-encrypted `.curioarchive` backup/restore | CSV, TSV, Markdown, JSON export/import & passphrase-encrypted `.curioarchive` backup/restore |
| **Automation & Local API** | 12 Siri & Apple Shortcuts (`AppIntents`), `curio://` deep links, opt-in `127.0.0.1` HMAC-SHA256 JSON Data Bridge | `Siri & Apple Shortcuts` & `URL & Automation` subpages (`curio://`, `curio-pair://`) synced with Mac | `Siri & Apple Shortcuts` & `URL & Automation` subpages (`curio://`, `curio-pair://`) synced with Mac |
| **Local Diagnostics** | `MetricKit` crash/hang capture + PII-scrubbed dedicated `Local Diagnostics` subpage (zero auto-upload) | `MetricKit` crash/hang capture + PII-scrubbed dedicated `Local Diagnostics` subpage (zero auto-upload) | `MetricKit` crash/hang capture + PII-scrubbed dedicated `Local Diagnostics` subpage (zero auto-upload) |
| **Universal Pro Licensing** | Mac App Store Universal IAP (`$12.99`, Family Sharing) OR Direct `.dmg` `CURIO1.…` offline license key | Included automatically in `$12.99` Universal App Store IAP (+ Apple Family Sharing) | Included automatically in `$12.99` Universal App Store IAP (+ Apple Family Sharing) |

---

## 4. Security, Encryption & Diagnostics Talking Points (Plain-English ↔ Technical Proof)

Use the left column for mainstream App Store / landing-page headlines and the right column for security researchers, press briefings, and technical documentation.

### A. Air-Gap Posture & Network Transparency
- **Plain-English Copy:** *"Silent on the network from the moment you open it. Curio ships with Offline Mode turned ON by default — zero sign-up screens, zero background pings, and zero analytics."*
- **Technical Architecture:** `NetworkBoundaryGuard.secureFetch` enforces an application-wide offline lockdown at the lowest socket boundary (`isOfflineModeEnabled = true` on first launch), emitting `0` outbound HTTP or DNS packets (independently verifiable in Little Snitch, LuLu, or `tcpdump`). Online Catalog Auto-Fill uses ephemeral, cookie-free HTTPS sessions with RFC 1918 / loopback SSRF blocking only after explicit user consent, logged transparently in a clearable local Outbound Network Activity Log.

### B. True At-Rest Cryptographic Vaults & Key Custody
- **Plain-English Copy:** *"Locking a collection doesn't just hide a window — it encrypts your records and cover images on disk with a key only you possess."*
- **Technical Architecture:** Locked collections encrypt every `document_values` cell and `MediaVault` thumbnail on disk using Apple CryptoKit `AES-256-GCM` bound to `(collectionID, fieldID)` Authenticated Additional Data (AAD) to prevent cross-row ciphertext replay, while purging all plaintext tokens from `documents_fts` and running SQLite `PRAGMA secure_delete = ON` so deleted B-tree pages are zero-filled immediately. Users choose between a **256-bit Zero-Knowledge Vault Key** formatted as a 28-character Crockford Base32 Decryption Key (`CURIO-XXXX-XXXX-XXXX-XXXX-XXXX-XXXX`) unwrapped via Touch ID / Face ID in `kSecAttrAccessibleWhenUnlockedThisDeviceOnly` Keychain, or a **600,000-iteration `PBKDF2-HMAC-SHA256` Master Passphrase** held strictly in volatile RAM and zeroed immediately on lock or quit. Workspace backups export as passphrase-encrypted `AES-256-GCM` `.curioarchive` files.

### C. Signal-Inspired Post-Quantum Multi-Device Sync
- **Plain-English Copy:** *"Sync between Mac, iPhone, and iPad by scanning a QR code — protected against both today's cloud breaches and tomorrow's quantum decryption."*
- **Technical Architecture:**
  1. **Independent Device Keys:** Each device generates its own `Curve25519.Signing` (`Ed25519`) identity keypair and Apple CryptoKit `XWingMLKEM768X25519` hybrid post-quantum KEM keypair (`ML-KEM-768` + `X25519`) inside `ThisDeviceOnly` Keychain (never synced via iCloud Keychain).
  2. **Optical QR Handshake & 60-Digit Safety Numbers:** Scanning `curio-pair://v1` performs mutual hybrid KEM encapsulation + `Ed25519` authentication without any signaling server. Users can verify peer authenticity out-of-band via deterministic **60-digit Safety Numbers** derived from `5,200` iterated `SHA-512` rounds over sorted device identities.
  3. **Forward-Secret Ratchet & Padded Envelopes:** Sync deltas are compressed with `LZFSE`, padded into fixed traffic-analysis-resistant buckets (`4 KB`, `64 KB`, or `1 MB`), and sealed with per-message `AES-256-GCM` keys derived from an `HKDF-SHA256` forward-secret symmetric chain ratchet. Unlinking a device triggers an immediate epoch key rotation locking out revoked peers.
  4. **Lossless HLC Smart Merge & Local-Only Collections:** Concurrent offline edits across Mac, iPhone, and iPad merge deterministically at the individual field level using Hybrid Logical Clocks (`field_hlc`), preserving Rich Text edits without whole-document clobbering. Any collection marked **"Keep on This Device Only"** (`localOnly = true`) is excluded at the database query layer before envelope serialization.
  5. **Zero-Trust Transports:** Envelopes travel directly over encrypted **Local Wi-Fi / Personal Hotspot P2P** (`_curiosync._tcp` Bonjour peer transport — permitted even while Internet Offline Mode remains ON) or through an optional **Blind Mailbox** folder selected by the user (iCloud Drive with Advanced Data Protection, Proton Drive, Syncthing, Dropbox, or SMB/NAS), which sees only indistinguishable padded ciphertext blobs.

### D. Zero-Telemetry Human-Inspectable Diagnostics
- **Plain-English Copy:** *"No hidden crash reporters. If something ever goes wrong, Curio prepares a plain-text report on your device, scrubs personal data automatically, and lets you read every single line before deciding whether to copy or share it."*
- **Technical Architecture:** `ZeroTelemetryDiagnostics` subscribes to Apple's on-device `MetricKit` (`MXMetricManager`) crash/hang payloads and a bounded local error ring buffer, running every string through `DiagnosticSanitizer` (stripping file paths, usernames, emails, UUIDs, collection/document titles, and URL query strings). Zero network code exists in the diagnostics module.

---

## 5. Press Kit & Reviewer FAQ

**Q: Why build a native SQLite app when web databases like Notion and Airtable exist?**  
Web-first workspaces store your personal records, client contracts, and inventory lists in multi-tenant cloud databases, require constant connectivity, lag on thousand-row tables, and charge $10–$20 every month forever. Curio opens in milliseconds, scrolls at 120Hz in native macOS and iOS 27 Liquid Glass, keeps every record in an auditable SQLite file you own on disk, and costs $0 (or $12.99 once for unlimited scale).

**Q: Do I have to buy Curio Pro separately on Mac, iPhone, and iPad?**  
No. On the App Store, **Curio Pro — Lifetime ($12.99 USD)** is a single **Apple Universal Purchase** (`com.curiodb.app.pro.lifetime`) with **Family Sharing** enabled. Buying once on Mac, iPhone, or iPad automatically unlocks unlimited documents across all three platforms for you and up to five family members.

**Q: How does Curio sync between my Mac and iPhone without an account or cloud server?**  
Open **Linked Devices & QR Sync** on your Mac and scan the QR code from the **Sync** tab on your iPhone or iPad. Your devices exchange hybrid post-quantum keys (`XWingMLKEM768X25519`) directly. From then on, they sync encrypted envelopes peer-to-peer over your local Wi-Fi or Personal Hotspot — or asynchronously through any Blind Mailbox folder you choose in Finder/Files (such as iCloud Drive, Proton Drive, Dropbox, or Syncthing) without giving that folder provider any ability to read your data or infer document sizes.

**Q: What happens if I edit the same document offline on my iPhone on a flight and on my Mac at home?**  
Curio tracks a **Hybrid Logical Clock (`HLC`)** per individual field rather than overwriting whole documents. If you update `Rating` on your iPhone and `Purchase Price` on your Mac while offline, both edits merge cleanly on reconnect; concurrent Rich Text edits preserve both versions rather than silently discarding work.

**Q: Can Curio decrypt my locked vaults if I lose my 28-character Decryption Key or RAM-only Passphrase?**  
No — by mathematical design. Curio operates zero servers and holds zero escrow keys. Without your 28-character Decryption Key or Master Passphrase, locked collections, encrypted `MediaVault` images, and `.curioarchive` backups are indistinguishable ciphertext.

**Q: How can security researchers verify Curio's zero-telemetry and encryption claims?**  
1. Launch Curio with Little Snitch or LuLu running: observe `0` outbound connections with Offline Mode ON by default.  
2. Run `otool -L /Applications/Curio.app/Contents/MacOS/Curio` and `codesign -dv --entitlements :- /Applications/Curio.app` to verify zero third-party analytics/telemetry frameworks (`Firebase`, `Sentry`, `Mixpanel`, `Amplitude` = absent).  
3. Lock a collection and inspect `curio.sqlite` directly with `sqlite3` / `strings`: `PRAGMA secure_delete;` returns `1`, `documents_fts` contains zero plaintext tokens for locked records, and `document_values` holds authenticated `AES-256-GCM` ciphertext.
