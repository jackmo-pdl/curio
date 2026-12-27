# Curio Master Codebase Audit & Remediation Report (`CURIO_AUDIT.md`)

**Subsystems Audited:** `API` · `Importing` · `Exporting` · `Apple Shortcuts` · `CSV Handling`  
**Targets Covered:** `CurioCore` · `Curio` (macOS) · `CurioiOS` (iOS/iPadOS) · `CurioWatch` (watchOS) · `CurioShareExtension` / `CurioiOSShareExtension` · `CurioMacWidgets` / `CurioiOSWidgets` / `CurioWidgetsShared` · `CurioWebImagesWorker` · Starter `.shortcut` Workflows  
**Total Verified Findings:** **81** (`13` Critical · `39` High · `24` Medium · `5` Low)  
**Remediation Status:** **ALL 81 FINDINGS RESOLVED (`81 / 81`)** — Verified in `v2.9.2` (Build `39`) across `AuditAPIBugTests`, `AuditImportingBugTests`, `AuditExportingBugTests`, `AuditAppleShortcutsBugTests`, `AuditCSVHandlingBugTests`, `AuditWave2And3BugTests`, and live macOS/iOS targets (note: watchOS companion target `CurioWatch` is retired; `CURIO-012` & `CURIO-060` sync framing invariants remain covered in `CurioCoreTests`).

---

## 1. Executive Summary

Master cross-subsystem audit of the Curio codebase across all 5 target subsystems (API, Importing, Exporting, Apple Shortcuts, and CSV Handling) spanning CurioCore, macOS (Curio), iOS/iPadOS (CurioiOS), watchOS (CurioWatch), Share Extensions, Widget/Control Extensions, the Cloudflare Web-Image Worker, and 35 bundled starter Shortcuts workflows. While Curio's foundational architecture is strong—featuring a fail-closed default offline air-gap posture, 100% native Apple frameworks with zero UI imports in CurioCore, Swift 6 strict concurrency, Xcode Enhanced Security, and transactional SQLite persistence—synthesis and verification uncovered 81 distinct findings (13 Critical, 39 High, 24 Medium, 5 Low). The highest-priority blockers center on five cross-cutting risk clusters: (1) Workspace archive backup/restore data loss and cryptographic boundary breaks (.curioarchive backups >25 MB failing restore, locked RAM-only backups exporting empty shell records that wipe vaults on restore, cross-device DEK mismatch leaving .secret envelopes undecryptable, free-tier archive truncation writing locked media in plaintext, and plaintext .json imports downgrading is_locked=1 collections); (2) Unbounded memory allocation and App Extension jetsam crashes (NetworkBoundaryGuard.secureFetch buffering full payloads before the 15 MB check, Share Extension 3-4x Base64 spool amplification and missing pixel-bomb checks, and destructive pre-commit App Group spool wiping); (3) Apple Shortcuts and Widget security/lifecycle regressions (production builds force-disabling useBlindShortcutAliases, headless biometric auth leaving vaults and the 256-bit DEK unlocked in background RAM, out-of-process CurioLockVaultsIntent failing to lock suspended CurioiOS, 13 getter intents reading unhydrated shell structs before biometric reload, and cold-launch StoreKit 2 races capping paid Pro users); (4) Sync cursor premature commits and transport deadlocks across WatchConnectivity, CloudKit, and Bonjour LAN; and (5) Spreadsheet/CSV round-trip data corruption (unquoted mid-cell quotes collapsing rows, wiped .address GPS coordinates, asymmetric formula-escape unescaping, comma-locale 1,000x numeric inflation, 2-digit year 0026 AD dates, and Key: URL?query= splitting).

### Verified Architectural Strengths

- **Fail-Closed Air-Gap Default:** `CurioPrivacyPolicy.isOfflineModeEnabled` defaults to `true` across main app targets, gating `CatalogService`, `WebImageDiscoveryService`, `CurioVaultRemoteImageImportSupport`, `ZeroKnowledgeiCloudRelay`, StoreKit product metadata refreshes, and `MKLocalSearch` geocoding prior to socket creation.
- **Zero Third-Party Dependencies & Clean Core Layering:** `CurioCore` compiles under Swift 6 strict concurrency with `0` `AppKit`/`UIKit`/`WatchKit` imports and `100%` native Apple frameworks, backed by hardened entitlements (`ENABLE_ENHANCED_SECURITY = YES`, `com.apple.security.hardened-process`) and bundled `PrivacyInfo.xcprivacy` manifests.
- **Transactional SQLite & Sealed Watch Framing:** `SQLiteDatabase` uses WAL mode with `BEGIN IMMEDIATE` transaction rollback and thread-scoped sync echo suppression, while `WatchSessionClient` / `IOSWatchSessionBridge` exclusively exchange binary `WatchWireFrame` payloads without full-resolution media originals.

### Severity & Subsystem Distribution Matrix

| Subsystem | Critical | High | Medium | Low | Primary Total | Cross-Boundary Touchpoints |
|---|---:|---:|---:|---:|---:|---:|
| **API** | 3 | 8 | 7 | 0 | **18** | 38 |
| **Importing** | 5 | 10 | 3 | 2 | **20** | 54 |
| **Exporting** | 2 | 5 | 5 | 2 | **14** | 37 |
| **Apple Shortcuts** | 2 | 8 | 3 | 0 | **13** | 40 |
| **CSV Handling** | 1 | 8 | 6 | 1 | **16** | 36 |
| **Total** | **13** | **39** | **24** | **5** | **81** | — |

---

## 1.5 Category × Platform Audit Segment Matrix (`Build 39` Baseline -> `Build 40+` Bite-Size Segments)

To keep future audits, QA sweeps, and polish passes modular across Curio's multi-target workspace, findings and ongoing checks are organized by **Category × Platform**:

| Category | Shared / `CurioCore` | `macOS` (`Curio`) | `iPhone & iPad` (`CurioiOS`) | `Widgets & Extensions` |
| :--- | :--- | :--- | :--- | :--- |
| **1. Security, Vault & Privacy** | `CURIO-003`–`006`, `CURIO-009`, `CURIO-010`, `CURIO-014`, `CURIO-015`, `CURIO-017`–`019`, `CURIO-026`, `CURIO-027`, `CURIO-031`, `CURIO-032`, `CURIO-035`–`038`, `CURIO-063`, `CURIO-065` (`RESOLVED`) | `CURIO-025`, `CURIO-030` (`RESOLVED`) | `CURIO-029`, `CURIO-030` (`RESOLVED`) | `CURIO-008`, `CURIO-016`, `CURIO-029`, `CURIO-066` (`RESOLVED`) |
| **2. Onboarding, Guides & Help** | `CurioTutorialGuidesSeeder` (`Getting Started` 5-guide collection, 1 pinned welcome doc) & starter `.shortcut` workflows (`CURIO-041` — `RESOLVED`) | `CurioContextualTips` (`TipKit`) + Help menu (`Getting Started` reopen/reset) | `CurioContextualTips` (`TipKit`) + Settings -> Guides (`Getting Started` reopen/reset) | Starter Shortcuts catalog & Widget empty-state onboarding prompts |
| **3. UI, HIG & Accessibility** | Off-main-actor thumbnailing, cancellation & geocoding pacing (`CURIO-028`, `CURIO-057`–`059` — `RESOLVED`) | `.curioFlexibleSheetFrame(...)`, keyboard focus rings (`0` `.focusEffectDisabled()`), `CurioTypography` (`Build 40` follow-up: remaining ad-hoc `.system(size: 9–10.5 / *.5)` sites) | 100% Dynamic Type (`0` `.system(size:`), 44pt hit targets, VoiceOver labels, split `MobilePinnedAndNewCollectionViews.swift` (`< 2,500` lines) | 100% Dynamic Type (`0` `.system(size:`), zero inline `"•"` separators, redacted App Lock cards |
| **4. Collections, Notes, Barcodes & Media** | `CURIO-018`–`020`, `CURIO-033`, `CURIO-042`–`045`, `CURIO-049`, `CURIO-062`, `CURIO-080` (`RESOLVED`) | `CURIO-058`, `CURIO-068` (original-format MediaVault export — `RESOLVED`) | `CURIO-058`, `CURIO-059`, `CURIO-079` (`RESOLVED`) | `CURIO-007`, `CURIO-008`, `CURIO-016`, `CURIO-066` (`RESOLVED`) |
| **5. Sync, Import/Export & Automation** | `CURIO-001`, `CURIO-002`, `CURIO-011`–`013`, `CURIO-021`–`024`, `CURIO-034`, `CURIO-039`, `CURIO-040`, `CURIO-046`–`048`, `CURIO-050`–`056`, `CURIO-060`, `CURIO-061`, `CURIO-064`, `CURIO-067`, `CURIO-070`–`075`, `CURIO-077` (`RESOLVED`) | `CURIO-055`, `CURIO-069`, `CURIO-070`, `CURIO-076` (`RESOLVED`) | `CURIO-039`, `CURIO-055`, `CURIO-069`, `CURIO-070`, `CURIO-078`, `CURIO-081` (`RESOLVED`) | `CURIO-007`, `CURIO-029`, `CURIO-034`–`041`, `CURIO-066` (`RESOLVED`) |

---

## 2. Cross-Subsystem Architecture & Systemic Failure Chains

```mermaid
flowchart LR
    SC["Apple Shortcuts & Widgets<br/>(AppIntents, ControlCenter, curio://)"] -->|"CRUD, Export, Sync"| STORE["CurioVaultSessionStore<br/>(SQLiteDatabase + MediaVault)"]
    SC -->|"Catalog Auto-Fill"| API["API & Network Boundary<br/>(NetworkBoundaryGuard, Catalog, Sync)"]
    SHARE["Share Extensions<br/>(WebClip & File Spool)"] -->|"AES-GCM App Group Spool"| IMP["Importing Pipeline<br/>(Archive, Spool Drain, Hydration)"]
    IMP <-->|"Parse / Infer / Upsert"| CSV["CSV Handling<br/>(CSVAndJSONCodec, SpreadsheetBridge)"]
    EXP["Exporting Pipeline<br/>(.curioarchive, JSON, CSV/TSV, Share)"] <-->|"Serialize / Scrub"| CSV
    IMP -->|"Remote Image Hydration"| API
    IMP --> STORE
    EXP --> STORE
    API <-->|"CloudKit / LAN / Watch Deltas"| STORE
```

### Five High-Impact Cross-Boundary Failure Chains

1. **Backup & Restore Integrity Chain (`Exporting` <-> `Importing` <-> `CSV Handling` <-> `API`):** Exporting an encrypted `.curioarchive` while a RAM-only vault is locked silently serializes empty shell records (`values: [:]`) and `vaultKeyMaterialBase64: nil`, wiping protected vaults upon restore (`CURIO-003`). When unlocked, any archive with >~18 MB of media exports cleanly but permanently fails restore because `decodeEncryptedWorkspaceArchive` delegates to `decodeWorkspaceArchive`'s 25 MB CSV limit (`CURIO-002`). Cross-device restores onto an initialized device leave `.secret` envelopes bound to the source DEK while sealing `.cenc` media under the mismatched key (`CURIO-004`), Free-Tier truncation leaks capped locked-collection images as plaintext on disk (`CURIO-005`), and plaintext `.json` imports overwrite `collections.is_locked = 0` (`CURIO-006`).
2. **App Extension Memory, Spooling & Cold-Launch Entitlement Chain (`Importing` <-> `API` <-> `Apple Shortcuts`):** `NetworkBoundaryGuard.secureFetch` buffers full HTTP bodies via `URLSession.data(for:)` prior to the 15 MB check (`CURIO-001`), while the ~120 MB iOS Share Extension amplifies shared CSVs/images `3–4x` in nested Base64-in-JSON envelopes without pixel-dimension bomb checks (`CURIO-008`) and performs unguarded `Data(contentsOf: url)` network fetches on non-file `public.image` URLs (`CURIO-016`). On app launch, `WebClipSpoolQueue` zero-wipes spooled files *before* SQLite commit (`CURIO-007`) while `MobileWorkspaceStore.init()` drains CSV spools before `CurioProStore` loads StoreKit 2 entitlements (`CURIO-039`), silently truncating paid Pro imports to 100 rows.
3. **Protected Vault & Shortcuts Authorization Boundary Chain (`Apple Shortcuts` <-> `Exporting` <-> `API`):** Production builds force `useBlindShortcutAliases = false` outside `XCTest` and allow pre-auth collection title probing (`CURIO-009`). Headless biometric Shortcuts leave protected collections and the 256-bit DEK unlocked indefinitely in background RAM (`CURIO-010`), out-of-process `CurioLockVaultsIntent` updates widget state to `'Locked'` via an unqueued Darwin notification that suspended `CurioiOS` ignores (`CURIO-029`), 13 getter intents read pre-unlock shell `DocumentRecord` copies (`CURIO-034`), and async image downloads swallow `vaultLocked` via `try?` to write plaintext images into locked collections (`CURIO-017`).
4. **Multi-Transport Sync Cursor & Ratchet Desynchronization (`API`):** Watch sync pads >4 KB payloads to 64 KB / 1 MB Base64 JSON (~88 KB / ~1.40 MB), exceeding `WCSession.sendMessageData`'s ~65 KB cap *after* committing the `"watch"` SQLite cursor and ratchet step (`CURIO-012`); CloudKit discards per-record `modifyRecords`/`recordZoneChanges` failures while advancing cursors (`CURIO-013`); Bonjour LAN shares a single `"lan"` cursor across multiple peers (`CURIO-023`) and hangs forever in `.waiting` on unreachable QR LAN IPs (`CURIO-022`); and unlinking while offline drops volatile `[EpochRotationEnvelope]` keys (`CURIO-024`).
5. **Spreadsheet / CSV / Shortcuts Round-Trip Corruption (`CSV Handling` <-> `Importing` <-> `Exporting` <-> `Apple Shortcuts`):** Unquoted mid-cell `"` characters toggle `inQuotes` mid-field and swallow subsequent rows (`CURIO-011`); idempotent `Copy Table -> Paste Rows` / `Export -> Sync Spreadsheet` destroys `.address` GPS coordinates and labels (`CURIO-045`), bakes `'=` prefixes into formula-escaped strings/headers/links (`CURIO-046`), inflates European comma-decimal numbers `1,000x` (`CURIO-047`), deletes comma-containing `.documents` links (`CURIO-049`), turns `"5/1/26"` into `0026-05-01` (`CURIO-051`), and splits `Website: https://...?id=42` on `=` (`CURIO-052`).

---

## 3. Executed Remediation Roadmap (`v2.9.2` / Build `39` — Waves 0, 1 & 2 Complete)

### Wave 0 — Immediate Ship-Stoppers (`Critical`: `CURIO-001` – `CURIO-013`)
1. **Backup & Vault At-Rest Integrity (`CURIO-002` – `CURIO-006`):** Pass `maxArchiveBytes` + streaming bounded LZFSE decompression to `.curioarchive` restore (`CURIO-002`); fail closed in `makeEncryptedArchiveSnapshot()` when `isVaultKeyAvailable == false` (`CURIO-003`); rebind `.secret`/`.group([.secret])` envelopes and locked `.cenc` media to the destination Vault DEK (`CURIO-004`); filter `mediaAssets` strictly to imported documents before writing plaintext assets (`CURIO-005`); and forbid `upsertCollectionLocked` from downgrading `is_locked = 1 -> 0` (`CURIO-006`).
2. **Streaming Network Guard & Share Extension Spool Safety (`CURIO-001`, `CURIO-007`, `CURIO-008`):** Switch `NetworkBoundaryGuard.secureFetch` to incremental `URLSession.bytes(for:)` with pre-flight `expectedContentLength` enforcement (`CURIO-001`); convert `WebClipSpoolQueue` to non-destructive `peek` + post-commit `acknowledge` (`CURIO-007`); and add pixel-dimension bomb guards + raw binary CSV spool encryption + App Group privacy audit logging in the Share Extension (`CURIO-008`).
3. **Shortcuts Privacy, Background DEK Re-Lock & RFC-4180 Quoting (`CURIO-009`, `CURIO-010`, `CURIO-011`):** Remove the production `useBlindShortcutAliases = false` override and pre-auth locked title matching (`CURIO-009`); ephemerally scope and auto-relock headless biometric Shortcut unlocks (`CURIO-010`); and enter `inQuotes` only when `"` occurs at cell start (`currentCell.isEmpty`) (`CURIO-011`).
4. **Watch & CloudKit Sync Cursor Delivery Confirmation (`CURIO-012`, `CURIO-013`):** Enable `deferCursorCommit: true` + `WCSession.transferFile` spill for >48 KB Watch frames (`CURIO-012`), and inspect every per-record `Result` in CloudKit `modifyRecords` / `recordZoneChanges` with `retryAfterSeconds` backoff (`CURIO-013`).

### Wave 1 — Security Hardening, Policy Enforcement & Lossless Data Fidelity (`High`: `CURIO-014` – `CURIO-052`)
- **Network & Sandbox Boundaries (`CURIO-014` – `CURIO-016`, `CURIO-025` – `CURIO-028`):** Offload `getaddrinfo` with post-connect peer IP verification and expanded special-use IP blocks (`CURIO-014`); cancel tasks on blocked redirects and strip cross-port/query credentials (`CURIO-015`); enforce `url.isFileURL` + security-scoped file access in `loadSanitizedImagePayload` (`CURIO-016`); persist macOS `.withSecurityScope` Blind Mailbox bookmarks (`CURIO-025`); authenticate and rate-limit `web-image-worker.js` (`CURIO-026`); stop leaking BYOK queries to hosted proxies (`CURIO-027`); and respect `Task.checkCancellation()` in `resolveAndIngestArtwork` (`CURIO-028`).
- **MediaVault, Archive FK & Export Hygiene (`CURIO-017` – `CURIO-021`, `CURIO-030` – `CURIO-033`):** Fail closed on locked vault key resolution (`CURIO-017`); add SHA-256/extension/bomb checks in `writeIncomingSyncedMedia` (`CURIO-018`) and multi-frame guards + fail-closed EXIF stripping in `ingestImageData` (`CURIO-019`); reference-count `MediaVault` deletions and orphan cleanup (`CURIO-020`); two-pass `parent_id` topological insert in `bulkUpsertArchive` (`CURIO-021`); scrub revealed `@State` secrets on auto-lock (`CURIO-030`); apply `.completeFileProtection` and lock-time cleanup to `tmp/CurioExports` (`CURIO-031`); redact `customCatalogConfig` URL credentials (`CURIO-032`); and preserve unhydrated remote image URLs across exports/moves/Shortcuts (`CURIO-033`).
- **LAN/Epoch Sync, Shortcuts & StoreKit Pro (`CURIO-022` – `CURIO-024`, `CURIO-029`, `CURIO-034` – `CURIO-041`):** Add deadlines and `.waiting` failure handling to `LocalPeerSyncService` (`CURIO-022`), per-peer LAN cursors (`CURIO-023`), and durable `EpochRotationEnvelope` queues (`CURIO-024`); persist App Group lock timestamps for `CurioLockVaultsIntent` (`CURIO-029`); re-fetch hydrated `DocumentRecord`s *after* `authorizeShortcutsAccess` (`CURIO-034`); protect `.secret` schema/groups (`CURIO-035`), cross-collection links/rollups (`CURIO-036`), unscoped views/fields (`CURIO-037`), and Shared Lists (`CURIO-038`); await initial StoreKit 2 entitlements on cold launch (`CURIO-039`); fix `CurioCalculateSummaryIntent` missing-field fallback (`CURIO-040`); and regenerate `.shortcut` workflows with ISO-8601 `CurrentDate` aggrandizements (`CURIO-041`).
- **Spreadsheet Upsert & Codec Fidelity (`CURIO-042` – `CURIO-052`):** Fix intra-batch duplicate UUID clobbering (`CURIO-042`), atomic schema+doc upsert transactions (`CURIO-043`), and global Short ID propagation (`CURIO-044`); preserve unchanged `.address` metadata (`CURIO-045`); unify formula neutralization/unescaping (`CURIO-046`); export canonical POSIX decimals (`CURIO-047`); fix negative leading-symbol currency and non-finite float parsing (`CURIO-048`); preserve comma-containing `.documents` links (`CURIO-049`); decode UTF-16/CP1252/semicolon CSVs (`CURIO-050`); support 2-digit year dates (`CURIO-051`); and fix `Key: URL` / JSON object parsing (`CURIO-052`).

### Wave 2 — Resilience, Performance, UI Parity & Polish (`Medium` & `Low`: `CURIO-053` – `CURIO-081`)
- Add `CatalogService` HTTP status validation & `Retry-After` backoff (`CURIO-053`), strict RFC 3986 URI component encoding (`CURIO-054`), unified `curio://` policy/parameter routing (`CURIO-055`, `CURIO-056`), `MKLocalSearch` pacing (`CURIO-057`), off-main-actor ImageIO preview thumbnail downsampling & task cancellation (`CURIO-058`, `CURIO-059`), Watch starter-seed reconciliation & async `WCSession` replies (`CURIO-060`), consistent Free-Tier cap handling (`CURIO-061`), `WebClipMetadataParser` UTF-8 boundary/entity/HTTPS fixes (`CURIO-062`), relationship `field_hlc` & locked `document_links` guards (`CURIO-063`), typed JSON formula serialization (`CURIO-064`), `.group([.secret])` move rebinding (`CURIO-065`), widget thumbnail/lock sync (`CURIO-066`), streaming archive media encoding (`CURIO-067`), original-format macOS image save (`CURIO-068`), live UI Shortcuts sync & FTS5 search (`CURIO-069`, `CURIO-070`), full-table CSV schema inference & Markdown/round-trip polish (`CURIO-071` – `CURIO-076`), and Unicode filename / `UTType` / `Documents/Inbox` hygiene (`CURIO-077` – `CURIO-081`).

---

## 4. Master Prioritized Findings Index

| ID | Severity | Status | Primary Subsystem | Affected Subsystems | File & Lines | Module | Title |
|---|---|---|---|---|---|---|---|
| **CURIO-001** | **Critical** | `RESOLVED` (`v2.9.2`) | `API` | `API`, `Importing`, `Apple Shortcuts`, `CSV Handling` | `Packages/CurioCore/Sources/CurioCore/Security/SecurityVault.swift:1867-1871` | `CurioCore` | Unbounded In-Memory Buffering Before 15 MB Check in NetworkBoundaryGuard.secureFetch Causes OOM / Share Extension Jetsam |
| **CURIO-002** | **Critical** | `RESOLVED` (`v2.9.2`) | `Exporting` | `Exporting`, `Importing`, `API`, `CSV Handling` | `Packages/CurioCore/Sources/CurioCore/Codecs/CSVAndJSONCodec.swift:434-564` | `CurioCore` | Encrypted .curioarchive Backups >25 MB Decompressed JSON Permanently Fail Restore, Lack Bounded LZFSE Decompression, Freeze @MainActor During 600k-Round PBKDF2, and Lose Post-Restore Sync HLC Conflicts |
| **CURIO-003** | **Critical** | `RESOLVED` (`v2.9.2`) | `Exporting` | `Exporting`, `Importing` | `Packages/CurioCore/Sources/CurioCore/Store/CurioVaultArchiveSupport.swift:148-223` | `CurioCore` | Silent Data Loss in Encrypted Backup (.curioarchive): makeEncryptedArchiveSnapshot() Exports Empty Shell Documents and Nil Vault DEK When RAM-Only Vault Is Locked, Permanently Wiping Protected Collections on Restore |
| **CURIO-004** | **Critical** | `RESOLVED` (`v2.9.2`) | `Importing` | `Importing`, `Exporting` | `Packages/CurioCore/Sources/CurioCore/Store/CurioVaultArchiveSupport.swift:10-111` | `CurioCore` | Cross-Device .curioarchive Restore Causes Split-Key Corruption on Vault DEK Mismatch (Undecryptable .secret Envelopes and .cenc Media) and Lacks Atomic SQLite/MediaVault Rollback |
| **CURIO-005** | **Critical** | `RESOLVED` (`v2.9.2`) | `Importing` | `Importing`, `Exporting` | `Packages/CurioCore/Sources/CurioCore/Store/CurioVaultArchiveSupport.swift:10-119` | `CurioCore` | bulkImportArchive leaks locked-collection media as unencrypted plaintext on disk when Free Tier cap truncates documents |
| **CURIO-006** | **Critical** | `RESOLVED` (`v2.9.2`) | `Importing` | `Importing`, `Exporting` | `Packages/CurioCore/Sources/CurioCore/Database/SQLiteDatabase.swift:666-722` | `CurioCore` | Locked-Collection Downgrade and Split-Ciphertext Corruption When Importing Plaintext JSON Workspace Archive |
| **CURIO-007** | **Critical** | `RESOLVED` (`v2.9.2`) | `Importing` | `Importing`, `API`, `CSV Handling` | `Packages/CurioCore/Sources/CurioCore/WebClips/ShareSheetDocumentBridge.swift:664-1000` | `CurioCore` | Destructive Pre-Commit App Group Spool Wiping and Swallowed Ingestion Failures Permanently Destroy Shared Web Clips, Documents, and CSV Imports |
| **CURIO-008** | **Critical** | `RESOLVED` (`v2.9.2`) | `Importing` | `Importing`, `API`, `CSV Handling` | `Curio/ShareExtensionShared/WebClipShareSheetUI.swift:218-254, 828-875` | `CurioShareExtension / CurioiOSShareExtension` | Share Extension Jetsam via Unbounded Image/CSV Spool Amplification & Missing Pixel-Bomb Guards, Plus Isolated Ephemeral Privacy Policy Bypassing Audit Logs |
| **CURIO-009** | **Critical** | `RESOLVED` (`v2.9.2`) | `Apple Shortcuts` | `Apple Shortcuts`, `Exporting` | `Curio/Intents/CurioAppIntents.swift:8-24, 102-115, 152-187, 280-293` | `Curio, CurioiOS, CurioWatch` | Blind Shortcut Aliases Force-Disabled in Production and Pre-Auth Name Probing Leaks Locked `.requireBiometrics` Collection Titles |
| **CURIO-010** | **Critical** | `RESOLVED` (`v2.9.2`) | `Apple Shortcuts` | `Apple Shortcuts`, `API`, `Exporting` | `Packages/CurioCore/Sources/CurioCore/Store/CurioVaultSessionStore.swift:1650-1664` | `CurioCore` | Headless Biometric Shortcuts Auth Permanently Unlocks Protected Vaults and 256-Bit Session DEK in Background RAM |
| **CURIO-011** | **Critical** | `RESOLVED` (`v2.9.2`) | `CSV Handling` | `CSV Handling`, `Importing`, `Apple Shortcuts` | `Packages/CurioCore/Sources/CurioCore/Codecs/SpreadsheetBridgeCodec.swift:59-156` | `CurioCore` | Unquoted mid-cell double quotes toggle inQuotes mid-field and swallow subsequent spreadsheet rows and delimiters |
| **CURIO-012** | **Critical** | `RESOLVED` (`v2.9.2`) | `API` | `API` | `Packages/CurioCore/Sources/CurioCore/Sync/WatchSyncEnvelopeBridge.swift:193-280` | `CurioCore` | WatchConnectivity Base64-Padded Envelopes Exceed 65 KB WCSession Limits While Prematurely Committing Watch Sync Cursors |
| **CURIO-013** | **Critical** | `RESOLVED` (`v2.9.2`) | `API` | `API` | `Packages/CurioCore/Sources/CurioCore/Sync/ZeroKnowledgeiCloudRelay.swift:911-1015` | `CurioCore` | CloudKit Relay Backend Silently Discards Per-Record Save/Fetch Failures, Masks partialFailure Zone Errors, and Lacks Retry-After Backoff |
| **CURIO-014** | **High** | `RESOLVED` (`v2.9.2`) | `API` | `API`, `Importing`, `CSV Handling` | `Packages/CurioCore/Sources/CurioCore/Security/SecurityVault.swift:1712-1844` | `CurioCore` | Blocking C getaddrinfo Starves Cooperative Thread Pool, Bypasses Timeouts, and Leaves DNS-Rebinding TOCTOU and IP Blocklist Gaps |
| **CURIO-015** | **High** | `RESOLVED` (`v2.9.2`) | `API` | `API`, `Importing` | `Packages/CurioCore/Sources/CurioCore/Security/SecurityVault.swift:1886-1916` | `CurioCore` | RedirectValidatingDelegate Silently Returns 3xx on Blocked SSRF/Downgrade Redirects and Misses Port/Query Credential Isolation |
| **CURIO-016** | **High** | `RESOLVED` (`v2.9.2`) | `Importing` | `Importing`, `API` | `Curio/ShareExtensionShared/WebClipShareSheetUI.swift:828-855` | `CurioShareExtension` | Share Extension Image Fallback Performs Unguarded Synchronous Network Fetch (Offline-Mode & SSRF Bypass) and Omits Security-Scoped File Access |
| **CURIO-017** | **High** | `RESOLVED` (`v2.9.2`) | `Importing` | `Importing`, `API`, `CSV Handling`, `Apple Shortcuts` | `Packages/CurioCore/Sources/CurioCore/Store/CurioVaultRemoteImageImportSupport.swift:74-395` | `CurioCore` | Fail-Open try? Vault Key Resolution Writes Unencrypted Media to Disk for Locked Collections Across Image Import Paths, and Mid-Flight Lock/Offline Transitions Orphan Downloads |
| **CURIO-018** | **High** | `RESOLVED` (`v2.9.2`) | `Importing` | `Importing`, `API` | `Packages/CurioCore/Sources/CurioCore/Security/MediaVault.swift:283-328` | `CurioCore` | MediaVault.writeIncomingSyncedMedia and bulkImportArchive bypass SHA-256 verification, extension allowlisting, and image bomb checks |
| **CURIO-019** | **High** | `RESOLVED` (`v2.9.2`) | `Importing` | `Importing` | `Packages/CurioCore/Sources/CurioCore/Security/MediaVault.swift:52-93` | `CurioCore` | Multi-Frame Animated Image Decompression Bomb, Fail-Open EXIF/GPS Persistence, and Frame-Timing Stripping in MediaVault.ingestImageData |
| **CURIO-020** | **High** | `RESOLVED` (`v2.9.2`) | `Importing` | `Importing`, `API`, `Exporting` | `Packages/CurioCore/Sources/CurioCore/Security/MediaVault.swift:337-487` | `CurioCore` | Premature Deletion of Shared Content-Addressed Media Blobs in deleteUnreferencedMedia and Missing Reference-Counted Orphan Cleanup on Delete, Overwrite, or Lock |
| **CURIO-021** | **High** | `RESOLVED` (`v2.9.2`) | `Importing` | `Importing`, `Exporting` | `Packages/CurioCore/Sources/CurioCore/Database/SQLiteDatabase.swift:1438-1471` | `CurioCore` | Self-Referential Foreign Key Ordering Violation Aborts Workspace Backup Restore for Sub-Collections and Partial Plaintext Archives |
| **CURIO-022** | **High** | `RESOLVED` (`v2.9.2`) | `API` | `API` | `Packages/CurioCore/Sources/CurioCore/Sync/CurioSyncCoordinatorAndTransports.swift:1278-1307` | `CurioCore` | LocalPeerSyncService.sendSingleEndpointRequest Hangs Indefinitely on Unreachable LAN Endpoints, Leaking Continuations and Breaking Remote iCloud QR Pairing |
| **CURIO-023** | **High** | `RESOLVED` (`v2.9.2`) | `API` | `API` | `Packages/CurioCore/Sources/CurioCore/Sync/CurioSyncCoordinatorAndTransports.swift:1125-1259` | `CurioCore` | Shared Global "lan" Transport Cursor Skips Offline Multi-Peer Deltas and Commits Before TCP Send Confirmation |
| **CURIO-024** | **High** | `RESOLVED` (`v2.9.2`) | `API` | `API` | `Curio/ViewModels/WorkspaceStore.swift:2182-2238` | `Curio` | Ephemeral EpochRotationEnvelope Loss on Offline or Watch Unlink Permanently Desynchronizes Remaining Peers, Plus Concurrent Sync Re-Entrancy Race |
| **CURIO-025** | **High** | `RESOLVED` (`v2.9.2`) | `Importing` | `Importing`, `API`, `Exporting` | `Curio/Views/Modals/ProSecurityAndSyncModals.swift:1641-1654` | `Curio` | Missing Security-Scoped Bookmark Persistence and startAccessingSecurityScopedResource() Breaks Sandboxed macOS Blind Mailbox Folder Sync/Import Across Relaunches |
| **CURIO-026** | **High** | `RESOLVED` (`v2.9.2`) | `API` | `API`, `Importing` | `website/workers/web-image-worker.js:15-123` | `CurioWebImagesWorker` | Unauthenticated, Un-Rate-Limited Public Cloudflare Worker Brave Proxy and Disconnected Client Worker Bearer Auth / TMDB Route |
| **CURIO-027** | **High** | `RESOLVED` (`v2.9.2`) | `API` | `API`, `Importing` | `Packages/CurioCore/Sources/CurioCore/Catalog/WebImageDiscoveryService.swift:1274-1321` | `CurioCore` | WebImageDiscoveryService Leaks BYOK / Custom-Proxy Queries to Default Curio Workers and Cascades 2-3x Brave Requests on Empty or 429 Responses |
| **CURIO-028** | **High** | `RESOLVED` (`v2.9.2`) | `API` | `API`, `Apple Shortcuts`, `Importing` | `Packages/CurioCore/Sources/CurioCore/Catalog/CatalogService.swift:201-247` | `CurioCore` | CatalogService.resolveAndIngestArtwork Swallows CancellationError and Cascades 100s+ Fallbacks Past Shortcuts Watchdog While Leaking Undisclosed Logo Queries |
| **CURIO-029** | **High** | `RESOLVED` (`v2.9.2`) | `Apple Shortcuts` | `Apple Shortcuts`, `Exporting`, `API` | `CurioWidgetsShared/CurioWidgetEntitiesAndIntents.swift:952-1069` | `CurioMacWidgets / CurioiOSWidgets` | Out-of-Process CurioLockVaultsIntent Falsely Reports Vaults Locked While Suspended iOS App Retains Unlocked Keys, and Control/Watch Intents Bypass Policy & Cold-Launch Routing |
| **CURIO-030** | **High** | `RESOLVED` (`v2.9.2`) | `Exporting` | `Exporting` | `CurioiOS/Views/Document/MobileDocumentDetailView.swift:854-886` | `CurioiOS` | Revealed .secret and .group([.secret]) Passwords Persist in View @State Across Auto-Lock and Manual Vault Lock, Allowing Unauthenticated Clipboard Export From Locked Documents |
| **CURIO-031** | **High** | `RESOLVED` (`v2.9.2`) | `Exporting` | `Exporting`, `CSV Handling` | `CurioiOS/Views/MobilePinnedAndNewCollectionViews.swift:1205-1241` | `CurioiOS` | iOS Search Tab File Export Writes Plaintext Protected-Collection Data to temporaryDirectory/CurioExports Without FileProtectionType.complete and Never Cleans Up Temp Files on Share Dismissal or Vault Lock |
| **CURIO-032** | **High** | `RESOLVED` (`v2.9.2`) | `Exporting` | `Exporting`, `Importing`, `API` | `Packages/CurioCore/Sources/CurioCore/Store/CurioVaultArchiveSupport.swift:121-146` | `CurioCore` | Plaintext Workspace JSON Export (exportPlaintextArchiveData) Leaks CustomRESTCatalogConfig Endpoint Credentials/API Keys and Emits Dangling MediaReference Records Without Bundled Media |
| **CURIO-033** | **High** | `RESOLVED` (`v2.9.2`) | `Exporting` | `Exporting`, `Importing`, `API`, `Apple Shortcuts`, `CSV Handling` | `Packages/CurioCore/Sources/CurioCore/Codecs/SpreadsheetBridgeCodec.swift:209-215, 390-405` | `CurioCore` | Unhydrated Pending Remote Image URLs Are Lost or Stranded Across JSON/CSV Exports, Document Moves, Dictionary Shortcuts, Background AppIntents, and Multi-Device Sync |
| **CURIO-034** | **High** | `RESOLVED` (`v2.9.2`) | `Apple Shortcuts` | `Apple Shortcuts`, `Exporting` | `Curio/Intents/CurioDocumentValueAndNavigationIntents.swift:84-93, 118-138, 326-335, 362-371, 398-407, 434-443, 490-508, 536-545, 573-582, 610-619, 649-664, 692-706` | `Curio, CurioiOS` | 13 Read & Typed-Value AppIntents Capture Unhydrated Pre-Unlock `DocumentRecord` Struct Before `authorizeShortcutsAccess`, Returning Empty/`nil` After Touch ID Succeeds |
| **CURIO-035** | **High** | `RESOLVED` (`v2.9.2`) | `Apple Shortcuts` | `Apple Shortcuts`, `Exporting` | `Packages/CurioCore/Sources/CurioCore/Automation/CurioVaultSessionShortcutsExtensions.swift:135-256` | `CurioCore, Curio, CurioiOS` | `.secret` Schema Type-Downgrade, Enumeration, and Deletion via `Add or Configure Field`, `Delete Field`, and Secret Group Assignment Stripping Gaps |
| **CURIO-036** | **High** | `RESOLVED` (`v2.9.2`) | `Apple Shortcuts` | `Apple Shortcuts`, `Exporting`, `CSV Handling`, `Importing` | `Packages/CurioCore/Sources/CurioCore/Automation/CurioVaultSessionShortcutsExtensions.swift:190-196, 233-235, 711-731` | `CurioCore, Curio, CurioiOS` | Cross-Collection Links, Reciprocal Inverse Injection, and Formula/Rollup Exports Bypass Target Collection .disabled/.requireBiometrics Policies and Leak Locked Document Short IDs & Counts |
| **CURIO-037** | **High** | `RESOLVED` (`v2.9.2`) | `Exporting` | `Exporting`, `Apple Shortcuts` | `Packages/CurioCore/Sources/CurioCore/Automation/CurioVaultSessionShortcutsExtensions.swift:258-269` | `CurioCore` | Apple Shortcuts .requireBiometrics Authentication Bypass in shortcutsEligibleSavedViews, CurioSavedViewEntityQuery, CurioFieldEntityQuery, and CurioFindViewsIntent Exports Saved Views, Schema Fields, and Formulas Without Biometric Prompt |
| **CURIO-038** | **High** | `RESOLVED` (`v2.9.2`) | `Apple Shortcuts` | `Apple Shortcuts` | `Curio/Intents/CurioExtendedEntitiesAndFindIntents.swift:51-175, 623-707, 1049-1317` | `Curio, CurioiOS` | All 10 Shared List (`PicklistDefinition`) EntityQueries and AppIntents Bypass Vault Lock State, Per-Collection Shortcuts Policy, and Read Audit Logging |
| **CURIO-039** | **High** | `RESOLVED` (`v2.9.2`) | `Apple Shortcuts` | `Apple Shortcuts`, `Importing`, `CSV Handling`, `API` | `Curio/Store/CurioProStore.swift:145-186, 242-286` | `Curio, CurioiOS, CurioCore, CurioWatch` | Cold-Launch CurioProStore StoreKit 2 Entitlement Race Falsely Caps or Blocks Paid Pro Subscribers in Headless Shortcuts and Cold-Launch Share Extension CSV Drains |
| **CURIO-040** | **High** | `RESOLVED` (`v2.9.2`) | `Apple Shortcuts` | `Apple Shortcuts` | `Curio/Intents/CurioAppIntents.swift:946-1023` | `Curio, CurioiOS` | `CurioCalculateSummaryIntent` Silently Returns Total Document Count for Non-Existent Field Names and Ignores `.checkbox` Fields on `.percentTrue` |
| **CURIO-041** | **High** | `RESOLVED` (`v2.9.2`) | `Apple Shortcuts` | `Apple Shortcuts`, `Importing`, `CSV Handling` | `scripts/generate_starter_shortcuts.py:66-68, 250-299, 345-397, 420-440, 480-539` | `Curio, CurioiOS, CurioCore` | Bundled Showcase `.shortcut` Workflows Drop/Erase `.date` Fields on Unformatted `CurrentDate` Tokens, Target Non-Existent Template Columns, and Misconfigure `WFPropertyVariableAggrandizement` |
| **CURIO-042** | **High** | `RESOLVED` (`v2.9.2`) | `Importing` | `Importing`, `CSV Handling`, `Apple Shortcuts` | `Packages/CurioCore/Sources/CurioCore/Codecs/SpreadsheetBridgeCodec.swift:581-688` | `CurioCore` | Intra-batch duplicate collision in planSpreadsheetUpsert emits duplicate UUIDs and clobbers later row updates with stale Row 1 data |
| **CURIO-043** | **High** | `RESOLVED` (`v2.9.2`) | `Importing` | `Importing`, `CSV Handling`, `Apple Shortcuts` | `Packages/CurioCore/Sources/CurioCore/Store/CurioVaultSessionStore.swift:1040-1092` | `CurioCore` | upsertSpreadsheetData leaks created schema fields on failure, drops forward intra-batch links in memory, and over-stamps sync HLCs |
| **CURIO-044** | **High** | `RESOLVED` (`v2.9.2`) | `Importing` | `Importing`, `CSV Handling`, `API`, `Apple Shortcuts` | `Packages/CurioCore/Sources/CurioCore/Database/SQLiteDatabase.swift:1256-1300` | `CurioCore` | Cross-collection Short ID collisions silently desynchronize in-memory DocumentRecord.shortID from SQLite and emit 8-char IDs |
| **CURIO-045** | **High** | `RESOLVED` (`v2.9.2`) | `CSV Handling` | `CSV Handling`, `Importing`, `Exporting`, `Apple Shortcuts` | `Packages/CurioCore/Sources/CurioCore/Codecs/SpreadsheetBridgeCodec.swift:628-648` | `CurioCore` | Spreadsheet upsert unconditionally overwrites unchanged .address cells, wiping stored GPS coordinates, place labels, and map overrides |
| **CURIO-046** | **High** | `RESOLVED` (`v2.9.2`) | `CSV Handling` | `CSV Handling`, `Importing`, `Exporting`, `Apple Shortcuts` | `Packages/CurioCore/Sources/CurioCore/Codecs/CSVAndJSONCodec.swift:45-63` | `CurioCore` | Formula-injection neutralization bypass (+inf/-nan/+0x floats, fullwidth triggers, CRLF) and incomplete stripFormulaEscapePrefix corrupting '= cells, headers, and links |
| **CURIO-047** | **High** | `RESOLVED` (`v2.9.2`) | `CSV Handling` | `CSV Handling`, `Importing`, `Exporting` | `Packages/CurioCore/Sources/CurioCore/Models/FieldValue.swift:1125-1140` | `CurioCore` | Locale-dependent and 4-decimal-capped .decimal / .currency CSV export causes 1,000x multiplication on round-trip in comma-decimal locales |
| **CURIO-048** | **High** | `RESOLVED` (`v2.9.2`) | `CSV Handling` | `CSV Handling`, `Importing`, `Apple Shortcuts`, `API` | `Packages/CurioCore/Sources/CurioCore/Models/FieldValue.swift:1294-1394` | `CurioCore` | parseFlexibleNumberString flips negative currency with leading symbol ("$-45.00", "USD -45.00") to positive, parses arbitrary text/dates as numbers, and admits NaN/Infinity |
| **CURIO-049** | **High** | `RESOLVED` (`v2.9.2`) | `CSV Handling` | `CSV Handling`, `Importing`, `Exporting`, `Apple Shortcuts`, `API` | `Packages/CurioCore/Sources/CurioCore/Codecs/SpreadsheetBridgeCodec.swift:758-766` | `CurioCore` | Multi-document relationship (.documents) round-trip splits on commas and deletes links to records whose titles contain commas |
| **CURIO-050** | **High** | `RESOLVED` (`v2.9.2`) | `CSV Handling` | `CSV Handling`, `Importing`, `Apple Shortcuts` | `Packages/CurioCore/Sources/CurioCore/Codecs/CSVAndJSONCodec.swift:152-163` | `CurioCore` | UTF-16 Excel exports, Windows-1252 characters (€), binary files, and European semicolon CSVs are corrupted by CSV/delimited decoders |
| **CURIO-051** | **High** | `RESOLVED` (`v2.9.2`) | `CSV Handling` | `CSV Handling`, `Importing`, `Exporting`, `Apple Shortcuts` | `Packages/CurioCore/Sources/CurioCore/Models/FieldValue.swift:1455-1564` | `CurioCore` | Two-digit year CSV dates ("5/1/26") parse as 0026 AD (2,000 years ago) and UTC ISO timestamps shift calendar days across timezones |
| **CURIO-052** | **High** | `RESOLVED` (`v2.9.2`) | `CSV Handling` | `CSV Handling`, `Importing`, `Exporting`, `Apple Shortcuts`, `API` | `Packages/CurioCore/Sources/CurioCore/Codecs/SpreadsheetBridgeCodec.swift:694-740` | `CurioCore` | parseKeyValueAssignments, stringifyJSONValue, and parseKeyValueOrDelimitedClipboard Corrupt 'Key: URL?a=b' Lines, Single-Document JSON Array Envelopes, and Nested JSON Objects (NextSTEP Plists) |
| **CURIO-053** | **Medium** | `RESOLVED` (`v2.9.2`) | `API` | `API`, `Importing`, `Apple Shortcuts` | `Packages/CurioCore/Sources/CurioCore/Catalog/CatalogService.swift:80-170` | `CurioCore` | Missing HTTP Status Validation, Zero 429/503 Backoff, and Misleading providerDisabled Error Masking Across CatalogService |
| **CURIO-054** | **Medium** | `RESOLVED` (`v2.9.2`) | `API` | `API`, `Importing`, `Apple Shortcuts` | `Packages/CurioCore/Sources/CurioCore/Catalog/CatalogService.swift:863-875` | `CurioCore` | Unescaped Query and Path Delimiters in Custom REST Catalog Templates and Brandfetch Search URLs |
| **CURIO-055** | **Medium** | `RESOLVED` (`v2.9.2`) | `API` | `API`, `Apple Shortcuts` | `Packages/CurioCore/Sources/CurioCore/Store/CurioVaultSessionURLRouter.swift:28-210` | `CurioCore` | curio:// URL Router Bypasses Per-Collection Automation Policies, and URL Automation Token / Brave & Proxy Keychain Controls Have Zero UI Wiring |
| **CURIO-056** | **Medium** | `RESOLVED` (`v2.9.2`) | `Apple Shortcuts` | `Apple Shortcuts`, `Exporting`, `Importing`, `API` | `Curio/ViewModels/WorkspaceStore.swift:1205-1264` | `Curio / CurioiOS / CurioCore` | Split-Brain curio:// Deep-Link Interception Drops Widget Chart, Saved-View, and iOS Search Parameters and Bypasses macOS Offline Web Clips Guard |
| **CURIO-057** | **Medium** | `RESOLVED` (`v2.9.2`) | `API` | `API` | `Curio/DesignSystem/CurioAddressMapUI.swift:63-150` | `Curio` | Unthrottled MKLocalSearch Batch Geocoding Triggers MKError.loadingThrottled and Permanently Poisons Session failedQueries Cache |
| **CURIO-058** | **Medium** | `RESOLVED` (`v2.9.2`) | `API` | `API`, `Importing` | `Curio/Views/Modals/FormulaWebImageAndRecipesModals.swift:322-368` | `Curio` | Unbounded Main-Actor Full-Resolution Bitmap Decompression Without 12,000px / 100MP Bomb Guards in Remote Image Preview Grids |
| **CURIO-059** | **Medium** | `RESOLVED` (`v2.9.2`) | `API` | `API`, `Importing` | `CurioiOS/Views/Document/MobileDocumentEditorSheet.swift:147-164, 1824-1886` | `CurioiOS / Curio` | Uncancelled Editor & Web-Image Tasks Race Stale Results, Mutate Collection Schemas Before Save, Drop Late Covers on iOS Save, and Orphan MediaVault Files |
| **CURIO-060** | **Medium** | `RESOLVED` (`v2.9.2`) | `API` | `API`, `Importing`, `Apple Shortcuts` | `CurioWatch/ViewModels/WatchWorkspaceStore.swift:142-149, 205-246` | `CurioWatch / CurioiOS` | Pre-Pairing Watch Starter Seeding Creates Divergent Duplicate Collections After iPhone Pairing, and WCSessionDelegate Blocks WatchConnectivity Delivery Thread Synchronously |
| **CURIO-061** | **Medium** | `RESOLVED` (`v2.9.2`) | `Importing` | `Importing`, `CSV Handling`, `Apple Shortcuts` | `Packages/CurioCore/Sources/CurioCore/WebClips/ShareSheetDocumentBridge.swift:851-976` | `CurioCore` | Inconsistent Free-Tier 100-Document Cap Enforcement: Silent Truncation in upsertSpreadsheetData, Misleading Error in Clone Document, and Cap Bypasses in Share Spools, Watch Shortcuts, and Cross-Collection Archive Reassignment |
| **CURIO-062** | **Medium** | `RESOLVED` (`v2.9.2`) | `Importing` | `Importing`, `API` | `Packages/CurioCore/Sources/CurioCore/WebClips/WebClipService.swift:216-307` | `CurioCore` | WebClipMetadataParser Mid-Scalar UTF-8 Slice Mojibake, Double HTML-Entity Unescaping, Quoted-'>' Meta Truncation, and og:image HTTP Shadowing |
| **CURIO-063** | **Medium** | `RESOLVED` (`v2.9.2`) | `Importing` | `Importing`, `CSV Handling` | `Packages/CurioCore/Sources/CurioCore/Database/SQLiteDatabase.swift:1491-1559` | `CurioCore` | bulkUpsertDocumentsLocked Falsely Stamps field_hlc Clear Events on Relationship Fields and Exposes Locked-Collection document_links While Locked |
| **CURIO-064** | **Medium** | `RESOLVED` (`v2.9.2`) | `Exporting` | `Exporting`, `Apple Shortcuts`, `API`, `CSV Handling` | `Packages/CurioCore/Sources/CurioCore/Codecs/SpreadsheetBridgeCodec.swift:349-425` | `CurioCore` | SpreadsheetBridgeCodec.encodeJSONRecordsData Coerces Boolean, Date, Empty, and Leading-Zero String Formulas via numericValue and Overwrites Duplicate Field Names |
| **CURIO-065** | **Medium** | `RESOLVED` (`v2.9.2`) | `Exporting` | `Exporting`, `Apple Shortcuts`, `Importing` | `Packages/CurioCore/Sources/CurioCore/Store/CurioVaultSessionStore.swift:2201-2248` | `CurioCore` | .group of .secret (groupItemKind == .secret) Scrubbing & Redaction Gaps in moveDocument, Apple Shortcuts Summary Aggregates, and stripSecretFieldAssignments |
| **CURIO-066** | **Medium** | `RESOLVED` (`v2.9.2`) | `Exporting` | `Exporting` | `Packages/CurioCore/Sources/CurioCore/Models/CurioWidgetSnapshot.swift:1333-1406` | `CurioCore` | Widget Snapshot Export Bugs: referencedUnlockedMediaSHAs() Deletes rediscoverItems Thumbnails, macOS lockCollectionSession Leaves Widget Snapshot & Selection Stale, and App Group Files Bypass excludeFromSystemBackups |
| **CURIO-067** | **Medium** | `RESOLVED` (`v2.9.2`) | `Exporting` | `Exporting` | `Packages/CurioCore/Sources/CurioCore/Store/CurioVaultArchiveSupport.swift:186-222` | `CurioCore` | makeEncryptedArchiveSnapshot() Synchronously Loads and Base64-Encodes All Full-Resolution MediaVault Files Into RAM Simultaneously (~4x MediaVault Size Peak Heap / iOS Jetsam OOM) |
| **CURIO-068** | **Medium** | `RESOLVED` (`v2.9.2`) | `Exporting` | `Exporting` | `Curio/Views/DocumentInspectorView.swift:1234-1252` | `Curio` | macOS Image Export (saveMediaReferenceToDisk & saveImageToDisk) Writes Re-Encoded PNG Bytes Into .jpg/.heic/.gif/.webp Filenames Instead of Exporting Original MediaVault Bytes |
| **CURIO-069** | **Medium** | `RESOLVED` (`v2.9.2`) | `Apple Shortcuts` | `Apple Shortcuts` | `CurioiOS/ViewModels/MobileWorkspaceStore.swift:84-92, 387-390, 1598-1602, 1650-1657` | `Curio, CurioiOS` | Direct `coreStore` Shortcuts Mutations Desynchronize Live UI State, iOS `Open View` Drops Saved View Filters/Sort, and Background Debounce Tasks Race Process Suspension |
| **CURIO-070** | **Medium** | `RESOLVED` (`v2.9.2`) | `Apple Shortcuts` | `Apple Shortcuts` | `Curio/Intents/CurioAppIntents.swift:689-743` | `Curio, CurioiOS, CurioCore` | `CurioFindDocumentsIntent` Bypasses SQLite FTS5 Index with O(N*M) Formula Evaluation and `shortcutsDocumentsInSavedView` Sorts Relationship Columns by Random UUID Strings |
| **CURIO-071** | **Medium** | `RESOLVED` (`v2.9.2`) | `CSV Handling` | `CSV Handling`, `Importing` | `Packages/CurioCore/Sources/CurioCore/Codecs/CSVAndJSONCodec.swift:273-418` | `CurioCore` | CSV schema inference never infers .date columns, strips leading zeros from codes, turns 0/1 integer counts into .checkbox, truncates .select options at row 40, and wipes non-numeric 'Price'/'Cost'/'Amount' columns |
| **CURIO-072** | **Medium** | `RESOLVED` (`v2.9.2`) | `CSV Handling` | `CSV Handling`, `Importing`, `Exporting` | `Packages/CurioCore/Sources/CurioCore/Models/FieldValue.swift:1144-1152` | `CurioCore` | Spreadsheet round-trip drops seconds on .timeInterval >= 1 hour, wipes Group-of-Rating ('★★★★☆') cells, fails to clamp .rating to 0...5, and fragments single-item Groups containing semicolons |
| **CURIO-073** | **Medium** | `RESOLVED` (`v2.9.2`) | `CSV Handling` | `CSV Handling`, `Importing`, `Apple Shortcuts` | `Packages/CurioCore/Sources/CurioCore/Codecs/SpreadsheetBridgeCodec.swift:504-560` | `CurioCore` | planSpreadsheetUpsert binds duplicate column headers to the same field (allowing blank duplicate columns to erase values) and re-creates >80-char headers on every sync |
| **CURIO-074** | **Medium** | `RESOLVED` (`v2.9.2`) | `CSV Handling` | `CSV Handling`, `Importing`, `Apple Shortcuts` | `Packages/CurioCore/Sources/CurioCore/Automation/CurioShortcutsBridge.swift:805-839` | `CurioCore` | Quick Recipes clipboard parser misclassifies RFC-4180 quoted-header CSVs and semicolon CSVs as plain lines, creating garbage documents |
| **CURIO-075** | **Medium** | `RESOLVED` (`v2.9.2`) | `CSV Handling` | `CSV Handling`, `Exporting`, `Apple Shortcuts` | `Packages/CurioCore/Sources/CurioCore/Codecs/SpreadsheetBridgeCodec.swift:291-296` | `CurioCore` | escapeMarkdownCell leaves backslashes before pipes unescaped (\| -> \\|) and misses standalone CR / Unicode line breaks, corrupting Markdown table columns and rows |
| **CURIO-076** | **Medium** | `RESOLVED` (`v2.9.2`) | `CSV Handling` | `CSV Handling`, `Importing`, `Exporting` | `Curio/Views/Modals/SettingsModalSheet.swift:836-885` | `Curio` | macOS Spreadsheet actions and Settings subpage read/overwrite hidden background collection when viewing Pinned or fail against fallback collection |
| **CURIO-077** | **Low** | `RESOLVED` (`v2.9.2`) | `Exporting` | `Exporting`, `CSV Handling`, `Apple Shortcuts` | `Packages/CurioCore/Sources/CurioCore/Store/CurioVaultSessionStore.swift:1015-1037` | `CurioCore` | ASCII-Only Export Filename Sanitization Collapses Non-Latin / Unicode Names to Underscores ('__.csv') and documentJSONString Allows Fields Named 'id'/'shortID' to Overwrite Metadata |
| **CURIO-078** | **Low** | `RESOLVED` (`v2.9.2`) | `CSV Handling` | `CSV Handling`, `Exporting` | `CurioiOS/Views/MobileSyncAndSettingsViews.swift:1005-1212` | `CurioiOS` | iOS SpreadsheetsImportExportSettingsPage .fileExporter hardcodes UTType.data instead of format-specific CSV/TSV/Markdown/JSON content types |
| **CURIO-079** | **Low** | `RESOLVED` (`v2.9.2`) | `Exporting` | `Exporting`, `CSV Handling` | `CurioiOS/Views/CurioiOSRootView.swift:1470-1474` | `CurioiOS` | iOS Collection & Document Share Actions Ignore Active Search/Sort Filters and Concatenate Raw Internal JSON Payloads Alongside Human-Readable Summaries |
| **CURIO-080** | **Low** | `RESOLVED` (`v2.9.2`) | `Importing` | `Importing` | `Packages/CurioCore/Sources/CurioCore/WebClips/ShareSheetDocumentBridge.swift:1065-1138` | `CurioCore` | ShareSheetDocumentBridge.buildMappedFieldValue Injects Untyped .text Values Into Numeric, Currency, and Computed Columns on Parse Failure |
| **CURIO-081** | **Low** | `RESOLVED` (`v2.9.2`) | `Importing` | `Importing`, `CSV Handling` | `CurioiOS/ViewModels/MobileWorkspaceStore.swift:1435-1453` | `CurioiOS` | iOS onOpenURL Retains Uncleaned .curioarchive Copies in Documents/Inbox and Drops Incoming .json / .csv Files |

---

## 5.1 Critical Severity Findings (13)

### CURIO-001: Unbounded In-Memory Buffering Before 15 MB Check in NetworkBoundaryGuard.secureFetch Causes OOM / Share Extension Jetsam

- **Status:** `RESOLVED` in `v2.9.2` (Build `39`) — Regression-verified in `Audit*BugTests.swift` (`CurioCoreTests` & `CurioTests`)
- **Severity:** `Critical`
- **Primary Subsystem:** `API`
- **Affected Subsystems:** `API`, `Importing`, `Apple Shortcuts`, `CSV Handling`
- **Target Module:** `CurioCore`
- **File:** `Packages/CurioCore/Sources/CurioCore/Security/SecurityVault.swift` (Lines `1867-1871`)
- **Symbol:** `public static func secureFetch(request:policy:timeoutInterval:)`

#### Root Cause

`NetworkBoundaryGuard.secureFetch` calls `let (data, response) = try await session.data(for: request)` at line 1867 and only checks `guard data.count <= maxPayloadBytes` (`15 * 1024 * 1024`) at line 1868 after `URLSession` has already buffered the complete upstream HTTP payload into contiguous RAM. Neither `response.expectedContentLength` nor streaming byte accumulation is checked during transfer.

#### Reproduction Scenario

1. Disable Offline Mode and import a CSV with 4 remote image URLs (hydrated concurrently by `hydratePendingRemoteImages`), share a URL in the iOS/macOS Share Extension (`WebClipMetadataParser.fetchMetadata`), or configure a Custom REST catalog endpoint pointing to a large file or endless chunked stream (e.g., 500 MB).
2. `NetworkBoundaryGuard.secureFetch` awaits `session.data(for: request)`, buffering the entire 500 MB body in memory (up to 4x concurrently during hydration) before reaching `guard data.count <= maxPayloadBytes`.
3. The iOS/macOS Share Extension (~120 MB jetsam limit) or main app terminates with an OOM crash before `CurioSecurityError.responseTooLarge` can be thrown.

#### Concrete Fix

Stream responses incrementally via `URLSession.bytes(for:)` and fail fast on `HTTPURLResponse.expectedContentLength` before allocating beyond `maxPayloadBytes`:

```swift
let (asyncBytes, response) = try await session.bytes(for: request)
guard let http = response as? HTTPURLResponse else {
    throw CurioSecurityError.unsafeURL("Invalid HTTP response.")
}
if http.expectedContentLength > Int64(maxPayloadBytes) {
    asyncBytes.task.cancel()
    policy.recordOutboundAttempt(host: host, method: method, outcome: "Blocked (Content-Length > 15MB)", wasBlocked: true)
    throw CurioSecurityError.responseTooLarge(maxPayloadBytes)
}
var buffer = Data()
if http.expectedContentLength > 0 {
    buffer.reserveCapacity(min(Int(http.expectedContentLength), maxPayloadBytes))
}
for try await byte in asyncBytes {
    if buffer.count >= maxPayloadBytes {
        asyncBytes.task.cancel()
        policy.recordOutboundAttempt(host: host, method: method, outcome: "Blocked (Payload > 15MB)", wasBlocked: true)
        throw CurioSecurityError.responseTooLarge(maxPayloadBytes)
    }
    buffer.append(byte)
}
```

### CURIO-002: Encrypted .curioarchive Backups >25 MB Decompressed JSON Permanently Fail Restore, Lack Bounded LZFSE Decompression, Freeze @MainActor During 600k-Round PBKDF2, and Lose Post-Restore Sync HLC Conflicts

- **Status:** `RESOLVED` in `v2.9.2` (Build `39`) — Regression-verified in `Audit*BugTests.swift` (`CurioCoreTests` & `CurioTests`)
- **Severity:** `Critical`
- **Primary Subsystem:** `Exporting`
- **Affected Subsystems:** `Exporting`, `Importing`, `API`, `CSV Handling`
- **Target Module:** `CurioCore`
- **File:** `Packages/CurioCore/Sources/CurioCore/Codecs/CSVAndJSONCodec.swift` (Lines `434-564`)
- **Symbol:** `public static func decodeWorkspaceArchive(_:) / public static func decodeEncryptedWorkspaceArchive(_:secret:)`

#### Root Cause

1) Size-limit mismatch between export and restore (`CSVAndJSONCodec.swift:434-564`): `encodeEncryptedWorkspaceArchive` enforces no size check on export, and `decodeEncryptedWorkspaceArchive` (line 525) checks outer `.curioarchive` bytes against `maxArchiveBytes` (250 MB), decrypts and LZFSE-decompresses `plainJSON`, and forwards `plainJSON` to `decodeWorkspaceArchive(plainJSON)` (line 563) — which enforces the 25 MB CSV `maxImportBytes` cap (line 435). Because Base64 + pretty-printed JSON inflates bundled `mediaAssets` by ~35–40%, any workspace with >~18 MB of images exports cleanly as a `.curioarchive` yet permanently fails on restore with `CurioCodecError.payloadTooLarge(25 MB)`.
2) Unbounded LZFSE decompression bomb (`line 556`): `(decryptedPayload as NSData).decompressed(using: .lzfse)` buffers arbitrary gigabytes in RAM before any output byte limit is checked.
3) `@MainActor` UI freeze: 600,000-round PBKDF2-HMAC-SHA256 + full-workspace Base64 serialization/compression runs synchronously on `@MainActor` in `SettingsModalSheet.swift`, `MobileSyncAndSettingsViews.swift`, and `CurioiOSApp.swift`.
4) Post-restore HLC conflict loss (`CurioVaultArchiveSupport.swift:45-117`): `bulkImportArchive` commits historical `updatedAt` records without calling `syncCoordinator.recordLocalFieldEdits`, so linked CloudKit/LAN/Watch peers with newer `FieldHLCStamp`s or `deleted_entities` tombstones overwrite or delete the restored backup on the next sync.

#### Reproduction Scenario

1. Add ~18 MB of photos across collections and create an Encrypted Workspace Backup (`.curioarchive`) via Settings -> Back Up Workspace (`SettingsModalSheet.swift:1401` or `MobileSyncAndSettingsViews.swift:1188`). `makeEncryptedArchiveSnapshot` Base64-encodes original + thumbnail media into pretty-printed JSON (~28 MB), LZFSE-compresses and encrypts it, and saves the `.curioarchive` without error (while freezing `@MainActor` during 600,000 PBKDF2 rounds).
2. Attempt to restore that `.curioarchive` via Restore from Backup: `decodeEncryptedWorkspaceArchive` (`line 525`) validates `data.count <= maxArchiveBytes` (`250 MB`), decrypts and decompresses the 28 MB `plainJSON`, and calls `decodeWorkspaceArchive(plainJSON)` (`line 563`), which enforces `guard data.count <= maxImportBytes` (`25 MB`, `line 435`) and fails with `"Import file exceeds 25 MB safety limit."` — rendering the valid backup permanently unrestorable.
3. Even for smaller `< 25 MB` backups, if Device A and Device B are linked via CloudKit/LAN/Watch, deleting or editing documents at `T2` and then restoring a `T1` backup (`T1 < T2`) on Device A calls `bulkImportArchive(..., scheduleSync: true)` without updating `field_hlc`; on sync, Device B's `T2` `FieldHLCStamp`s and `deleted_entities` tombstones (`CurioSyncCoordinatorAndTransports.swift:511, 560-583`) override the `T1` backup and revert the restored data.

#### Concrete Fix

```swift
import Compression

// 1. Parameterize `decodeWorkspaceArchive` so plaintext `.curiojson` keeps `maxImportBytes` (25 MB)
// while authenticated `.curioarchive` backups can decode up to `maxDecompressedArchiveBytes` (e.g. 350 MB):
public static let maxDecompressedArchiveBytes = 350 * 1024 * 1024

public static func decodeWorkspaceArchive(
    _ data: Data,
    maxBytes: Int = maxImportBytes
) throws -> CurioWorkspaceArchive {
    guard data.count <= maxBytes else {
        throw CurioCodecError.payloadTooLarge(maxBytes)
    }
    // ... existing JSONDecoder logic ...
}

// 2. Replace unbounded `(decryptedPayload as NSData).decompressed(using: .lzfse)` in `decodeEncryptedWorkspaceArchive`
// with a streaming `compression_stream` helper capped strictly at `maxDecompressedArchiveBytes`:
private static func boundedDecompressLZFSE(_ compressed: Data, maxOutputBytes: Int) throws -> Data {
    if compressed.isEmpty { return Data() }
    var dummyDst = UInt8(0)
    var dummySrc = UInt8(0)
    var stream = compression_stream(
        dst_ptr: &dummyDst, dst_size: 0,
        src_ptr: &dummySrc, src_size: 0,
        state: nil
    )
    guard compression_stream_init(&stream, COMPRESSION_STREAM_DECODE, COMPRESSION_LZFSE) == COMPRESSION_STATUS_OK else {
        throw CurioSecurityError.invalidBackupArchive
    }
    defer { compression_stream_destroy(&stream) }

    let chunkSize = 65_536
    let dstChunk = UnsafeMutablePointer<UInt8>.allocate(capacity: chunkSize)
    defer { dstChunk.deallocate() }

    var output = Data()
    try compressed.withUnsafeBytes { rawSrc in
        guard let basePtr = rawSrc.baseAddress?.assumingMemoryBound(to: UInt8.self) else {
            throw CurioSecurityError.invalidBackupArchive
        }
        stream.src_ptr = basePtr
        stream.src_size = rawSrc.count

        while true {
            stream.dst_ptr = dstChunk
            stream.dst_size = chunkSize
            let status = compression_stream_process(&stream, Int32(COMPRESSION_STREAM_FINALIZE.rawValue))
            let produced = chunkSize - stream.dst_size
            if produced > 0 {
                if output.count + produced > maxOutputBytes {
                    throw CurioCodecError.payloadTooLarge(maxOutputBytes)
                }
                output.append(dstChunk, count: produced)
            }
            if status == COMPRESSION_STATUS_END {
                break
            } else if status != COMPRESSION_STATUS_OK {
                throw CurioSecurityError.invalidBackupArchive
            }
        }
    }
    return output
}

// Inside `decodeEncryptedWorkspaceArchive`:
let plainJSON: Data
if envelope.compression == "lzfse" {
    plainJSON = try boundedDecompressLZFSE(decryptedPayload, maxOutputBytes: maxDecompressedArchiveBytes)
} else {
    guard decryptedPayload.count <= maxDecompressedArchiveBytes else {
        throw CurioCodecError.payloadTooLarge(maxDecompressedArchiveBytes)
    }
    plainJSON = decryptedPayload
}
return try decodeWorkspaceArchive(plainJSON, maxBytes: maxDecompressedArchiveBytes)

// 3. Also validate size in `encodeEncryptedWorkspaceArchive`, run 600k-round PBKDF2 archive encode/decode off `@MainActor` via `Task.detached(priority: .userInitiated)`, and in `CurioVaultArchiveSupport.bulkImportArchive` stamp fresh monotonic HLCs (`syncCoordinator.recordLocalFieldEdits(docID: doc.id, editedFieldIDs: Set(doc.values.keys))`) when `scheduleSync == true` so restored backups propagate cleanly across linked peers.
```

### CURIO-003: Silent Data Loss in Encrypted Backup (.curioarchive): makeEncryptedArchiveSnapshot() Exports Empty Shell Documents and Nil Vault DEK When RAM-Only Vault Is Locked, Permanently Wiping Protected Collections on Restore

- **Status:** `RESOLVED` in `v2.9.2` (Build `39`) — Regression-verified in `Audit*BugTests.swift` (`CurioCoreTests` & `CurioTests`)
- **Severity:** `Critical`
- **Primary Subsystem:** `Exporting`
- **Affected Subsystems:** `Exporting`, `Importing`
- **Target Module:** `CurioCore`
- **File:** `Packages/CurioCore/Sources/CurioCore/Store/CurioVaultArchiveSupport.swift` (Lines `148-223`)
- **Symbol:** `public func makeEncryptedArchiveSnapshot() throws -> CurioWorkspaceArchive`

#### Root Cause

In CurioVaultArchiveSupport.swift:150-213, makeEncryptedArchiveSnapshot() wraps database.fetchAllDocuments() inside vaultKeyManager.withEphemeralSyncUnlockIfAvailable (SecurityVault.swift:1017-1032). When RAM-Only Passphrase Mode is enabled and the session is currently locked (volatileSessionKey == nil), withEphemeralSyncUnlockIfAvailable intentionally skips loading any key (!isRAMOnlyPassphraseMode at SecurityVault.swift:1023) — and even in Everyday Keychain Mode, try? loadEverydayKeyIntoVolatileSession() swallows Keychain read failures. Neither macOS SettingsModalSheet.swift:1367-1380 nor iOS MobileSyncAndSettingsViews.swift:1176-1195 unlocks vaultKeyManager before exporting (both call authenticateBiometricsOrPasscode, which only runs LAContext without populating volatileSessionKey). Crucially, database.fetchAllDocuments() (SQLiteDatabase.swift:1041-1133) does NOT throw CurioSecurityError.vaultLocked when cipher.isVaultKeyAvailable == false; instead, isCollectionHydrationAllowed(colID) evaluates to false for every locked collection, silently emitting shell DocumentRecords with values: [:] and coverBanner: nil, omitting vaultKeyMaterialBase64 (nil at line 220), and dropping all encrypted .cenc attachments because try? mediaVault.loadImageData(..., decryptionKey: nil) fails at lines 190-201. When the user later restores this .curioarchive via bulkImportArchive (line 45), SQLiteDatabase.upsertDocumentLocked executes DELETE FROM document_values WHERE doc_id = ?, permanently wiping every document's encrypted fields and cover art.

#### Reproduction Scenario

1. Create a protected collection ('Protect with password / Face ID' enabled) containing documents with fields and images, and enable RAM-Only Passphrase Mode in Settings -> Privacy & Security -> Decryption Key.
2. Lock protected collections (Cmd+L or 'Lock Protected Collections') so volatileSessionKey is nil.
3. Open Settings -> Spreadsheets, Import & Export -> 'Back Up Workspace (.curioarchive)…', enter a backup passphrase, and pass the Touch ID / Face ID prompt.
4. Export succeeds with zero warnings, producing a valid .curioarchive file whose locked documents all have values == [:] and coverBanner == nil.
5. Unlock the vault and restore that .curioarchive via 'Restore from Backup…': bulkUpsertArchive overwrites the live SQLite rows with empty values, permanently destroying all protected collection data.

#### Concrete Fix

```swift
public func makeEncryptedArchiveSnapshot() throws -> CurioWorkspaceArchive {
    let allFields = fieldsByCollection.values.flatMap { $0 }
    let lockedColIDs = Set(collections.filter(\.isLocked).map(\.id))
    let hasSecretFields = allFields.contains {
        $0.kind == .secret || ($0.kind == .group && $0.configuration.groupItemKind == .secret)
    }
    return try vaultKeyManager.withEphemeralSyncUnlockIfAvailable {
        if (!lockedColIDs.isEmpty || hasSecretFields) && !vaultKeyManager.isVaultKeyAvailable {
            throw CurioSecurityError.vaultLocked
        }
        let activeKey: SymmetricKey?
        if !lockedColIDs.isEmpty || hasSecretFields {
            activeKey = try vaultKeyManager.resolveOrCreateActiveKey()
        } else {
            activeKey = vaultKeyManager.unlockedSymmetricKey
        }
        let dekBytes = activeKey?.withUnsafeBytes { Data($0) }
        let (docs, _) = try database.fetchAllDocuments(unlockedCollectionIDs: lockedColIDs)

        var refsByHash: [String: (ref: MediaReference, hasLockedRef: Bool)] = [:]
        var orderedHashes: [String] = []
        for doc in docs {
            let isLockedDoc = lockedColIDs.contains(doc.collectionID)
            let collectRef: (MediaReference) -> Void = { ref in
                if var existing = refsByHash[ref.sha256] {
                    existing.hasLockedRef = existing.hasLockedRef || isLockedDoc
                    refsByHash[ref.sha256] = existing
                } else {
                    refsByHash[ref.sha256] = (ref, isLockedDoc)
                    orderedHashes.append(ref.sha256)
                }
            }
            if let banner = doc.coverBanner { collectRef(banner) }
            for val in doc.values.values {
                if case .media(let ref) = val {
                    collectRef(ref)
                } else if case .group(let items) = val {
                    for item in items {
                        if case .media(let ref) = item { collectRef(ref) }
                    }
                }
            }
        }

        var bundled: [BundledArchiveMediaAsset] = []
        bundled.reserveCapacity(orderedHashes.count)
        for sha in orderedHashes {
            guard let entry = refsByHash[sha] else { continue }
            let origBytes = try? mediaVault.loadImageData(
                for: entry.ref,
                preferOriginal: true,
                isLockedDomain: entry.hasLockedRef ? true : nil,
                decryptionKey: activeKey
            )
            let thumbBytes = try? mediaVault.loadImageData(
                for: entry.ref,
                preferOriginal: false,
                isLockedDomain: entry.hasLockedRef ? true : nil,
                decryptionKey: activeKey
            )
            if origBytes != nil || thumbBytes != nil {
                bundled.append(
                    BundledArchiveMediaAsset(
                        reference: entry.ref,
                        originalBase64: origBytes?.base64EncodedString(),
                        thumbnailBase64: thumbBytes?.base64EncodedString()
                    )
                )
            }
        }

        return CurioWorkspaceArchive(
            collections: collections,
            picklists: picklists,
            fields: allFields,
            savedViews: savedViews,
            documents: docs,
            vaultKeyMaterialBase64: dekBytes?.base64EncodedString(),
            mediaAssets: bundled.isEmpty ? nil : bundled
        )
    }
}
```

### CURIO-004: Cross-Device .curioarchive Restore Causes Split-Key Corruption on Vault DEK Mismatch (Undecryptable .secret Envelopes and .cenc Media) and Lacks Atomic SQLite/MediaVault Rollback

- **Status:** `RESOLVED` in `v2.9.2` (Build `39`) — Regression-verified in `Audit*BugTests.swift` (`CurioCoreTests` & `CurioTests`)
- **Severity:** `Critical`
- **Primary Subsystem:** `Importing`
- **Affected Subsystems:** `Importing`, `Exporting`
- **Target Module:** `CurioCore`
- **File:** `Packages/CurioCore/Sources/CurioCore/Store/CurioVaultArchiveSupport.swift` (Lines `10-111`)
- **Symbol:** `public func bulkImportArchive(_ archive: CurioWorkspaceArchive, freeTierCapPerCollection: Int? = nil, scheduleSync: Bool = true) throws -> Bool`

#### Root Cause

1) Unrebound `.secret` and `.group([.secret])` ciphertexts (`CurioVaultArchiveSupport.swift:16-46`, `SecurityVault.swift:1192-1199`): `makeEncryptedArchiveSnapshot()` exports raw `EncryptedSecretEnvelope` values sealed under `HKDF<SHA256>(sourceVaultDEK)` (`curio.vault.hkdf.v2`) or legacy `curio.master.aes256.v1`. On restore, `try? vaultKeyManager.importRestoredArchiveDEK(rawDEK)` returns early whenever the destination device already has an initialized `verifierAccount` with a different local Vault DEK `K_local`, preserving `K_local` while writing all archive `.secret` and `.group([.secret])` envelopes encrypted under `K_source` verbatim into SQLite — making every restored password permanently fail AES-GCM authentication.
2) Split-key `.cenc` media corruption (`lines 82-99`): When the destination device has `K_local` but its session is currently locked (`unlockedSymmetricKey == nil`), `let encKey = vaultKeyManager.unlockedSymmetricKey ?? restoredVaultKey ?? (try? vaultKeyManager.resolveOrCreateActiveKey())` selects `restoredVaultKey` (`K_source`) to encrypt incoming `.cenc` media files on disk, rendering restored locked images permanently undecryptable under `K_local`.
3) Non-atomic SQLite vs. `MediaVault` commit (`lines 45-110`): `database.bulkUpsertArchive(effectiveArchive)` commits SQLite at line 45 before media restoration runs, and lines 91/101 swallow `writeIncomingSyncedMedia` errors with `try?` without rolling back SQLite or staged media files.

#### Reproduction Scenario

1. On Device A, create a collection with an Encrypted Password (.secret) field and a Group of Encrypted Passwords, save a document with secrets, and export an encrypted .curioarchive.
2. On Device B, open Curio, create any protected collection (or tap Settings -> Privacy & Security -> Decryption Key -> Reveal Decryption Key) so Device B provisions its own local Vault DEK.
3. On Device B, restore Device A's .curioarchive via Settings -> Spreadsheets, Import & Export -> Restore from Backup… using the archive passphrase.
4. Open the restored document on Device B and tap Reveal (eye icon) on the password field: authentication succeeds, but SecretFieldCipher.decrypt throws decryptionFailed (swallowed by try?) because the envelope is still encrypted under Device A's HKDF key.

#### Concrete Fix

```swift
// In SecretFieldCipher (SecurityVault.swift), add:
public func reencryptArchiveSecretValue(
    _ value: FieldValue,
    sourceVaultDEK: SymmetricKey,
    collectionID: UUID,
    docID: UUID,
    fieldID: UUID
) throws -> FieldValue {
    let sourceHKDF = Self.deriveHKDFSecretFieldKey(from: sourceVaultDEK)
    func rewrap(_ env: EncryptedSecretEnvelope) throws -> FieldValue {
        if env.keyIdentifier == Self.demoShowcaseKeyIdentifier {
            return .secret(env)
        }
        guard env.keyIdentifier == Self.vaultHKDFKeyIdentifier,
              let combined = Data(base64Encoded: env.combinedCiphertextBase64),
              let box = try? AES.GCM.SealedBox(combined: combined) else {
            return .secret(env)
        }
        let aads = [
            Self.v2AAD(collectionID: collectionID, docID: docID, fieldID: fieldID),
            Self.v2AAD(collectionID: collectionID, docID: nil, fieldID: fieldID)
        ]
        for aad in aads {
            if let clear = try? AES.GCM.open(box, using: sourceHKDF, authenticating: aad),
               let plain = String(data: clear, encoding: .utf8) {
                let rebound = try encrypt(plaintext: plain, collectionID: collectionID, fieldID: fieldID, docID: docID)
                return .secret(rebound)
            }
        }
        return .secret(env)
    }
    switch value {
    case .secret(let env):
        return try rewrap(env)
    case .group(let items):
        return .group(try items.map { item in
            if case .secret(let env) = item { return try rewrap(env) }
            return item
        })
    default:
        return value
    }
}

// In CurioVaultArchiveSupport.swift bulkImportArchive, before `try database.bulkUpsertArchive(effectiveArchive)`:
if let restoredVaultKey {
    let localKey = try vaultKeyManager.resolveOrCreateActiveKey()
    let restoredBytes = restoredVaultKey.withUnsafeBytes { Data($0) }
    let localBytes = localKey.withUnsafeBytes { Data($0) }
    if restoredBytes != localBytes {
        effectiveArchive.documents = try effectiveArchive.documents.map { doc in
            var updated = doc
            for (fid, val) in doc.values {
                switch val {
                case .secret, .group:
                    updated.values[fid] = try cipher.reencryptArchiveSecretValue(
                        val,
                        sourceVaultDEK: restoredVaultKey,
                        collectionID: doc.collectionID,
                        docID: doc.id,
                        fieldID: fid
                    )
                default:
                    break
                }
            }
            return updated
        }
    }
}

// Additionally in `bulkImportArchive` (lines 82-110): always encrypt restored locked media exclusively with `localKey` (never falling back to a mismatched `restoredVaultKey`), track newly staged MediaVault file URLs, and remove staged files / propagate errors instead of swallowing `writeIncomingSyncedMedia` failures with `try?`.
```

### CURIO-005: bulkImportArchive leaks locked-collection media as unencrypted plaintext on disk when Free Tier cap truncates documents

- **Status:** `RESOLVED` in `v2.9.2` (Build `39`) — Regression-verified in `Audit*BugTests.swift` (`CurioCoreTests` & `CurioTests`)
- **Severity:** `Critical`
- **Primary Subsystem:** `Importing`
- **Affected Subsystems:** `Importing`, `Exporting`
- **Target Module:** `CurioCore`
- **File:** `Packages/CurioCore/Sources/CurioCore/Store/CurioVaultArchiveSupport.swift` (Lines `10-119`)
- **Symbol:** `public func bulkImportArchive(_ archive: CurioWorkspaceArchive, freeTierCapPerCollection: Int?, scheduleSync: Bool) throws -> Bool`

#### Root Cause

In `CurioVaultSessionStore.bulkImportArchive` (lines 10-119), lines 25-43 truncate `effectiveArchive.documents` to `freeTierCapPerCollection`, but `effectiveArchive.mediaAssets` is not filtered. Lines 56-81 then build `lockedHashes` and `unlockedHashes` solely from `effectiveArchive.documents`. At line 100, the condition `if unlockedHashes.contains(sha) || (!lockedHashes.contains(sha))` treats every `mediaAssets` entry not in `lockedHashes` as unlocked and writes its original and thumbnail bytes to `MediaVault` in unencrypted plaintext (`isLockedCollection: false`, `encryptionKey: nil`). Consequently, every locked-collection image belonging to a document dropped by `freeTierCapPerCollection` (or any unreferenced asset present in `mediaAssets`) is persisted unencrypted on disk.

#### Reproduction Scenario

1. On Device A (Curio Pro), create a biometric/passphrase-locked collection (`isLocked == true`) containing more documents with photos than `CurioProStore.freeDocumentCapPerCollection`, then export an encrypted `.curioarchive`.
2. On Device B (running on the Free Tier before unlocking Pro), import that `.curioarchive` via `WorkspaceStore.importWorkspaceArchive` / `MobileWorkspaceStore.restoreWorkspaceArchive` (which passes `freeTierCapPerCollection`).
3. `bulkImportArchive` truncates `effectiveArchive.documents` at lines 25-43, omits the capped locked documents' image hashes from `lockedHashes` (lines 56-81), and then executes `if unlockedHashes.contains(sha) || (!lockedHashes.contains(sha))` at line 100—writing every capped locked document's private photos to `MediaVault/Originals/<sha>.<ext>` and `MediaVault/Thumbnails/<sha>_thumb.jpg` in unencrypted plaintext on disk.

#### Concrete Fix

```swift
// Classify hashes across ALL original `archive.documents` for security domain knowledge,
// AND strictly restore ONLY media assets actually referenced by `effectiveArchive.documents`
// (never writing unreferenced or capped-out locked assets to the plaintext partition):
var effectiveLockedHashes = Set<String>()
var effectiveUnlockedHashes = Set<String>()
for doc in effectiveArchive.documents {
    let isLockedDoc = lockedColIDs.contains(doc.collectionID)
    let recordHash: (MediaReference) -> Void = { ref in
        if isLockedDoc {
            effectiveLockedHashes.insert(ref.sha256)
        } else {
            effectiveUnlockedHashes.insert(ref.sha256)
        }
    }
    if let banner = doc.coverBanner {
        recordHash(banner)
    }
    for val in doc.values.values {
        if case .media(let ref) = val {
            recordHash(ref)
        } else if case .group(let items) = val {
            for item in items {
                if case .media(let ref) = item {
                    recordHash(ref)
                }
            }
        }
    }
}

for asset in bundledMedia {
    let sha = asset.reference.sha256
    // Skip any asset not referenced by an imported document (e.g. dropped by Free Tier cap or unreferenced).
    guard effectiveLockedHashes.contains(sha) || effectiveUnlockedHashes.contains(sha) else {
        continue
    }
    let origData = asset.originalBase64.flatMap { Data(base64Encoded: $0) }
    let thumbData = asset.thumbnailBase64.flatMap { Data(base64Encoded: $0) }
    guard origData != nil || thumbData != nil else { continue }

    if effectiveLockedHashes.contains(sha) {
        guard let encKey else { throw CurioSecurityError.vaultLocked }
        try mediaVault.writeIncomingSyncedMedia(
            reference: asset.reference,
            thumbnailPlaintextBytes: thumbData,
            originalPlaintextBytes: origData,
            isLockedCollection: true,
            encryptionKey: encKey,
            writeOriginals: true
        )
    }
    if effectiveUnlockedHashes.contains(sha) {
        try mediaVault.writeIncomingSyncedMedia(
            reference: asset.reference,
            thumbnailPlaintextBytes: thumbData,
            originalPlaintextBytes: origData,
            isLockedCollection: false,
            encryptionKey: nil,
            writeOriginals: true
        )
    }
}
```

### CURIO-006: Locked-Collection Downgrade and Split-Ciphertext Corruption When Importing Plaintext JSON Workspace Archive

- **Status:** `RESOLVED` in `v2.9.2` (Build `39`) — Regression-verified in `Audit*BugTests.swift` (`CurioCoreTests` & `CurioTests`)
- **Severity:** `Critical`
- **Primary Subsystem:** `Importing`
- **Affected Subsystems:** `Importing`, `Exporting`
- **Target Module:** `CurioCore`
- **File:** `Packages/CurioCore/Sources/CurioCore/Database/SQLiteDatabase.swift` (Lines `666-722`)
- **Symbol:** `private func upsertCollectionLocked(_ collection: CollectionSchema) throws`

#### Root Cause

In SQLiteDatabase.upsertCollectionLocked(_:) (lines 667-673), downgrading an existing locked collection (`wasLocked && !collection.isLocked`) is only blocked when `!cipher.isVaultKeyAvailable`. In Everyday Keychain Mode (or RAM-Only Passphrase Mode once any single protected collection or `.secret` field has been unlocked during the session), `vaultCipher.isVaultKeyAvailable` is `true` globally — even for other locked collections that are NOT in `unlockedCollectionIDs`. When `bulkUpsertArchive(_:)` (lines 1441-1468) imports a plaintext `.json` workspace archive containing a `CollectionSchema` with `isLocked == false` whose `id` matches an existing `is_locked == 1` collection, line 699 (`ON CONFLICT(id) DO UPDATE SET ... is_locked = excluded.is_locked`) silently overwrites `collections.is_locked = 0` without calling `transitionCollectionLockState` or re-keying existing `vault_enc` rows and `.cenc` media files. Immediately afterward, lines 1454-1468 re-query `SELECT id, is_locked FROM collections`, omit the downgraded collection from `lockedColIDs`, and write all incoming documents for that collection in cleartext into `document_values` and `documents_fts` (lines 1367-1414), stripping at-rest encryption and exposing them to global search and plaintext exports without biometric authentication. Worse, any pre-existing documents in that collection not overwritten by the archive retain `value_tag = 'vault_enc'` / `cover_media_tag = 'vault_enc'` under `is_locked = 0`; on the next cold launch (`isVaultKeyAvailable == false`), `fetchAllDocumentsLocked` treats the collection as unlocked (`isCollectionHydrationAllowed == true`), fails `cipher.decryptRecordValue` at lines 1076-1083 and 1119-1127, renders every existing record blank with no lock UI to recover it, and throws `CurioSecurityError.vaultLocked` on edit (line 1233).

#### Reproduction Scenario

1. Create Collection A (mark Protected/Locked, add 2 documents) and Collection B (mark Protected/Locked, add 1 document).
2. Unlock only Collection B via Touch ID / Face ID (leaving Collection A locked in the UI, while `vaultKeyManager.isVaultKeyAvailable` is now `true` in memory).
3. Craft or import an older plaintext `.json` workspace archive (via File -> Import Workspace Backup) containing Collection A's `id` with `"isLocked": false` and 1 new or updated document.
4. Observe that Collection A immediately loses its lock badge (`collections.is_locked = 0`), the imported document is stored in plaintext and searchable in `documents_fts` without authenticating for Collection A, and after quitting and relaunching Curio, the pre-existing documents in Collection A load with empty fields and cannot be unlocked from the UI.

#### Concrete Fix

Never permit `upsertCollectionLocked` (or `bulkUpsertArchive`) to silently flip `collections.is_locked` from `1` to `0` (or `0` to `1` without migrating existing rows). Lock-state transitions must go exclusively through `transitionCollectionLockState(collectionID:toLocked:)`:

```swift
private func upsertCollectionLocked(_ collection: CollectionSchema) throws {
    var effectiveCollection = collection
    if let existingLocked = try fetchCollectionIsLockedFlagLocked(collection.id) {
        if existingLocked && !collection.isLocked {
            // Never allow archive/upsert to downgrade an existing locked collection to plaintext;
            // explicit biometric unlock + transitionCollectionLockState is required.
            effectiveCollection.isLocked = true
        } else if !existingLocked && collection.isLocked {
            guard let cipher = vaultCipher, cipher.isVaultKeyAvailable else {
                throw CurioSecurityError.vaultLocked
            }
        }
    } else if collection.isLocked {
        if let cipher = vaultCipher, !cipher.isVaultKeyAvailable {
            throw CurioSecurityError.vaultLocked
        }
    }
    // Use `effectiveCollection.isLocked` in the INSERT / ON CONFLICT UPDATE bindings (and migrate existing rows if upgrading 0 -> 1).
```

### CURIO-007: Destructive Pre-Commit App Group Spool Wiping and Swallowed Ingestion Failures Permanently Destroy Shared Web Clips, Documents, and CSV Imports

- **Status:** `RESOLVED` in `v2.9.2` (Build `39`) — Regression-verified in `Audit*BugTests.swift` (`CurioCoreTests` & `CurioTests`)
- **Severity:** `Critical`
- **Primary Subsystem:** `Importing`
- **Affected Subsystems:** `Importing`, `API`, `CSV Handling`
- **Target Module:** `CurioCore`
- **File:** `Packages/CurioCore/Sources/CurioCore/WebClips/ShareSheetDocumentBridge.swift` (Lines `664-1000`)
- **Symbol:** `public func dequeueAllDocumentDrafts() / dequeueAllCSVImportDrafts() / drainPendingShareCSVSpool(freeTierCapPerCollection:queue:)`

#### Root Cause

`WebClipSpoolQueue.dequeueAll()` (`WebClipService.swift:604-646`), `dequeueAllDocumentDrafts()` (`ShareSheetDocumentBridge.swift:664-702`), and `dequeueAllCSVImportDrafts()` (`lines 736-773`) destructively zero-wipe and unlink every `.curiocliptask`, `.curiodoctask`, and `.curiocsvtask` file in the shared App Group container *before* returning payloads to `drainPendingWebClipSpool`, `drainPendingShareDocumentSpool`, or `drainPendingShareCSVSpool` (lines 962-1000) — and lines 683-687 / 755-759 also wipe files if `try? Data(contentsOf: fileURL)` fails transiently under iOS file-protection lock state. Callers (`ShareSheetDocumentBridge.swift:988`, `MobileWebClipsViews.swift:61-95`, `WebClipsWorkspaceSupport.swift:41-71`) then wrap ingestion in `try?`. Any locked RAM-only vault (`CurioSecurityError.vaultLocked`), transient SQLite lock, encoding error, or mid-drain termination permanently destroys all queued user captures with zero alert or retry. Additionally, `drainPendingShareCSVSpool` omits `promptOrHydrateImportedImagesIfNeeded` after CSV ingestion, and `ingestShareDocumentDraft` (`line 861`) does not check `existing.effectiveShortcutsPolicy != .disabled`.

#### Reproduction Scenario

1. Enable RAM-Only Passphrase Mode and lock the `Web Clips` collection (or share multiple items/CSVs via the iOS/macOS Share Extension while the device is low on storage or before first unlock).
2. Capture 3 Web Clips or Share Sheet documents/CSVs in Safari/Files; the Share Extension writes encrypted `.curiocliptask` / `.curiodoctask` / `.curiocsvtask` files into the App Group spool directory.
3. Launch Curio (before entering the RAM-only passphrase, or when `ingestShareDocumentDraft` / `importCSVDataAsCollection` / `ingestWebClipDraft` throws on item 1).
4. `WorkspaceStore` / `MobileWorkspaceStore` calls `try? coreStore.drainPending*Spool()`. `dequeueAllDocumentDrafts()` (`664-702`), `dequeueAllCSVImportDrafts()` (`736-773`), and `dequeueAll()` (`WebClipService.swift:604-646`) immediately zero-wipe and unlink EVERY spooled file on disk before returning the array.
5. `ingestWebClipDraft` then throws `CurioSecurityError.vaultLocked` (or `drainPendingShareCSVSpool` swallows an import failure via `try?` at line 988), permanently destroying all spooled user captures with no error shown and no retry possible.

#### Concrete Fix

```swift
// Split spool consumption into non-destructive `peekAll*()` + per-item `acknowledge*(fileURL:)`
// so spool files are zero-wiped ONLY after SQLite and MediaVault persistence succeeds, and transient
// iOS file-protection read failures leave the spool file intact for the next foreground drain:
public struct SpooledDraftEntry<Payload: Sendable>: Sendable {
    public let fileURL: URL
    public let payload: Payload
}

public func peekDocumentDrafts() throws -> [SpooledDraftEntry<ShareDocumentDraftPayload>] {
    lock.lock()
    defer { lock.unlock() }

    guard let baseDir = resolvedContainerDirectory() else { return [] }
    let spoolDir = baseDir.appendingPathComponent(Self.shareDocumentSubdirectory, isDirectory: true)
    guard FileManager.default.fileExists(atPath: spoolDir.path) else { return [] }

    let files = (try? FileManager.default.contentsOfDirectory(
        at: spoolDir,
        includingPropertiesForKeys: [.creationDateKey],
        options: [.skipsHiddenFiles]
    ))?.filter { $0.pathExtension == "curiodoctask" } ?? []
    guard !files.isEmpty else { return [] }
    let key = try resolveOrCreateSpoolKey(in: baseDir)

    var entries: [SpooledDraftEntry<ShareDocumentDraftPayload>] = []
    for fileURL in files {
        // Do NOT delete `fileURL` if `Data(contentsOf:)` fails due to transient file-protection lock!
        guard let rawData = try? Data(contentsOf: fileURL) else { continue }
        guard let envelope = try? JSONDecoder().decode(SealedShareDocumentEnvelope.self, from: rawData),
              envelope.version == 1 else {
            securelyRemoveFile(at: fileURL)
            continue
        }
        let aad = Self.documentAADBytes(for: envelope.draftID)
        if let sealedBox = try? AES.GCM.SealedBox(combined: envelope.combinedSealData),
           let plaintext = try? AES.GCM.open(sealedBox, using: key, authenticating: aad),
           let draft = try? JSONDecoder().decode(ShareDocumentDraftPayload.self, from: plaintext),
           draft.id == envelope.draftID {
            entries.append(SpooledDraftEntry(fileURL: fileURL, payload: draft))
        } else {
            securelyRemoveFile(at: fileURL)
        }
    }
    entries.sort { $0.payload.createdAt < $1.payload.createdAt }
    return entries
}

public func acknowledgeProcessedSpoolFile(at fileURL: URL) {
    lock.lock()
    defer { lock.unlock() }
    securelyRemoveFile(at: fileURL)
}

// Then in `drainPendingShareDocumentSpool`, `drainPendingShareCSVSpool`, and `drainPendingWebClipSpool`:
// call `acknowledgeProcessedSpoolFile(at: entry.fileURL)` strictly AFTER `ingest*` / `importCSVDataAsCollection` succeeds.
// Also surface or quarantine failed `.curiocsvtask` imports instead of discarding with `try?` at line 988, enforce `existing.effectiveShortcutsPolicy != .disabled` in `ingestShareDocumentDraft`, and trigger `promptOrHydrateImportedImagesIfNeeded` after `drainPendingShareCSVSpool`.
```

### CURIO-008: Share Extension Jetsam via Unbounded Image/CSV Spool Amplification & Missing Pixel-Bomb Guards, Plus Isolated Ephemeral Privacy Policy Bypassing Audit Logs

- **Status:** `RESOLVED` in `v2.9.2` (Build `39`) — Regression-verified in `Audit*BugTests.swift` (`CurioCoreTests` & `CurioTests`)
- **Severity:** `Critical`
- **Primary Subsystem:** `Importing`
- **Affected Subsystems:** `Importing`, `API`, `CSV Handling`
- **Target Module:** `CurioShareExtension / CurioiOSShareExtension`
- **File:** `Curio/ShareExtensionShared/WebClipShareSheetUI.swift` (Lines `218-254, 828-875`)
- **Symbol:** `func loadFromExtensionItems(_:) / private static func loadSanitizedImagePayload(from:)`

#### Root Cause

`WebClipShareViewModel` executes inside macOS/iOS App Extension memory/time limits (~120 MB on iOS) yet: (a) constructs an isolated `com.curiodb.share.ephemeral` `CurioPrivacyPolicy` whose RAM audit log is discarded when the extension exits and never re-reads App Group Offline Mode state; (b) lacks pre-decode byte and pixel-dimension bomb guards in `loadSanitizedImagePayload` / `WebClipMetadataParser.downsampleAndSanitizeImage` and lacks multi-image attachment caps; and (c) multi-layers Base64-in-JSON + AES-GCM + Base64-in-JSON serialization for shared CSVs and image arrays in memory.

#### Reproduction Scenario

1. Share a web URL while Offline Mode is OFF: `WebClipShareViewModel.loadFromExtensionItems` (`lines 219-222`) instantiates `CurioPrivacyPolicy(defaults: UserDefaults(suiteName: "com.curiodb.share.ephemeral") ?? .standard)` with `isOfflineModeEnabled = false`. All outbound OpenGraph HTML and preview image fetches bypass the host app's `CurioPrivacyPolicy.shared.recentOutboundRequests` audit log and ignore mid-flight Offline Mode toggles in the shared App Group container.
2. If the shared URL's server responds slowly or serves chunked payloads, sequential `fetchMetadata` (8s HTML + 6s preview) plus Step A's blocking `getaddrinfo` / full-body buffering stalls `isLoading = true` for 14-21+ seconds; tapping Save cancels `loadTask` (`line 454`) and saves a bare domain stub without the fetched title or preview.
3. Share 8-10 high-resolution photos, a 15,000x15,000 decompression-bomb PNG, or a 22 MB CSV file into the iOS Share Extension: `loadSanitizedImagePayload` (`lines 838-874`) loads unbounded `Data(contentsOf:)` into RAM, `WebClipMetadataParser.downsampleAndSanitizeImage` (`WebClipService.swift:348-382`) decodes without checking pixel dimensions, and `ShareSheetInputSpool.enqueueCSVImportDraft` (`ShareSheetDocumentBridge.swift:716-731`) Base64-JSON-encodes + AES-GCM seals + Base64-envelope-encodes the 22 MB CSV (~95+ MB peak RAM), triggering an immediate iOS Share Extension jetsam kill (~120 MB limit).

#### Concrete Fix

```swift
1. In `WebClipShareViewModel` (`WebClipShareSheetUI.swift:218-254`), replace the isolated `com.curiodb.share.ephemeral` `UserDefaults` policy with an App Group-backed `CurioPrivacyPolicy` (or re-verify `!WebClipSpoolQueue.shared.isOfflineModeEnabledInSharedContainer()` before and after each fetch and persist Share Extension outbound request audit entries into the App Group container so the main app's Outbound Network Activity log remains complete).
2. Bound total Share Extension memory well below iOS's ~120 MB jetsam ceiling: enforce a 15 MB pre-read file-size check in `loadSanitizedImagePayload` (`lines 828-875`), cap multi-image attachment counts (e.g., max 6 downsampled images per share), add `MediaVault`'s `12,000 px` / `100 MP` pixel-dimension check inside `WebClipMetadataParser.downsampleAndSanitizeImage` (`WebClipService.swift:348-382`) before creating a thumbnail with `kCGImageSourceShouldCacheImmediately: true`, and stream/encrypt shared CSV files directly as raw binary files rather than JSON-encoding `Data` as Base64 inside `ShareCSVImportDraftPayload` (`3-4x` RAM amplification).
3. Bound combined OpenGraph + preview image enrichment in `loadFromExtensionItems` with a single 5-second deadline task group (combined with Step A's streaming `URLSession.bytes(for:)` fix so `fetchMetadata` aborts at 384 KB and `fetchDownsampledPreviewImage` aborts at 6 MB during transfer rather than after buffering 15+ MB).
```

### CURIO-009: Blind Shortcut Aliases Force-Disabled in Production and Pre-Auth Name Probing Leaks Locked `.requireBiometrics` Collection Titles

- **Status:** `RESOLVED` in `v2.9.2` (Build `39`) — Regression-verified in `Audit*BugTests.swift` (`CurioCoreTests` & `CurioTests`)
- **Severity:** `Critical`
- **Primary Subsystem:** `Apple Shortcuts`
- **Affected Subsystems:** `Apple Shortcuts`, `Exporting`
- **Target Module:** `Curio, CurioiOS, CurioWatch`
- **File:** `Curio/Intents/CurioAppIntents.swift` (Lines `8-24, 102-115, 152-187, 280-293`)
- **Symbol:** `resolveShortcutsHostStore(), CurioCollectionEntity.from(collection:in:), CurioCollectionEntityQuery.entities(matching:), CurioDocumentEntity.lockedPlaceholder(for:in:)`

#### Root Cause

1) `CurioPrivacyPolicy.useBlindShortcutAliases` (`Packages/CurioCore/Sources/CurioCore/Security/SecurityVault.swift:291-307`) defaults to `true` so iCloud-synced Shortcut graphs persist opaque `CUR-XXXXXXXX` / `DOC-XXXXXXXX` codes rather than plaintext vault titles, yet `resolveShortcutsHostStore()` (`Curio/Intents/CurioAppIntents.swift:10-12`), `CurioApp.init()` (`Curio/App/CurioApp.swift:34`), `CurioiOSApp.init()` (`CurioiOS/CurioiOSApp.swift:53`), and `CurioWatchApp.init()` (`CurioWatch/CurioWatchApp.swift:10`) unconditionally overwrite `CurioPrivacyPolicy.shared.useBlindShortcutAliases = false` in `UserDefaults.standard` whenever `XCTestConfigurationFilePath == nil`, with no UI toggle to re-enable it. 2) Even when `useBlindShortcutAliases` is enabled or a collection is locked under `.requireBiometrics`, `CurioCollectionEntity.from(collection:in:)` (`Curio/Intents/CurioAppIntents.swift:102-115`) and `CurioDocumentEntity.lockedPlaceholder(for:in:)` (`280-293`) emit raw `col.name` instead of `store.shortcutsDisplayTitle(for: col)`. 3) `CurioCollectionEntityQuery.entities(matching:)` (`176-184`) and `CurioFindCollectionsIntent.perform()` (`Curio/Intents/CurioExtendedEntitiesAndFindIntents.swift:606-612`) bypass `shortcutsFindCollection(matching:)`'s locked-vault guard (`Packages/CurioCore/Sources/CurioCore/Automation/CurioShortcutsBridge.swift:165-167`) by matching plaintext `col.name` and `col.subtitle` directly on locked `.requireBiometrics` collections before any biometric authentication occurs.

#### Reproduction Scenario

1. Launch Curio or CurioiOS in a normal non-XCTest build and create a biometric-locked collection named 'Tax Audit 2026' with Shortcuts Policy set to 'Require Biometrics'.
2. Lock all protected collections.
3. In the Shortcuts app (without authenticating via Touch ID / Face ID), run `Find Collections` with `Search Query = "Tax Audit"` or open the `Collection` parameter picker on any Curio action.
4. Observe `CurioPrivacyPolicy.shared.useBlindShortcutAliases` was overwritten to `false` on launch, and `Find Collections` / `CurioCollectionEntityQuery` matches and returns the plaintext locked vault title `'Tax Audit 2026'` into the iCloud-synced Shortcut graph without any biometric prompt.

#### Concrete Fix

1. Remove the `CurioPrivacyPolicy.shared.useBlindShortcutAliases = false` overrides in `Curio/Intents/CurioAppIntents.swift:10-12`, `Curio/App/CurioApp.swift:34`, `CurioiOS/CurioiOSApp.swift:53`, and `CurioWatch/CurioWatchApp.swift:10`, and expose a user-controlled toggle in Settings (`SettingsAutomationAndGuideTabs.swift` / `MobileSyncAndSettingsViews.swift`) while passing `CurioPrivacyPolicy.shared.useBlindShortcutAliases` to `coreStore.buildWidgetSnapshot(useBlindAliases:)` in `MacWidgetWorkspaceSupport.swift:43` and `MobileWidgetAndQuickActionSupport.swift:96`.
2. Update `Curio/Intents/CurioAppIntents.swift` (`CurioCollectionEntity.from`, `CurioCollectionEntityQuery.entities(matching:)`, and `CurioDocumentEntity.lockedPlaceholder`) and `CurioFindCollectionsIntent` (`Curio/Intents/CurioExtendedEntitiesAndFindIntents.swift:606-612`):
```swift
// CurioCollectionEntity.from(collection:in:)
let unlocked = store.shortcutsIsCollectionUnlocked(col)
let count = unlocked ? store.shortcutsDocuments(in: col.id).count : 0
let displayName = unlocked ? store.shortcutsDisplayTitle(for: col) : col.shortcutsAliasCode
return CurioCollectionEntity(
    id: col.id,
    name: displayName,
    documentCount: count,
    iconName: unlocked ? col.iconName : "lock.fill",
    requiresBiometricsPrompt: col.effectiveShortcutsPolicy == .requireBiometrics || !unlocked
)

// CurioCollectionEntityQuery.entities(matching:) lines 176-184 & CurioFindCollectionsIntent lines 606-612:
let canMatchPlaintextName = store.shortcutsIsCollectionUnlocked(col)
    && !CurioPrivacyPolicy.shared.useBlindShortcutAliases
let matchesName = canMatchPlaintextName && (
    col.name.localizedCaseInsensitiveContains(strippedToken)
    || col.subtitle.localizedCaseInsensitiveContains(strippedToken)
)
```

### CURIO-010: Headless Biometric Shortcuts Auth Permanently Unlocks Protected Vaults and 256-Bit Session DEK in Background RAM

- **Status:** `RESOLVED` in `v2.9.2` (Build `39`) — Regression-verified in `Audit*BugTests.swift` (`CurioCoreTests` & `CurioTests`)
- **Severity:** `Critical`
- **Primary Subsystem:** `Apple Shortcuts`
- **Affected Subsystems:** `Apple Shortcuts`, `API`, `Exporting`
- **Target Module:** `CurioCore`
- **File:** `Packages/CurioCore/Sources/CurioCore/Store/CurioVaultSessionStore.swift` (Lines `1650-1664`)
- **Symbol:** `CurioVaultSessionStore.shortcutsAuthenticateBiometrics(for:reason:)`

#### Root Cause

1) When a background Shortcut (`openAppWhenRun == false`) accesses a locked `.requireBiometrics` collection, `authorizeShortcutsAccess(to:actionName:)` (`Packages/CurioCore/Sources/CurioCore/Automation/CurioShortcutsBridge.swift:109-125`) invokes `CurioVaultSessionStore.shortcutsAuthenticateBiometrics(for:reason:)` (`CurioVaultSessionStore.swift:1651-1664`). Upon Touch ID / Face ID approval, lines 1656-1658 call `vaultKeyManager.resolveOrCreateActiveKey()` (caching the 256-bit `volatileSessionKey` in memory), insert `collection.id` into `unlockedCollectionIDs`, and run `reloadFromDatabase()` (decrypting all `vault_enc` rows into `documentsByID`), without re-locking `collection.id` or zeroing `volatileSessionKey` when the intent completes. 2) Because the host app is already inactive/backgrounded during headless `AppIntent` execution, no subsequent `didResignActiveNotification` or SwiftUI `scenePhase -> .background` edge fires to schedule `backgroundAutoLockTask` (`Curio/ViewModels/WorkspaceStore.swift:267-293`, `CurioiOS/ViewModels/MobileWorkspaceStore.swift:326-352`), leaving the vault and DEK unlocked indefinitely in RAM for cross-collection formulas/links, `curio://` URL routes, widget snapshot rebuilds, or unauthenticated cross-collection Shortcuts queries. 3) When `vaultKeyManager.isRAMOnlyPassphraseMode && !vaultKeyManager.isVaultKeyAvailable` (`1655-1661`), `shortcutsAuthenticateBiometrics` prompts Touch ID / Face ID first, succeeds, and then returns `false`, causing `authorizeShortcutsAccess` to throw a misleading `CurioSecurityError.authenticationCancelled` ('Authentication was cancelled or failed').

#### Reproduction Scenario

1. Lock a biometric-protected collection (`isLocked = true`, Shortcuts Policy = `Require Biometrics`) and send Curio to the background (or cold-launch headlessly via Shortcuts).
2. Run a non-foreground Shortcut such as `Calculate Collection Summary` targeting the locked collection and approve the Face ID / Touch ID prompt.
3. Observe `store.unlockedCollectionIDs` now permanently contains `collection.id` and `vaultKeyManager.isVaultKeyAvailable` remains `true` in the backgrounded app process with no `backgroundAutoLockTask` scheduled.
4. Immediately run an unauthenticated Shortcut (`Find Views`, `Get Linked Document`, or a `{Link.Field}` rollup/export from an `.allowed` collection) or trigger a `curio://` action: decrypted data and metadata from the protected vault remain accessible in RAM indefinitely.

#### Concrete Fix

Check `isRAMOnlyPassphraseMode` before prompting biometrics, track whether the vault was only ephemerally unlocked for a background Shortcut when `!isSceneActive` / `!NSApp.isActive`, and automatically re-lock ephemeral Shortcut unlocks once the intent turn finishes:
```swift
public func shortcutsAuthenticateBiometrics(for collection: CollectionSchema, reason: String) async -> Bool {
    if vaultKeyManager.isRAMOnlyPassphraseMode && !vaultKeyManager.isVaultKeyAvailable {
        return false
    }
    guard let delegate = hostDelegate else { return false }
    let wasAlreadyUnlocked = unlockedCollectionIDs.contains(collection.id)
    let hadActiveKey = vaultKeyManager.isVaultKeyAvailable
    let ok = await delegate.vaultSessionRequestAuthenticateBiometrics(reason: reason)
    guard ok else { return false }
    guard (try? vaultKeyManager.resolveOrCreateActiveKey()) != nil else { return false }
    unlockedCollectionIDs.insert(collection.id)
    try? reloadFromDatabase()
    if !wasAlreadyUnlocked {
        scheduleEphemeralShortcutsAutoLock(collectionID: collection.id, scrubSessionKeyIfSoleUnlock: !hadActiveKey)
    }
    return true
}
```

### CURIO-011: Unquoted mid-cell double quotes toggle inQuotes mid-field and swallow subsequent spreadsheet rows and delimiters

- **Status:** `RESOLVED` in `v2.9.2` (Build `39`) — Regression-verified in `Audit*BugTests.swift` (`CurioCoreTests` & `CurioTests`)
- **Severity:** `Critical`
- **Primary Subsystem:** `CSV Handling`
- **Affected Subsystems:** `CSV Handling`, `Importing`, `Apple Shortcuts`
- **Target Module:** `CurioCore`
- **File:** `Packages/CurioCore/Sources/CurioCore/Codecs/SpreadsheetBridgeCodec.swift` (Lines `59-156`)
- **Symbol:** `public static func parseDelimitedRows(_ data: Data, explicitDelimiter: Character? = nil) throws -> [[String]]`

#### Root Cause

In SpreadsheetBridgeCodec.parseDelimitedRows (line 119: `if s == "\"" { inQuotes = true }`), CSVAndJSONCodec.parseCSVRows (CSVAndJSONCodec.swift line 186), and SpreadsheetBridgeCodec.detectDelimiter (line 63: `if scalar == "\"" { inQuotes.toggle() }`), the parser enters quoted-field mode whenever `"` appears anywhere while `!inQuotes`, rather than only when `"` is the very first character of a cell (`currentCell.isEmpty`) per RFC 4180 §2.5-2.6. Apple Numbers, Excel, and Google Sheets do not quote TSV clipboard cells that merely contain an inch mark or quote (e.g. `Monitor\t27" 5K Display`). When Curio encounters `27"`, it drops `"` and sets `inQuotes = true`, causing all subsequent `\t`/`,` column delimiters and `\n`/`\r\n` row terminators to be absorbed into that single cell until another stray `"` appears or EOF is reached (collapsing hundreds of rows into Row 1).

#### Reproduction Scenario

1. Copy two rows from Apple Numbers or a text editor: `Title\tSpec\nStudio Display\t27" 5K Retina\nMacBook Pro\t16-inch M4`.
2. In Curio, run Paste Spreadsheet Rows (Option-Command-V), Import CSV, or Apple Shortcuts 'Sync Spreadsheet into Collection'.
3. Observe that `MacBook Pro` is completely missing as a document; instead, `Studio Display` has `Spec` corrupted to `"27 5K Retina\nMacBook Pro\t16-inch M4"`.

#### Concrete Fix

```swift
// In SpreadsheetBridgeCodec.detectDelimiter(in:):
let firstLine: String = {
    var inQuotes = false
    var atCellStart = true
    var out = String.UnicodeScalarView()
    let scalars = Array(sample.unicodeScalars)
    var idx = 0
    while idx < scalars.count {
        let s = scalars[idx]
        if inQuotes {
            if s == "\"" {
                if idx + 1 < scalars.count && scalars[idx + 1] == "\"" {
                    out.append(s); idx += 2; continue
                }
                inQuotes = false
            }
            out.append(s)
        } else {
            if s == "\"" && atCellStart {
                inQuotes = true
                atCellStart = false
            } else if s == "\n" || s == "\r" {
                break
            } else {
                atCellStart = (s == "," || s == "\t" || s == ";")
                out.append(s)
            }
        }
        idx += 1
    }
    return String(out)
}()

// In both SpreadsheetBridgeCodec.parseDelimitedRows and CSVAndJSONCodec.parseCSVRows:
// Replace `if s == "\"" { inQuotes = true }` in the `else` (!inQuotes) branch with:
if s == "\"" && currentCell.isEmpty {
    inQuotes = true
} else if s == delimiterScalar {
```

### CURIO-012: WatchConnectivity Base64-Padded Envelopes Exceed 65 KB WCSession Limits While Prematurely Committing Watch Sync Cursors

- **Status:** `RESOLVED` in `v2.9.2` (Build `39`) — Core framing/cursor invariants covered in `CurioCoreTests`; `CurioWatch` watchOS target retired
- **Severity:** `Critical`
- **Primary Subsystem:** `API`
- **Affected Subsystems:** `API`
- **Target Module:** `CurioCore`
- **File:** `Packages/CurioCore/Sources/CurioCore/Sync/WatchSyncEnvelopeBridge.swift` (Lines `193-280`)
- **Symbol:** `public func handleInboundFrame(_:) / public func makeOutboundSyncFrame()`

#### Root Cause

`WatchSyncEndpointProcessor` invokes `coordinator.produceOutboundEnvelopeIfNeeded(..., transportID: "watch", channel: .watch)` with default `deferCursorCommit: false` (lines 193, 218, 267), permanently committing the SQLite `"watch"` change-log cursor and advancing `watchSenderNextStep` before `WCSession` accepts or delivers the payload. At the same time, `PaddedSealedEnvelope` pads payloads > 4 KB to 64 KB or 1 MB and JSON+Base64 encodes them (~88 KB / ~1.40 MB), exceeding `WCSession.sendMessageData`'s ~65 KB limit and `transferUserInfo`'s size limits without falling back to `WCSession.transferFile`.

#### Reproduction Scenario

1. Pair an iPhone workspace containing >= 5 documents with 480px thumbnails (or > 4 KB compressed delta/snapshot) with Apple Watch.
2. `PaddedSealedEnvelope` pads the ciphertext into the `64 KB` (`65,536`-byte) or `1 MB` (`1,048,576`-byte) privacy bucket, and `WatchWireFrame.encodeData()` Base64-encodes `paddedPayload` into JSON (~88 KB or ~1.40 MB).
3. Inside `makeOutboundSyncFrame()` (line 267) or `handleInboundFrame` (lines 193, 218), `produceOutboundEnvelopeIfNeeded` runs with `deferCursorCommit: false`, immediately committing `lastExportedSeqByTransport["watch"]` in SQLite and advancing the sender ratchet step in Keychain.
4. `WCSession.sendMessageData` rejects the ~88 KB / ~1.40 MB payload with `WCErrorCodePayloadTooLarge` (~65 KB cap), and `transferUserInfo` rejects the 1.40 MB payload (or in `IOSWatchSessionBridge.pushPendingChanges` lines 228-248, if `!session.isReachable && !session.isWatchAppInstalled`, neither method is called at all). The initial snapshot or delta is permanently lost because `"watch"` cursor has already been committed.

#### Concrete Fix

```swift
1. Pass `deferCursorCommit: true` to `coordinator.produceOutboundEnvelopeIfNeeded` in `WatchSyncEndpointProcessor` (or buffer the last unacknowledged `WatchWireFrame` per epoch/step until confirmed by a `syncAck` / `WCSessionFileTransfer` completion callback) and call `try coordinator.confirmOutboundDelivery(forTransport: "watch")` only after `WCSession` confirms delivery—never before checking `session.isReachable || session.isWatchAppInstalled`.
2. In `IOSWatchSessionBridge.pushPendingChanges()` and `WatchSessionClient.pushPendingChanges()`, route frames with `rawData.count <= 48_000` via `sendMessageData` / `transferUserInfo`, and automatically spill frames `> 48_000` bytes to a temporary `.curiowatch` file sent via `session.transferFile(tempFileURL, metadata: nil)` (handling incoming files in `session(_:didReceive file: WCSessionFile)` on both iOS and watchOS).
```

### CURIO-013: CloudKit Relay Backend Silently Discards Per-Record Save/Fetch Failures, Masks partialFailure Zone Errors, and Lacks Retry-After Backoff

- **Status:** `RESOLVED` in `v2.9.2` (Build `39`) — Regression-verified in `Audit*BugTests.swift` (`CurioCoreTests` & `CurioTests`)
- **Severity:** `Critical`
- **Primary Subsystem:** `API`
- **Affected Subsystems:** `API`
- **Target Module:** `CurioCore`
- **File:** `Packages/CurioCore/Sources/CurioCore/Sync/ZeroKnowledgeiCloudRelay.swift` (Lines `911-1015`)
- **Symbol:** `internal func fetchZoneChangesPage(since:) / internal func modifyZoneRecords(saving:deletingRecordNames:)`

#### Root Cause

In Swift's async `CloudKit` API, `CKDatabase.modifyRecords(saving:deleting:savePolicy:)` and `CKDatabase.recordZoneChanges(inZoneWith:since:)` report per-record errors as `Result<..., Error>.failure` entries inside their returned dictionaries (or as `CKError.partialFailure`) rather than throwing top-level `CKError.zoneNotFound`. `LiveCloudKitZoneRelayBackend.modifyZoneRecords` (`line 1010`) discards the return tuple with `_ =`, and `fetchZoneChangesPage` (`lines 918-927`) silently `continue`s over failed `modResults` while advancing `newToken`. Neither method handles `CKError.retryAfterSeconds` backoff for `.requestRateLimited` / `.serviceUnavailable` / `.zoneBusy`.

#### Reproduction Scenario

1. Trigger `iCloudRelay.synchronize(using: syncCoordinator)` when CloudKit returns a per-record failure on `outRecord` (e.g., fresh zone missing on first batch resulting in per-item `.zoneNotFound`, iCloud storage `.quotaExceeded`, or `.requestRateLimited`).
2. `privateDB.modifyRecords(saving: saveChunk, deleting: delChunk, savePolicy: .allKeys)` returns `(saveResults, deleteResults)` containing `.failure(CKError)` without throwing a top-level `.zoneNotFound` error (or throws `CKError.partialFailure`, which does not match `where ckError.code == .zoneNotFound`).
3. Line 1010 discards the tuple (`_ = try await ...`), `synchronizeViaCloudKit` (`line 525`) executes `try coordinator.confirmOutboundDelivery(forTransport: "cloudkit")`, and the outbound sync cursor permanently advances even though CloudKit never saved the record.
4. Similarly, if `recordZoneChanges` returns a transient per-record `.failure` in `modResults` (`line 919`), `fetchZoneChangesPage` skips the record with `continue` and persists `newToken`, permanently losing that inbound ratchet step.

#### Concrete Fix

Inspect per-record `saveResults`, `deleteResults`, and `modResults`, unwrap `CKError.partialFailure` for `.zoneNotFound`, and retry transient `CKError` rate-limit/unavailable errors using `ckError.retryAfterSeconds`:

```swift
private func withCloudKitRetry<T>(maxAttempts: Int = 3, _ op: () async throws -> T) async throws -> T {
    var attempt = 0
    while true {
        do {
            return try await op()
        } catch let ckError as CKError {
            attempt += 1
            if ckError.code == .zoneNotFound || ckError.code == .userDeletedZone {
                throw CloudKitZoneDriverError.zoneNotFound
            }
            if ckError.code == .partialFailure,
               let partials = ckError.partialErrorsByItemID?.values {
                if partials.contains(where: { ($0 as? CKError)?.code == .zoneNotFound || ($0 as? CKError)?.code == .userDeletedZone }) {
                    throw CloudKitZoneDriverError.zoneNotFound
                }
            }
            let retryable: Set<CKError.Code> = [.requestRateLimited, .serviceUnavailable, .zoneBusy, .networkUnavailable, .networkFailure]
            guard attempt < maxAttempts, retryable.contains(ckError.code) else {
                throw ckError
            }
            let delay = min(max(ckError.retryAfterSeconds ?? Double(1 << attempt), 0.5), 30.0)
            try await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
        }
    }
}
```
In `modifyZoneRecords`, check every `(recordID, result)` in `saveResults`: if any `result` is `.failure(let err)`, map `.zoneNotFound` to `CloudKitZoneDriverError.zoneNotFound` or throw `err` so `confirmOutboundDelivery(forTransport: "cloudkit")` is NOT called. In `fetchZoneChangesPage`, throw on any `.failure(let err)` in `modResults` instead of `continue`-ing and persisting `newToken`.

---

## 5.2 High Severity Findings (39)

### CURIO-014: Blocking C getaddrinfo Starves Cooperative Thread Pool, Bypasses Timeouts, and Leaves DNS-Rebinding TOCTOU and IP Blocklist Gaps

- **Status:** `RESOLVED` in `v2.9.2` (Build `39`) — Regression-verified in `Audit*BugTests.swift` (`CurioCoreTests` & `CurioTests`)
- **Severity:** `High`
- **Primary Subsystem:** `API`
- **Affected Subsystems:** `API`, `Importing`, `CSV Handling`
- **Target Module:** `CurioCore`
- **File:** `Packages/CurioCore/Sources/CurioCore/Security/SecurityVault.swift` (Lines `1712-1844`)
- **Symbol:** `private static func verifyResolvedAddressesArePublic(hostname:)`

#### Root Cause

`validateOutgoingHTTPSURL` invokes `verifyResolvedAddressesArePublic(hostname:)`, which calls synchronous POSIX `getaddrinfo` directly on Swift Concurrency's limited cooperative thread pool (and inside `RedirectValidatingDelegate`), ignoring both `timeoutInterval` and Swift task cancellation. Furthermore, if `getaddrinfo` returns non-zero (`line 1780`), `verifyResolvedAddressesArePublic` returns early without throwing and still lets `URLSession` perform its own independent DNS resolution, creating a classic DNS-rebinding TOCTOU gap because `URLSession` is not pinned to the validated IP and never verifies the connected socket's remote IP. Finally, `isBlockedIPv4` / `isBlockedIPv6` miss RFC 2544 `198.18.0.0/15` (used by local macOS VM/container bridges), IPv4-compatible `::a.b.c.d`, and non-`/96` embedded IPv4 offsets in `64:ff9b:1::/48`.

#### Reproduction Scenario

1. Concurrently hydrate 4 CSV remote image URLs or run parallel catalog/logo searches against slow/unresponsive DNS domains: 4+ cooperative threads block synchronously inside C `getaddrinfo` for ~30 seconds, ignoring `timeoutInterval` (4–12s) and freezing Swift Concurrency UI/actor tasks.
2. Alternatively, point a Custom REST catalog URL, web clip URL, or CSV remote image URL at an attacker-controlled domain with `TTL=0` returning a public IP on the first query (`getaddrinfo` passes) and `127.0.0.1` or `198.19.249.3` (local macOS VM bridge) on the immediate second query performed by `URLSession`: `URLSession` connects to the internal host unblocked.

#### Concrete Fix

```swift
1. Move DNS resolution off the Swift cooperative thread pool onto a dedicated `DispatchQueue` bounded by `timeoutInterval` and task cancellation, and fail closed (`throw CurioSecurityError.unsafeURL(...)`) when `getaddrinfo` fails rather than falling through to `URLSession`.
2. Enforce post-connection peer IP verification in `RedirectValidatingDelegate` using `URLSessionTaskMetrics` (`transactionMetrics.last?.remoteAddress`) inside `urlSession(_:dataTask:didReceive:completionHandler:)` to abort (`completionHandler(.cancel)`) any connection whose actual socket remote IP satisfies `isBlockedIPv4` / `isBlockedIPv6` (eliminating DNS-rebinding TOCTOU).
3. Harden `isBlockedIPv4` and `isBlockedIPv6` to also block `198.18.0.0/15` (`a == 198 && (b == 18 || b == 19)`), IPv4-compatible IPv6 (`bytes[0..<12].allSatisfy({ $0 == 0 })`), and local-use NAT64 `64:ff9b:1::/48` in its entirety (`bytes[0] == 0x00 && bytes[1] == 0x64 && bytes[2] == 0xFF && bytes[3] == 0x9B && bytes[4] == 0x00 && bytes[5] == 0x01`).
```

### CURIO-015: RedirectValidatingDelegate Silently Returns 3xx on Blocked SSRF/Downgrade Redirects and Misses Port/Query Credential Isolation

- **Status:** `RESOLVED` in `v2.9.2` (Build `39`) — Regression-verified in `Audit*BugTests.swift` (`CurioCoreTests` & `CurioTests`)
- **Severity:** `High`
- **Primary Subsystem:** `API`
- **Affected Subsystems:** `API`, `Importing`
- **Target Module:** `CurioCore`
- **File:** `Packages/CurioCore/Sources/CurioCore/Security/SecurityVault.swift` (Lines `1886-1916`)
- **Symbol:** `internal final class RedirectValidatingDelegate`

#### Root Cause

In `URLSessionTaskDelegate.urlSession(_:task:willPerformHTTPRedirection:newRequest:completionHandler:)`, calling `completionHandler(nil)` (line 1903) tells `URLSession` to stop following redirects and return the `3xx` response as a successful completion rather than failing the request. As a result, `secureFetch` treats SSRF/HTTP-downgrade redirects and mid-flight Offline Mode activation as normal unblocked completions (`wasBlocked: false`). In addition, cross-origin credential stripping checks only `origHost != nextHost` (ignoring `port`) and only strips three headers while leaving query-parameter API keys intact.

#### Reproduction Scenario

1. Fetch a public `https://` URL via Web Clip capture, Custom REST catalog, or remote image import that responds with `HTTP 302 Location: http://169.254.169.254/latest/meta-data/` or `https://127.0.0.1:8080/`.
2. `RedirectValidatingDelegate` calls `completionHandler(nil)` without cancelling the task or storing a security error.
3. `URLSession.data(for:)` completes normally with the `302` `HTTPURLResponse`; `secureFetch` logs `"HTTP 302 (1 KB)"` with `wasBlocked: false` in the Privacy & Security outbound audit log instead of blocking with `CurioSecurityError`.
4. Separately, if a configured custom proxy or API endpoint redirects cross-origin or to a non-443 port while query-string API keys (`?api_key=`, `?key=`, `?c=`, `?token=`) are present, port mismatches and query parameters are not scrubbed.

#### Concrete Fix

Record blocked redirects on `RedirectValidatingDelegate`, cancel the `URLSessionTask`, and compare full origin `(scheme, host, port)` while stripping query credentials (or rejecting cross-origin redirects when query credentials are present):

```swift
final class RedirectValidatingDelegate: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    private let policy: CurioPrivacyPolicy
    private let lock = NSLock()
    private var _blockedError: CurioSecurityError?
    var blockedError: CurioSecurityError? { lock.withLock { _blockedError } }

    init(policy: CurioPrivacyPolicy = .shared) {
        self.policy = policy
    }

    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping (URLRequest?) -> Void
    ) {
        if policy.isOfflineModeEnabled {
            lock.withLock { _blockedError = .offlineModeActive }
            task.cancel()
            completionHandler(nil)
            return
        }
        guard let newURL = request.url else {
            lock.withLock { _blockedError = .unsafeURL("Missing redirect URL.") }
            task.cancel()
            completionHandler(nil)
            return
        }
        do {
            try NetworkBoundaryGuard.validateOutgoingHTTPSURL(newURL)
        } catch let secErr as CurioSecurityError {
            lock.withLock { _blockedError = secErr }
            task.cancel()
            completionHandler(nil)
            return
        } catch {
            lock.withLock { _blockedError = .unsafeURL(error.localizedDescription) }
            task.cancel()
            completionHandler(nil)
            return
        }

        var sanitized = request
        let origHost = response.url?.host?.lowercased()
        let nextHost = newURL.host?.lowercased()
        let origPort = response.url?.port ?? 443
        let nextPort = newURL.port ?? 443
        if origHost != nextHost || origPort != nextPort {
            sanitized.setValue(nil, forHTTPHeaderField: "Authorization")
            sanitized.setValue(nil, forHTTPHeaderField: "X-Subscription-Token")
            sanitized.setValue(nil, forHTTPHeaderField: "Cookie")
            if var comps = URLComponents(url: newURL, resolvingAgainstBaseURL: false),
               let items = comps.queryItems {
                let sensitive = Set(["api_key", "key", "token", "c", "access_token"])
                let filtered = items.filter { !sensitive.contains($0.name.lowercased()) }
                if filtered.count != items.count {
                    comps.queryItems = filtered.isEmpty ? nil : filtered
                    sanitized.url = comps.url
                }
            }
        }
        completionHandler(sanitized)
    }
}
```
Then in `secureFetch`, inspect `if let blocked = delegate.blockedError` in the `catch` / post-await path, log `wasBlocked: true`, and rethrow `blocked`.

### CURIO-016: Share Extension Image Fallback Performs Unguarded Synchronous Network Fetch (Offline-Mode & SSRF Bypass) and Omits Security-Scoped File Access

- **Status:** `RESOLVED` in `v2.9.2` (Build `39`) — Regression-verified in `Audit*BugTests.swift` (`CurioCoreTests` & `CurioTests`)
- **Severity:** `High`
- **Primary Subsystem:** `Importing`
- **Affected Subsystems:** `Importing`, `API`
- **Target Module:** `CurioShareExtension`
- **File:** `Curio/ShareExtensionShared/WebClipShareSheetUI.swift` (Lines `828-855`)
- **Symbol:** `private static func loadSanitizedImagePayload(from provider: NSItemProvider) async -> (data: Data, fileName: String)?`

#### Root Cause

In `WebClipShareViewModel.loadSanitizedImagePayload(from:)` (shared by both `CurioShareExtension` and `CurioiOSShareExtension`, where `CurioShareExtensionAppStore.entitlements` grants `com.apple.security.network.client = true` and `com.apple.security.app-sandbox = true`), the `provider.loadItem(forTypeIdentifier: UTType.image.identifier)` fallback at lines 847-851 executes `if let url = item as? URL, let data = try? Data(contentsOf: url)` with two distinct bugs:
1. Missing `url.isFileURL` check: When a host app shares an `NSItemProvider` registered as `public.image` backed by a remote `http://` or `https://` `NSURL` (common when sharing web images from browsers or hybrid apps), `Data(contentsOf: url)` performs a synchronous, unbounded network download directly on the completion thread — completely bypassing `isOfflineModeEnabledInSharedContainer()`, `NetworkBoundaryGuard.validateOutgoingHTTPSURL` (permitting cleartext `http://`, loopback `127.0.0.1`, RFC1918 LAN hosts, and cloud metadata `169.254.169.254` SSRF), and `maxLoadedShareFileBytes`.
2. Missing `startAccessingSecurityScopedResource()` / `stopAccessingSecurityScopedResource()` and file-size cap: When `url` IS a security-scoped `file://` URL from iCloud Drive or a third-party File Provider (compare `loadSharedFilePayload` at lines 664-669), `Data(contentsOf: url)` lacks security-scoped access bracketing and fails with `NSCocoaErrorDomain Code=257` permission denied, silently dropping the shared image.

#### Reproduction Scenario

1. Enable Offline Mode in Curio Settings (mirrored to App Group via `WebClipSpoolQueue.syncOfflineModeFlagToSharedContainer`).
2. Share an `NSItemProvider` registered for `public.image` whose underlying item representation is an `http://127.0.0.1:8080/test.jpg` (or remote `https://`) `NSURL` rather than a local file representation.
3. Open the Curio Share Sheet: `loadSanitizedImagePayload` falls through to `loadItem` (line 847) and synchronously fetches the remote/loopback URL via `Data(contentsOf: url)` despite Offline Mode and SSRF guards.
4. Conversely, on a physical iOS device or sandboxed macOS build, share an image from a third-party File Provider that vends a security-scoped `file://` URL via `loadItem`: `Data(contentsOf: url)` fails with `Code=257` because `startAccessingSecurityScopedResource()` is never called.

#### Concrete Fix

Restrict `Data(contentsOf:)` in `loadSanitizedImagePayload` strictly to size-bounded, security-scoped `file://` URLs (and optionally route HTTPS image URLs through `WebClipMetadataParser.fetchDownsampledPreviewImage` only when Offline Mode is disabled):

```swift
if let url = item as? URL {
    guard url.isFileURL else {
        continuation.resume(returning: nil)
        return
    }
    let accessed = url.startAccessingSecurityScopedResource()
    defer { if accessed { url.stopAccessingSecurityScopedResource() } }
    let fileSize = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
    guard fileSize > 0, fileSize <= maxLoadedShareFileBytes,
          let data = try? Data(contentsOf: url, options: [.mappedIfSafe]),
          data.count <= maxLoadedShareFileBytes,
          let sanitized = WebClipMetadataParser.downsampleAndSanitizeImage(data) else {
        continuation.resume(returning: nil)
        return
    }
    continuation.resume(returning: (sanitized, url.lastPathComponent))
}
```

### CURIO-017: Fail-Open try? Vault Key Resolution Writes Unencrypted Media to Disk for Locked Collections Across Image Import Paths, and Mid-Flight Lock/Offline Transitions Orphan Downloads

- **Status:** `RESOLVED` in `v2.9.2` (Build `39`) — Regression-verified in `Audit*BugTests.swift` (`CurioCoreTests` & `CurioTests`)
- **Severity:** `High`
- **Primary Subsystem:** `Importing`
- **Affected Subsystems:** `Importing`, `API`, `CSV Handling`, `Apple Shortcuts`
- **Target Module:** `CurioCore`
- **File:** `Packages/CurioCore/Sources/CurioCore/Store/CurioVaultRemoteImageImportSupport.swift` (Lines `74-395`)
- **Symbol:** `public func ingestPendingInlineDataImages(in:scheduleSync:) / public func hydratePendingRemoteImages(in:forceRetryFailed:policy:)`

#### Root Cause

Ten image-to-`MediaVault` ingestion paths (`CurioVaultRemoteImageImportSupport.swift:92, 237, 336, 354, 386`, `CurioVaultSessionStore.swift:1122, 1150, 1714`, `WebClipService.swift:856`, `DocumentEditorModal.swift:1597`, `MobileDocumentEditorSheet.swift:1873`, `FormulaWebImageAndRecipesModals.swift:811`, `MobileFormulaWebImageAndRecipesSheets.swift:725`) resolve the locked-collection encryption key with `col.isLocked ? (try? vaultKeyManager.resolveOrCreateActiveKey()) : nil`. Whenever `resolveOrCreateActiveKey()` throws (e.g., `CurioSecurityError.vaultLocked` in RAM-Only Passphrase Mode, mid-flight auto-lock, or Keychain error), `try?` fails open to `nil`, causing `MediaVault.ingestImageData` to write unencrypted `.png`/`.jpg` originals and thumbnails to disk for a protected collection. In addition, `hydratePendingRemoteImages` neither cancels `activeRemoteImageHydrationTasks` upon `lockAllProtectedCollections()` / Offline Mode activation nor removes newly written `outcome.mediaReference` blobs when a collection locks mid-download.

#### Reproduction Scenario

1. Enable RAM-Only Passphrase Mode (or set Auto-Lock to `"Immediately"` / `"After 1 Minute"`), unlock a Protected Collection (`col.isLocked == true`), and trigger an async image download—either via CSV remote image hydration (`hydratePendingRemoteImages`), Document Editor Auto-Fill cover art (`DocumentEditorModal.swift:1597` / `MobileDocumentEditorSheet.swift:1873`), or Web Image Search (`FormulaWebImageAndRecipesModals.swift:811` / `MobileFormulaWebImageAndRecipesSheets.swift:725`).
2. Background the app or lock protected collections (`⌃⌘L` / auto-lock) just as key resolution runs (or while `hydratePendingRemoteImages` is mid-flight).
3. `try? vaultKeyManager.resolveOrCreateActiveKey()` swallows `CurioSecurityError.vaultLocked` and evaluates `encKey` to `nil`. `MediaVault.ingestImageData` writes the protected collection's downloaded image and 480px thumbnail onto disk as **plaintext `.png`/`.jpg` files** instead of AES-256-GCM `.cenc` ciphertext.
4. Furthermore, toggling Offline Mode ON or locking vaults during `hydratePendingRemoteImages` does not cancel `activeRemoteImageHydrationTasks` or call `group.cancelAll()`; in-flight downloads continue writing unreferenced files into `MediaVault` that line 266 skips attaching without deleting.

#### Concrete Fix

1. Replace fail-open `col.isLocked ? (try? vaultKeyManager.resolveOrCreateActiveKey()) : nil` with fail-closed key resolution across all async media ingestion boundaries (`CurioVaultRemoteImageImportSupport.swift:237, 336`, `CurioVaultSessionStore.swift:1122`, `DocumentEditorModal.swift:1597`, `MobileDocumentEditorSheet.swift:1873`, `FormulaWebImageAndRecipesModals.swift:811`, `MobileFormulaWebImageAndRecipesSheets.swift:725`):
```swift
let encKey: SymmetricKey?
if col.isLocked {
    encKey = try self.vaultKeyManager.resolveOrCreateActiveKey()
} else {
    encKey = nil
}
```
If key resolution throws `CurioSecurityError.vaultLocked`, abort before calling `MediaVault.ingestImageData` so locked-collection media is NEVER written to disk unencrypted.
2. Cancel all `activeRemoteImageHydrationTasks` inside `CurioVaultSessionStore.lockAllProtectedCollections()` and whenever `.curioOfflineModeDidChange` fires with `isOfflineModeEnabled == true`.
3. In `hydratePendingRemoteImages` (`lines 260-274`), if `self.isClosed || policy.isOfflineModeEnabled || !self.isCollectionUnlocked(liveCol)` becomes true while a child task finishes, call `group.cancelAll()` and `if let mediaRef = outcome.mediaReference { try? vault.deleteUnreferencedMedia(mediaRef) }` so orphaned media files are not left on disk.

### CURIO-018: MediaVault.writeIncomingSyncedMedia and bulkImportArchive bypass SHA-256 verification, extension allowlisting, and image bomb checks

- **Status:** `RESOLVED` in `v2.9.2` (Build `39`) — Regression-verified in `Audit*BugTests.swift` (`CurioCoreTests` & `CurioTests`)
- **Severity:** `High`
- **Primary Subsystem:** `Importing`
- **Affected Subsystems:** `Importing`, `API`
- **Target Module:** `CurioCore`
- **File:** `Packages/CurioCore/Sources/CurioCore/Security/MediaVault.swift` (Lines `283-328`)
- **Symbol:** `public func writeIncomingSyncedMedia(reference ref: MediaReference, thumbnailPlaintextBytes: Data?, originalPlaintextBytes: Data?, isLockedCollection: Bool, encryptionKey: SymmetricKey?, writeOriginals: Bool) throws`

#### Root Cause

Unlike `MediaVault.ingestImageData` (lines 52-157)—which enforces `maxImageBytes` (25 MB), `CGImageSource` header validity, `maxDimensionPixels` (12,000 px / 100 MP decompression-bomb limit), allowlisted image extensions, and computes `sha256` directly from the image bytes—`MediaVault.writeIncomingSyncedMedia` (lines 283-328, called by `bulkImportArchive` at `CurioVaultArchiveSupport.swift:91, 101`) trusts `ref.sha256` and `ref.fileExtension` verbatim from decoded archive JSON. `verifiedVaultChildURL` (lines 495-520) only checks that `filename` lacks `/` and is not `.` or `..`. Thus, `writeIncomingSyncedMedia` performs zero SHA-256 digest verification, zero `sha256` hex/extension format validation, and zero byte-size or pixel-dimension bomb validation.

#### Reproduction Scenario

1. Import a `.curiojson` or `.curioarchive` file containing a `mediaAssets` entry whose `reference` specifies either (a) an existing image's `sha256` paired with unrelated `originalBase64` bytes, (b) an arbitrary `fileExtension` such as `"html"` or `"svg"` or a dot-prefixed `sha256` (e.g. `".poison"`), or (c) a compact PNG header declaring 30,000 x 30,000 pixel dimensions.
2. `CurioVaultArchiveSupport.bulkImportArchive` (lines 85-110) passes the decoded Base64 bytes and untrusted `asset.reference` straight to `MediaVault.writeIncomingSyncedMedia` without calling `ingestImageData`.
3. `writeIncomingSyncedMedia` writes the unverified bytes directly into `Originals/` and `Thumbnails/`, poisoning the content-addressed cache (since `ingestImageData` and `writeIncomingSyncedMedia` skip writing when a file at `<sha256>.<ext>` already exists), placing non-image extensions inside `Originals/`, or persisting decompression-bomb images that later crash UI rendering.

#### Concrete Fix

```swift
private static let allowedMediaExtensions: Set<String> = [
    "jpg", "jpeg", "png", "webp", "heic", "gif", "tiff"
]

private static func isValidSHA256Hex(_ candidate: String) -> Bool {
    guard candidate.utf8.count == 64 else { return false }
    return candidate.utf8.allSatisfy { b in
        (b >= 0x30 && b <= 0x39) || (b >= 0x61 && b <= 0x66)
    }
}

private static func validateUntrustedImageBytes(_ bytes: Data) throws {
    guard !bytes.isEmpty, bytes.count <= maxImageBytes else {
        throw CurioSecurityError.responseTooLarge(maxImageBytes)
    }
    let opts: [CFString: Any] = [kCGImageSourceShouldCache: false]
    guard let src = CGImageSourceCreateWithData(bytes as CFData, opts as CFDictionary),
          CGImageSourceGetCount(src) > 0,
          let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any],
          let w = props[kCGImagePropertyPixelWidth] as? Int,
          let h = props[kCGImagePropertyPixelHeight] as? Int,
          w > 0, h > 0 else {
        throw CurioSecurityError.invalidImagePayload
    }
    guard w <= maxDimensionPixels,
          h <= maxDimensionPixels,
          Int64(w) * Int64(h) <= 100_000_000 else {
        throw CurioSecurityError.imageDimensionsExceeded(w, h)
    }
}

public func writeIncomingSyncedMedia(
    reference ref: MediaReference,
    thumbnailPlaintextBytes: Data?,
    originalPlaintextBytes: Data?,
    isLockedCollection: Bool,
    encryptionKey: SymmetricKey?,
    writeOriginals: Bool
) throws {
    let normalizedSHA = ref.sha256.lowercased()
    let normalizedExt = ref.fileExtension.lowercased()
    guard Self.isValidSHA256Hex(normalizedSHA),
          Self.allowedMediaExtensions.contains(normalizedExt) else {
        throw CurioSecurityError.invalidImagePayload
    }
    if let origBytes = originalPlaintextBytes {
        try Self.validateUntrustedImageBytes(origBytes)
        let actualHex = SHA256.hash(data: origBytes).map { String(format: "%02x", $0) }.joined()
        guard actualHex == normalizedSHA else {
            throw CurioSecurityError.invalidImagePayload
        }
    }
    if let thumbBytes = thumbnailPlaintextBytes {
        try Self.validateUntrustedImageBytes(thumbBytes)
    }
    let safeRef = MediaReference(
        sha256: normalizedSHA,
        fileExtension: normalizedExt,
        originalFilename: sanitizeFilename(ref.originalFilename),
        width: ref.width,
        height: ref.height,
        byteSize: ref.byteSize
    )
    // ... proceed using `safeRef` and `normalizedSHA` ...
}
```

### CURIO-019: Multi-Frame Animated Image Decompression Bomb, Fail-Open EXIF/GPS Persistence, and Frame-Timing Stripping in MediaVault.ingestImageData

- **Status:** `RESOLVED` in `v2.9.2` (Build `39`) — Regression-verified in `Audit*BugTests.swift` (`CurioCoreTests` & `CurioTests`)
- **Severity:** `High`
- **Primary Subsystem:** `Importing`
- **Affected Subsystems:** `Importing`
- **Target Module:** `CurioCore`
- **File:** `Packages/CurioCore/Sources/CurioCore/Security/MediaVault.swift` (Lines `52-93`)
- **Symbol:** `public func ingestImageData(_ data: Data, originalFilename: String, stripMetadata: Bool? = nil, encryptionKeyForLockedCollection: SymmetricKey? = nil) throws -> MediaReference`

#### Root Cause

`MediaVault.ingestImageData` (lines 52-93) and `stripSensitiveMetadata(from:fallbackData:)` (lines 160-192) exhibit three tightly coupled image-sanitization vulnerabilities:
1. Multi-Frame Decompression Bomb & Unbounded Re-Encode Expansion: Lines 65-78 inspect `kCGImagePropertyPixelWidth` / `kCGImagePropertyPixelHeight` exclusively at frame index `0` and impose no bound on `CGImageSourceGetCount(initialSource)`. `stripSensitiveMetadata` (lines 161, 173-186) then loops `for index in 0..<count`, decoding every frame into a full uncompressed `CGImage` and accumulating all frames in an in-memory `NSMutableData` destination. An animated GIF or APNG well under 20 MB with hundreds of frames (or a small frame 0 followed by a `12000x12000` frame 1) bypasses frame-0 validation and triggers multi-GB memory exhaustion/OOM. Additionally, formats lacking an ImageIO destination encoder (such as lossy WebP, line 166) are re-encoded as PNG without re-checking `sanitizedImageBytes.count <= Self.maxImageBytes`.
2. Fail-Open EXIF/GPS Metadata Leak: When `shouldStrip == true` (the default privacy setting), if `stripSensitiveMetadata` returns `nil` (for example, a multi-frame image with one corrupt trailing frame at line 174, or an unsupported destination pixel format at line 188), lines 89-92 silently fall back to `sanitizedImageBytes = data`, writing raw unstripped GPS coordinates, camera serial numbers, and MakerApple/EXIF metadata directly to disk.
3. Animated GIF/APNG Destruction: `cleanProps` (lines 177-185) discards `kCGImagePropertyGIFDictionary` and `kCGImagePropertyPNGDictionary` frame delay times and loop counts, collapsing valid animated GIF/APNG imports.

#### Reproduction Scenario

1. Import an animated GIF (< 1 MB) containing a `10x10` frame 0 and 400 `4000x4000` solid-color frames (or a single `25000x25000` frame 1): frame-0 validation at lines 65-78 passes, and `stripSensitiveMetadata` decodes all frames in memory, crashing the app with OOM.
2. Take a JPEG/TIFF containing GPS EXIF tags and append a truncated second image frame in a multi-image container so `CGImageSourceCreateImageAtIndex(source, 1, nil)` returns `nil` at line 174: `stripSensitiveMetadata` returns `nil`, `ingestImageData` falls back to `sanitizedImageBytes = data` (line 90), and the persisted file in `MediaVault/Originals/` retains the user's exact GPS coordinates despite "Strip EXIF & GPS on Import" being enabled.

#### Concrete Fix

Cap frame count and aggregate pixel budget across all frames, preserve safe animation timing keys (`DelayTime`/`UnclampedDelayTime`/`LoopCount`), enforce `maxImageBytes` post-strip, and fail closed instead of persisting raw unstripped bytes when `shouldStrip == true`:

```swift
let frameCount = CGImageSourceGetCount(initialSource)
guard frameCount > 0, frameCount <= 120 else {
    throw CurioSecurityError.invalidImagePayload
}
var totalPixels: Int64 = 0
for idx in 0..<frameCount {
    guard let fProps = CGImageSourceCopyPropertiesAtIndex(initialSource, idx, nil) as? [CFString: Any] else {
        throw CurioSecurityError.invalidImagePayload
    }
    let fw = (fProps[kCGImagePropertyPixelWidth] as? Int) ?? 0
    let fh = (fProps[kCGImagePropertyPixelHeight] as? Int) ?? 0
    guard fw > 0, fh > 0, fw <= Self.maxDimensionPixels, fh <= Self.maxDimensionPixels else {
        throw CurioSecurityError.imageDimensionsExceeded(fw, fh)
    }
    totalPixels += Int64(fw) * Int64(fh)
    guard totalPixels <= 150_000_000 else {
        throw CurioSecurityError.imageDimensionsExceeded(fw, fh)
    }
}
if shouldStrip {
    guard let stripped = Self.stripSensitiveMetadata(from: initialSource, fallbackData: data),
          stripped.count <= Self.maxImageBytes,
          let reSource = CGImageSourceCreateWithData(stripped as CFData, sourceOptions as CFDictionary),
          CGImageSourceGetCount(reSource) > 0 else {
        throw CurioSecurityError.invalidImagePayload
    }
    sanitizedImageBytes = stripped
    finalSource = reSource
} else {
    sanitizedImageBytes = data
    finalSource = initialSource
}
```

### CURIO-020: Premature Deletion of Shared Content-Addressed Media Blobs in deleteUnreferencedMedia and Missing Reference-Counted Orphan Cleanup on Delete, Overwrite, or Lock

- **Status:** `RESOLVED` in `v2.9.2` (Build `39`) — Regression-verified in `Audit*BugTests.swift` (`CurioCoreTests` & `CurioTests`)
- **Severity:** `High`
- **Primary Subsystem:** `Importing`
- **Affected Subsystems:** `Importing`, `API`, `Exporting`
- **Target Module:** `CurioCore`
- **File:** `Packages/CurioCore/Sources/CurioCore/Security/MediaVault.swift` (Lines `337-487`)
- **Symbol:** `public func deleteUnreferencedMedia(_ ref: MediaReference) throws`

#### Root Cause

`MediaVault` stores all imported images content-addressed by `SHA-256(sanitizedImageBytes)` (`Originals/<sha256>.<ext>` and `Thumbnails/<sha256>_thumb.jpg`, lines 94-114), so identical images across multiple documents, fields, or collections share a single physical file pair. Two opposing reference-tracking defects exist:
1. Premature Deletion of Live Shared Media: Despite its name, `MediaVault.deleteUnreferencedMedia(_:)` (lines 477-487) checks zero database or in-memory document references — it unconditionally zero-wipes and unlinks `orig`, `thumb`, `encOrig`, and `encThumb`. While `MediaVault.ingestImageData` accepts `>= 1x1` images (line 71) and CSV/JSON remote hydration accepts `>= 2x2` images (`CurioVaultRemoteImageImportSupport.swift:598`), `CatalogService.downloadAndIngestArtwork` (`CatalogService.swift:192-193`) and `WebImageDiscoveryService.downloadAndIngest` (`WebImageDiscoveryService.swift:444-445`) reject images `< 8x8` *after* `ingestImageData` returns `ref` by calling `try? vault.deleteUnreferencedMedia(ref)`, permanently wiping shared on-disk files already referenced by existing documents.
2. Complete Absence of Orphan Garbage Collection on Delete/Overwrite: `reconcileEncryptionDomains(..., removeOrphanedFiles:)` defaults `removeOrphanedFiles` to `false` (line 337) and is never called with `true` anywhere in the codebase, nor do `attachImageData` (`CurioVaultSessionStore.swift:1094`), `attachDocumentCoverImageData` (`1142`), `setDocumentCoverBanner` (`1131`), `updateDocumentValue`, `deleteDocuments`, `deleteField`, or `deleteCollection` ever collect unreferenced SHA-256 blobs. Replaced or deleted images remain on disk indefinitely — even after the user runs Settings -> "Wipe Deleted Free Space" (`SettingsModalSheet.swift:1129`), which only compacts SQLite. Furthermore, when an unlocked collection containing previously deleted/replaced images is later converted to a Protected Collection (`CurioVaultSessionStore.swift:1211-1228`), `reconcileEncryptionDomains` runs with `removeOrphanedFiles: false`, leaving historical unreferenced plaintext originals and thumbnails unencrypted in `MediaVault` on disk.

#### Reproduction Scenario

1. Premature deletion: Import a small `4x4` PNG swatch/badge image onto Document A via local file picker or CSV remote image hydration (`MediaVault` stores `<sha256>.png`). Next, trigger Catalog Auto-Fill or Web Image Search on Document B where the remote endpoint returns that same `4x4` PNG; `CatalogService.downloadAndIngestArtwork` sees `ref.width < 8` and calls `vault.deleteUnreferencedMedia(ref)`, permanently destroying Document A's image on disk.
2. Orphan leak: Attach a 15 MB photo to Document C, replace it with another photo, and then delete Document C and run "Wipe Deleted Free Space". Inspect `Application Support/Curio/MediaVault/Originals/` and `Thumbnails/`: both deleted photos and thumbnails remain intact on disk forever.

#### Concrete Fix

1. Check minimum pixel dimensions (`minDimension`) inside `ingestImageData` (or before calling `ingestImageData`) so callers never need to call `deleteUnreferencedMedia` on freshly ingested content-addressed hashes.
2. Require an active-reference set in `MediaVault` cleanup and invoke `reconcileEncryptionDomains(..., removeOrphanedFiles: true)` during "Wipe Deleted Free Space" and post-delete maintenance:

```swift
public func deleteMediaIfUnreferenced(_ ref: MediaReference, activeSHA256Set: Set<String>) throws {
    guard !activeSHA256Set.contains(ref.sha256.lowercased()) else { return }
    try deleteUnreferencedMedia(ref)
}
```
And in `CurioVaultSessionStore`, pass `removeOrphanedFiles: true` when compacting/wiping free space (computing `referencedUnlockedImageSHA256` and `referencedLockedImageSHA256` across all `documents` rows in SQLite, including locked `vault_enc` rows via a DB scan or only purging when zero unhydrated locked collections exist).

### CURIO-021: Self-Referential Foreign Key Ordering Violation Aborts Workspace Backup Restore for Sub-Collections and Partial Plaintext Archives

- **Status:** `RESOLVED` in `v2.9.2` (Build `39`) — Regression-verified in `Audit*BugTests.swift` (`CurioCoreTests` & `CurioTests`)
- **Severity:** `High`
- **Primary Subsystem:** `Importing`
- **Affected Subsystems:** `Importing`, `Exporting`
- **Target Module:** `CurioCore`
- **File:** `Packages/CurioCore/Sources/CurioCore/Database/SQLiteDatabase.swift` (Lines `1438-1471`)
- **Symbol:** `public func bulkUpsertArchive(_ archive: CurioWorkspaceArchive) throws`

#### Root Cause

`SQLiteDatabase` enables `PRAGMA foreign_keys = ON;` (line 112) and defines an immediate (non-deferrable) self-referential foreign key `collections.parent_id TEXT REFERENCES collections(id) ON DELETE SET NULL` (line 423), plus immediate `REFERENCES collections(id) ON DELETE CASCADE` constraints on `fields` (line 446), `saved_views` (line 465), and `documents` (line 475). When sub-collections are created or reparented (`WorkspaceStore.reorderSiblingContainers` line 1381; `reparentContainer` line 1416), they receive 0-based `sortOrder` within their parent (`0, 1, ...`), while `fetchAllCollections()` exports collections ordered globally by `ORDER BY sort_order ASC, created_at ASC` (line 568). Consequently, any sub-collection (`sortOrder = 0`) nested inside a second or later root collection/folder (`sortOrder >= 1`) is serialized BEFORE its parent in `.curioarchive` and `.json` exports. Furthermore, `exportPlaintextArchiveData()` (`CurioVaultArchiveSupport.swift:122`) filters out locked parent collections while leaving unlocked child collections' `parentID` pointing to the omitted parent UUID. During restore into a fresh or distinct database (`bulkUpsertArchive`, lines 1441-1452), `upsertCollectionLocked(col)` inserts the child row before the parent row exists (or with a missing parent UUID), immediately throwing `SQLITE_CONSTRAINT_FOREIGNKEY` (`FOREIGN KEY constraint failed`) and rolling back the entire workspace restore.

#### Reproduction Scenario

1. Create two root collections/folders: "Personal" (`sortOrder = 0`) and "Work" (`sortOrder = 1`).
2. Create a sub-collection "Clients" inside "Work" (assigned `sortOrder = 0`, `parentID = Work.id`).
3. Export an encrypted `.curioarchive` or plaintext `.json` backup (`fetchAllCollections()` emits "Personal" (`0`), "Clients" (`0`, parent = "Work"), then "Work" (`1`)).
4. Restore that backup on a fresh device or clean workspace.
5. `bulkUpsertArchive` attempts to insert "Clients" before "Work" exists in `collections`, failing with `FOREIGN KEY constraint failed` and aborting the entire restore.

#### Concrete Fix

Topologically sort `archive.collections` (or insert in two passes: insert collections with `parentID = nil` first or clear dangling `parentID`s not present in DB + archive, then set valid `parent_id` values), and filter or guard `fields`, `savedViews`, and `documents` against valid `collections.id`s:

```swift
public func bulkUpsertArchive(_ archive: CurioWorkspaceArchive) throws {
    try queue.sync {
        try inTransaction {
            var existingColIDs = Set<UUID>()
            try queryPrepared("SELECT id FROM collections;") { stmt in
                if let s = colText(stmt, 0), let id = UUID(uuidString: s) { existingColIDs.insert(id) }
            }
            let archiveColIDs = Set(archive.collections.map(\.id))
            let validParentIDs = existingColIDs.union(archiveColIDs)

            // Pass 1: Upsert collections with parentID temporarily nil if parent isn't inserted yet
            var deferredParents: [(id: UUID, parentID: UUID)] = []
            for var col in archive.collections {
                if let pid = col.parentID, pid != col.id, validParentIDs.contains(pid) {
                    if !existingColIDs.contains(pid) {
                        deferredParents.append((col.id, pid))
                        col.parentID = nil
                    }
                } else {
                    col.parentID = nil
                }
                try upsertCollectionLocked(col)
                existingColIDs.insert(col.id)
            }
            // Pass 2: Restore deferred parent_id links now that all parent rows exist
            for link in deferredParents {
                try runPrepared(
                    "UPDATE collections SET parent_id = ? WHERE id = ?;",
                    bindings: [.text(link.parentID.uuidString), .text(link.id.uuidString)]
                )
            }
            // Filter fields, savedViews, and documents to `existingColIDs` before upserting...
```

### CURIO-022: LocalPeerSyncService.sendSingleEndpointRequest Hangs Indefinitely on Unreachable LAN Endpoints, Leaking Continuations and Breaking Remote iCloud QR Pairing

- **Status:** `RESOLVED` in `v2.9.2` (Build `39`) — Regression-verified in `Audit*BugTests.swift` (`CurioCoreTests` & `CurioTests`)
- **Severity:** `High`
- **Primary Subsystem:** `API`
- **Affected Subsystems:** `API`
- **Target Module:** `CurioCore`
- **File:** `Packages/CurioCore/Sources/CurioCore/Sync/CurioSyncCoordinatorAndTransports.swift` (Lines `1278-1307`)
- **Symbol:** `private func sendSingleEndpointRequest(_:endpoint:)`

#### Root Cause

`LocalPeerSyncService.sendSingleEndpointRequest` has no connection or read timeout, ignores `.waiting(_)` and `.cancelled` states in `conn.stateUpdateHandler` (`default: break`), and leaks its `CheckedContinuation` if `self` is released before `.ready` (`guard let strongSelf = self else { return }` at line 1288). In Apple's `Network.framework`, dialing an unreachable LAN IP transitions to `.waiting` indefinitely instead of `.failed`, hanging callers forever.

#### Reproduction Scenario

1. On Device A (Mac or iPhone connected to Wi-Fi `192.168.1.50`), enable Encrypted iCloud Relay and generate a Pairing QR Code (`ProSecurityAndSyncModals.swift:1509-1513` / `MobileSyncAndSettingsViews.swift:429-433`), which embeds `h=192.168.1.50&p=<port>` in `curio-pair://v1?...`.
2. On Device B (iPhone on cellular or a different subnet/Wi-Fi with client isolation), scan or paste the QR code (`ProSecurityAndSyncModals.swift:1535-1542` / `MobileWorkspaceStore.swift:1370-1379`).
3. Device B first `await`s `localPeerSync.pairOverLocalNetwork(qrURI:)`. `NWConnection` to `192.168.1.50` enters `.waiting(POSIXError.ENETDOWN / EHOSTUNREACH)` and never transitions to `.failed`.
4. `sendSingleEndpointRequest` hangs indefinitely, so the `catch` fallback to `iCloudRelay.depositPairingRequest(...)` never executes and cross-network CloudKit pairing completely fails.

#### Concrete Fix

Handle `.waiting`, `.cancelled`, weak-`self` teardown, and an explicit 4-second deadline inside `sendSingleEndpointRequest`:

```swift
private func sendSingleEndpointRequest(
    _ frame: LocalPeerWireFrame,
    endpoint: NWEndpoint,
    timeoutSeconds: TimeInterval = 4.0
) async throws -> LocalPeerWireFrame {
    try await withCheckedThrowingContinuation { continuation in
        let params = NWParameters.tcp
        params.includePeerToPeer = true
        let conn = NWConnection(to: endpoint, using: params)
        let resumed = LockedFlag()

        let failOnce: @Sendable (Error) -> Void = { err in
            conn.cancel()
            if resumed.trySet() {
                continuation.resume(throwing: err)
            }
        }

        queue.asyncAfter(deadline: .now() + timeoutSeconds) {
            failOnce(CurioSyncError.transportError("Local network connection timed out."))
        }

        conn.stateUpdateHandler = { [weak self] state in
            switch state {
            case .ready:
                guard let strongSelf = self else {
                    failOnce(CurioSyncError.transportError("Local peer service stopped."))
                    return
                }
                strongSelf.sendFramedMessage(frame, on: conn) {
                    strongSelf.receiveFramedMessage(on: conn) { res in
                        conn.cancel()
                        guard resumed.trySet() else { return }
                        continuation.resume(with: res)
                    }
                }
            case .waiting(let err), .failed(let err):
                failOnce(CurioSyncError.transportError(err.localizedDescription))
            case .cancelled:
                failOnce(CancellationError())
            default:
                break
            }
        }
        conn.start(queue: queue)
    }
}
```

### CURIO-023: Shared Global "lan" Transport Cursor Skips Offline Multi-Peer Deltas and Commits Before TCP Send Confirmation

- **Status:** `RESOLVED` in `v2.9.2` (Build `39`) — Regression-verified in `Audit*BugTests.swift` (`CurioCoreTests` & `CurioTests`)
- **Severity:** `High`
- **Primary Subsystem:** `API`
- **Affected Subsystems:** `API`
- **Target Module:** `CurioCore`
- **File:** `Packages/CurioCore/Sources/CurioCore/Sync/CurioSyncCoordinatorAndTransports.swift` (Lines `1125-1259`)
- **Symbol:** `public func syncWithDiscoveredBonjourPeers()`

#### Root Cause

`LocalPeerSyncService` uses a single global `transportID: "lan"` cursor for all LAN peers (`lines 1127, 1233, 1246, 1255`). In `syncWithDiscoveredBonjourPeers()` (`lines 1141-1143`), `confirmOutboundDelivery(forTransport: "lan")` commits the cursor whenever at least one discovered Bonjour endpoint responds (`syncedPeers > 0`), skipping any linked LAN peer that was asleep or temporarily unreachable. Additionally, `processInboundFrame` (`lines 1231, 1244, 1253`) leaves `deferCursorCommit` as `false`, committing the `"lan"` cursor before `sendFramedMessage` even writes the reply bytes to the TCP socket (and `sendFramedMessage` ignores the `NWError?` parameter in `.contentProcessed { _ in }`).

#### Reproduction Scenario

1. Link 3 devices (Mac A, Mac B, iPad C) with Local Network P2P Sync enabled and Offline Mode / iCloud Relay disabled.
2. Put iPad C to sleep, edit 10 documents on Mac A, and run sync.
3. Mac A discovers Mac B via Bonjour (`syncedPeers == 1`), delivers the delta to Mac B, and executes `if syncedPeers > 0 { try? coordinator.confirmOutboundDelivery(forTransport: "lan") }` (lines 1141-1143).
4. When iPad C wakes up on LAN, Mac A's `"lan"` cursor is already past those 10 edits, so iPad C never receives them over Local P2P Sync.

#### Concrete Fix

Track per-peer LAN export cursors (`"lan:\(peerDeviceID.uuidString)"`) or require every trusted LAN peer to acknowledge before advancing a shared cursor, and use `deferCursorCommit: true` inside `processInboundFrame`, calling `confirmOutboundDelivery` only inside `sendFramedMessage`'s completion block when `conn.send` reports `error == nil`:

```swift
// In sendFramedMessage:
conn.send(content: header, completion: .contentProcessed { sendError in
    completion(sendError == nil)
})

// In syncWithDiscoveredBonjourPeers:
if endpoints.count >= coordinator.keyring.trustedPeers.count && syncedPeers == endpoints.count {
    try? coordinator.confirmOutboundDelivery(forTransport: "lan")
    onSyncApplied?()
}
```
(Better still: key LAN cursors per authenticated peer device ID during handshake, e.g. `transportID: "lan.\(peerID.uuidString)"`, so syncing with Peer B never advances Peer C's cursor.)

### CURIO-024: Ephemeral EpochRotationEnvelope Loss on Offline or Watch Unlink Permanently Desynchronizes Remaining Peers, Plus Concurrent Sync Re-Entrancy Race

- **Status:** `RESOLVED` in `v2.9.2` (Build `39`) — Regression-verified in `Audit*BugTests.swift` (`CurioCoreTests` & `CurioTests`)
- **Severity:** `High`
- **Primary Subsystem:** `API`
- **Affected Subsystems:** `API`
- **Target Module:** `Curio`
- **File:** `Curio/ViewModels/WorkspaceStore.swift` (Lines `2182-2238`)
- **Symbol:** `public func synchronizeLinkedDevicesNow(pendingRotations:silent:) / public func unlinkPeerDevice(_:)`

#### Root Cause

`WorkspaceStore.unlinkPeerDevice` (`lines 2229-2238`, mirrored in `MobileWorkspaceStore.swift:1398-1407` and completely discarded in `WatchPairingAndSyncView.swift:248`) passes `[EpochRotationEnvelope]` only as an ephemeral in-memory argument to a single `synchronizeLinkedDevicesNow` call after Keychain has already irreversibly rotated `epochNumber`. Furthermore, `if isRunningSyncNow && pendingRotations.isEmpty { return }` (`line 2193`) allows concurrent re-entrant execution of `synchronizeLinkedDevicesNow` whenever `!pendingRotations.isEmpty`, racing on cursors and resetting `isRunningSyncNow` early. Finally, macOS `WorkspaceStore.synchronizeLinkedDevicesNow` (`lines 2206-2213`) accesses `blindMailboxDirectoryPath` directly without creating or resolving a `.withSecurityScope` bookmark.

#### Reproduction Scenario

1. Link 3 devices (Mac, iPhone, iPad or Apple Watch). While Offline Mode is enabled (the default posture) or while offline on an airplane—or from Apple Watch (`CurioWatch/Views/WatchPairingAndSyncView.swift:248`)—unlink one device.
2. `syncKeyring.unlinkPeerDevice(deviceID)` immediately persists `epochNumber + 1` and a brand-new `syncRootKeyData` to Keychain, returning `[EpochRotationEnvelope]` only in memory.
3. On macOS/iOS, `synchronizeLinkedDevicesNow(pendingRotations: rotations)` skips `iCloudRelay.synchronize` because `isOfflineModeEnabled == true` (or fails transiently) and discards `rotations`; on watchOS, line 248 discards the return value outright (`_ = try? store.syncKeyring.unlinkPeerDevice(...)`).
4. When the user later turns off Offline Mode and syncs, the unlinking device encrypts at `epochNumber + 1` with no `EpochRotationEnvelope` ever uploaded; all remaining linked peers permanently fail to decrypt (`staleOrUnknownEpoch`) until manually unlinked and re-paired.
5. Additionally, on macOS, selecting a Blind Mailbox folder via `NSOpenPanel`, quitting, and relaunching Curio causes `blindMailboxRelay.synchronize` to fail with `NSCocoaErrorDomain` permission denied under App Sandbox because no `.withSecurityScope` bookmark was saved or activated.

#### Concrete Fix

```swift
1. Persist outbound `[EpochRotationEnvelope]` in Keychain or SQLite (`sync_pending_rotations`) inside `CurioSyncKeyring.unlinkPeerDevice` and drain them on every subsequent sync (including `WatchWorkspaceStore` / `WatchPairingAndSyncView.swift:248`) until `iCloudRelay` / `blindMailboxRelay` confirms upload.
2. Serialize `synchronizeLinkedDevicesNow` across macOS and iOS by awaiting or queuing behind any in-flight sync task instead of bypassing `isRunningSyncNow` when `!pendingRotations.isEmpty`.
3. On macOS (`ProSecurityAndSyncModals.swift:1641-1654` and `WorkspaceStore.swift:2206-2213`), create and persist a security-scoped bookmark (`url.bookmarkData(options: [.withSecurityScope])`) in `CurioSyncSettings.shared.blindMailboxBookmarkData` and wrap `blindMailboxRelay.synchronize` in `resolveAndAccessMailboxURL` (`startAccessingSecurityScopedResource()` / `defer { stopAccessingSecurityScopedResource() }`), matching iOS `MobileWorkspaceStore.swift:1322-1350`.
```

### CURIO-025: Missing Security-Scoped Bookmark Persistence and startAccessingSecurityScopedResource() Breaks Sandboxed macOS Blind Mailbox Folder Sync/Import Across Relaunches

- **Status:** `RESOLVED` in `v2.9.2` (Build `39`) — Regression-verified in `Audit*BugTests.swift` (`CurioCoreTests` & `CurioTests`)
- **Severity:** `High`
- **Primary Subsystem:** `Importing`
- **Affected Subsystems:** `Importing`, `API`, `Exporting`
- **Target Module:** `Curio`
- **File:** `Curio/Views/Modals/ProSecurityAndSyncModals.swift` (Lines `1641-1654`)
- **Symbol:** `private func chooseBlindMailboxFolder()`

#### Root Cause

The Mac App Store build is App-Sandboxed (`Curio/CurioAppStore.entitlements` lines 5-10 set `com.apple.security.app-sandbox = true`, `com.apple.security.files.user-selected.read-write = true`, and `com.apple.security.files.bookmarks.app-scope = true`). Unlike `ZeroKnowledgeiCloudRelay.configureRelayDirectoryBookmark` (`ZeroKnowledgeiCloudRelay.swift:228-259`), which creates and persists an app-scoped security bookmark with `options: [.withSecurityScope]`, `chooseBlindMailboxFolder()` in `ProSecurityAndSyncModals.swift` (lines 1649-1653) runs `NSOpenPanel` and saves ONLY the plain string `CurioSyncSettings.shared.blindMailboxDirectoryPath = url.path` without creating `blindMailboxBookmarkData`. Correspondingly, `WorkspaceStore.synchronizeLinkedDevicesNow` (`Curio/ViewModels/WorkspaceStore.swift:2206-2212`) constructs an unscoped `URL(fileURLWithPath: path, isDirectory: true)` without resolving a security-scoped bookmark or calling `startAccessingSecurityScopedResource()` / `stopAccessingSecurityScopedResource()`. As soon as the user quits and relaunches Curio on macOS, the transient `NSOpenPanel` powerbox grant is revoked by the sandbox kernel extension, causing every subsequent Blind Mailbox envelope import/export (`blindMailboxRelay.synchronize`) to fail permanently with `NSCocoaErrorDomain Code=257` (permission denied). (On iOS, `MobileWorkspaceStore.swift:1328-1332` also ignores `bookmarkDataIsStale` when resolving `blindMailboxBookmarkData`, failing once a bookmark becomes stale.)

#### Reproduction Scenario

1. Launch the App-Sandboxed macOS Curio app (`CurioAppStore.entitlements`).
2. Open Settings -> Sync -> Blind Mailbox Folder, click "Choose Folder…", and select a folder in iCloud Drive, Proton Drive, Syncthing, or `~/Documents/CurioSync` via `NSOpenPanel`.
3. Quit and relaunch Curio.
4. Trigger Sync (automatically or via "Sync Now"): `WorkspaceStore.synchronizeLinkedDevicesNow` accesses `URL(fileURLWithPath: path)` without a security-scoped bookmark or `startAccessingSecurityScopedResource()`, immediately throwing `NSCocoaErrorDomain Code=257` (`you don't have permission to view it`).

#### Concrete Fix

Persist a `.withSecurityScope` bookmark in `chooseBlindMailboxFolder()` and resolve + bracket it with `startAccessingSecurityScopedResource()` / `defer { stopAccessingSecurityScopedResource() }` in `WorkspaceStore.synchronizeLinkedDevicesNow` (refreshing stale bookmarks when `isStale == true`):

```swift
// In ProSecurityAndSyncModals.chooseBlindMailboxFolder():
if panel.runModal() == .OK, let url = panel.url {
    let accessed = url.startAccessingSecurityScopedResource()
    defer { if accessed { url.stopAccessingSecurityScopedResource() } }
    if let bookmark = try? url.bookmarkData(
        options: [.withSecurityScope],
        includingResourceValuesForKeys: nil,
        relativeTo: nil
    ) {
        CurioSyncSettings.shared.blindMailboxBookmarkData = bookmark
    }
    CurioSyncSettings.shared.blindMailboxDirectoryPath = url.path
    store.syncStatusRevision &+= 1
    statusBanner = "Configured Blind Mailbox folder: \(url.lastPathComponent)"
}

// In WorkspaceStore.synchronizeLinkedDevicesNow (lines 2206-2213):
var mailboxURL: URL?
var mailboxScoped = false
if let bData = syncSettings.blindMailboxBookmarkData {
    var isStale = false
    if let resolved = try? URL(
        resolvingBookmarkData: bData,
        options: [.withSecurityScope],
        relativeTo: nil,
        bookmarkDataIsStale: &isStale
    ) {
        mailboxScoped = resolved.startAccessingSecurityScopedResource()
        if isStale, let refreshed = try? resolved.bookmarkData(options: [.withSecurityScope], includingResourceValuesForKeys: nil, relativeTo: nil) {
            syncSettings.blindMailboxBookmarkData = refreshed
        }
        mailboxURL = resolved
    }
} else if let path = syncSettings.blindMailboxDirectoryPath, !path.isEmpty {
    mailboxURL = URL(fileURLWithPath: path, isDirectory: true)
}
defer { if mailboxScoped, let mailboxURL { mailboxURL.stopAccessingSecurityScopedResource() } }
if let mailboxURL {
    let res = try blindMailboxRelay.synchronize(using: syncCoordinator, directoryURL: mailboxURL, pendingRotations: pendingRotations)
    parts.append("Mailbox: ↑\(res.pushed) ↓\(res.pulled)")
}
```

### CURIO-026: Unauthenticated, Un-Rate-Limited Public Cloudflare Worker Brave Proxy and Disconnected Client Worker Bearer Auth / TMDB Route

- **Status:** `RESOLVED` in `v2.9.2` (Build `39`) — Regression-verified in `Audit*BugTests.swift` (`CurioCoreTests` & `CurioTests`)
- **Severity:** `High`
- **Primary Subsystem:** `API`
- **Affected Subsystems:** `API`, `Importing`
- **Target Module:** `CurioWebImagesWorker`
- **File:** `website/workers/web-image-worker.js` (Lines `15-123`)
- **Symbol:** `export default { async fetch(request, env, ctx) }`

#### Root Cause

`web-image-worker.js` exposes `/web/images` and `/brave/images` (and `wrangler.jsonc` sets `workers_dev: true`) backed by Curio's paid `env.BRAVE_SEARCH_API_KEY` with zero authentication and zero rate limiting—checking `Origin` only when the client voluntarily includes an `Origin` header. Simultaneously, client-side Pro bearer-token authentication (`SecretFieldCipher.loadWorkerAuthBearerToken()`, `makeBraveImageSearchRequest(..., workerBearerToken:)`) is dead code that is never populated by `CurioProStore` and never attached to outbound Worker requests, and client `/tmdb/search` proxy routes have no matching handler in `web-image-worker.js`.

#### Reproduction Scenario

1. Send automated `curl 'https://curio-web-images.curiodb.workers.dev/web/images?q=random123'` requests with no `Origin` header and unique `q` values (bypassing the 3600s URL cache): line 42 (`if (origin && !ALLOWED_ORIGINS.has(origin))`) passes because `origin` is `""`, allowing any external caller on the internet to exhaust `env.BRAVE_SEARCH_API_KEY` quota.
2. Meanwhile, a legitimate Curio Pro customer triggers Web Image Search: `CurioProStore` never writes `workerProAuthAccount`, `searchGeneralWebImages` passes `workerBearerToken: nil` (`WebImageDiscoveryService.swift:1304`), and `makeBraveImageSearchRequest` (`lines 1364-1378`) ignores `workerBearerToken` completely.
3. If a user configures `catalogProxyBaseURL` without a local TMDB API key, `CatalogService.searchTMDB` requests `<proxy>/tmdb/search?query=...`, which `web-image-worker.js` rejects with HTTP `404 {"error":"Not found"}`.

#### Concrete Fix

```javascript
1. In `website/workers/web-image-worker.js`, enforce Cloudflare Worker Rate Limiting (`env.RATE_LIMITER.limit({ key })`) and require/verify an `Authorization: Bearer <signed-entitlement-or-HMAC-token>` header (or separate tighter anonymous vs. verified-Pro rate buckets), and disable `workers_dev: false` in `wrangler.jsonc` once custom routes are active so `*.workers.dev` cannot bypass zone WAF rules.
2. In `CurioProStore.swift`, persist the verified StoreKit 2 `VerificationResult.jwsRepresentation` into `SecretFieldCipher.workerProAuthAccount`; pass `cipher.loadWorkerAuthBearerToken()` into `fetchBraveImages` in `WebImageDiscoveryService.swift:1304`; and attach `r.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")` inside `makeBraveImageSearchRequest` (`lines 1366-1378`) only when `proxy` host matches Curio's official worker hosts.
3. Either implement `/tmdb/search` on `web-image-worker.js` or guard `CatalogService.searchTMDB` (`CatalogService.swift:726`) and `WebImageDiscoveryService.fetchTMDBArtwork` (`WebImageDiscoveryService.swift:664`) so `/tmdb/search` is only called when `customWorkerProxy` explicitly supports TMDB.
```

### CURIO-027: WebImageDiscoveryService Leaks BYOK / Custom-Proxy Queries to Default Curio Workers and Cascades 2-3x Brave Requests on Empty or 429 Responses

- **Status:** `RESOLVED` in `v2.9.2` (Build `39`) — Regression-verified in `Audit*BugTests.swift` (`CurioCoreTests` & `CurioTests`)
- **Severity:** `High`
- **Primary Subsystem:** `API`
- **Affected Subsystems:** `API`, `Importing`
- **Target Module:** `CurioCore`
- **File:** `Packages/CurioCore/Sources/CurioCore/Catalog/WebImageDiscoveryService.swift` (Lines `1274-1321`)
- **Symbol:** `private func searchGeneralWebImages(query:)`

#### Root Cause

`WebImageDiscoveryService.searchGeneralWebImages` unconditionally appends `Self.defaultWorkerProxyBaseURL` and `Self.fallbackWorkerProxyBaseURL` after `(directBraveKey, customWorkerProxy)` (`lines 1288-1295`), and continues iterating through all remaining `attempts` whenever `braveResults.isEmpty && allowWiki` (`line 1307`) or when any error (including `BraveSearchError.rateLimited` HTTP 429 or invalid BYOK key) is thrown (`lines 1314-1316`).

#### Reproduction Scenario

1. Configure a private Brave Search API key (`CURIO_BRAVE_API_KEY` or `.braveSearch` in Keychain) or a self-hosted `catalogProxyBaseURL`, leave Wikipedia enabled (`allowWiki == true`), and search for a rare/typo term that returns `0` results (or trigger a `429` on the BYOK key).
2. `attempts` contains `[(directBraveKey, nil), (nil, curiodb.app), (nil, curio-web-images.curiodb.workers.dev)]`.
3. Because `braveResults.isEmpty && allowWiki` is true at line 1307 (or `catch` swallows the BYOK 401/429 at line 1314), the loop does not break: it immediately transmits the user's private search query to `https://curiodb.app/web/images` AND `https://curio-web-images.curiodb.workers.dev/web/images`, leaking the query to Curio's servers and burning 2–3 upstream Brave API calls per empty or rate-limited search.

#### Concrete Fix

Isolate BYOK / custom-proxy attempts from Curio's hosted proxies, break immediately on valid empty `200 OK` responses, and short-circuit on `BraveSearchError.rateLimited`:

```swift
if allowBrave {
    let attempts: [(apiKey: String?, proxyURL: URL?)]
    if directBraveKey != nil || customWorkerProxy != nil {
        // Respect user-configured BYOK or self-hosted proxy exclusively — never leak queries to default proxies
        attempts = [(directBraveKey, customWorkerProxy)]
    } else {
        attempts = [
            (nil, Self.defaultWorkerProxyBaseURL),
            (nil, Self.fallbackWorkerProxyBaseURL)
        ]
    }

    var lastBraveError: Error?
    for attempt in attempts {
        do {
            let braveResults = try await Self.fetchBraveImages(
                query: query,
                apiKey: attempt.apiKey,
                workerProxyBaseURL: attempt.proxyURL,
                workerBearerToken: attempt.proxyURL != nil ? cipher.loadWorkerAuthBearerToken() : nil,
                policy: policy
            )
            if !braveResults.isEmpty || !allowWiki {
                return WebImageSearchOutcome(
                    candidates: braveResults,
                    usedBraveEngine: true,
                    needsBraveKeyNotice: false
                )
            }
            // Valid 200 OK with 0 results: do NOT re-query secondary Brave proxies for the identical empty query
            break
        } catch BraveSearchError.rateLimited {
            lastBraveError = BraveSearchError.rateLimited
            break
        } catch {
            lastBraveError = error
        }
    }
    if !allowWiki, let lastBraveError {
        throw lastBraveError
    }
}
```

### CURIO-028: CatalogService.resolveAndIngestArtwork Swallows CancellationError and Cascades 100s+ Fallbacks Past Shortcuts Watchdog While Leaking Undisclosed Logo Queries

- **Status:** `RESOLVED` in `v2.9.2` (Build `39`) — Regression-verified in `Audit*BugTests.swift` (`CurioCoreTests` & `CurioTests`)
- **Severity:** `High`
- **Primary Subsystem:** `API`
- **Affected Subsystems:** `API`, `Apple Shortcuts`, `Importing`
- **Target Module:** `CurioCore`
- **File:** `Packages/CurioCore/Sources/CurioCore/Catalog/CatalogService.swift` (Lines `201-247`)
- **Symbol:** `public func resolveAndIngestArtwork(for:category:into:encryptionKey:)`

#### Root Cause

`CatalogService.resolveAndIngestArtwork` (`lines 207, 234, 238`) and `WebImageDiscoveryService.downloadAndIngest` (`WebImageDiscoveryService.swift:451`) catch or `try?`-ignore all errors including `CancellationError`, chaining multi-stage fallback searches and multi-URL retries sequentially before `shortcutsAutoFillDocument` persists the matched metadata. Separately, `CurioAutoFillCatalogIntent` logs `"Allowed"` before checking Offline Mode, and `WebImageDiscoveryService.fetchBrandfetchAndDomainLogos` contacts Clearbit, Google, DuckDuckGo, and guessed `.com` hosts outside `CatalogProviderID` governance.

#### Reproduction Scenario

1. Run the bundled `Auto-Fill from Catalog in Curio` Shortcut with default privacy settings (`isOfflineModeEnabled == true`): `CurioAutoFillCatalogIntent.perform()` (`CurioAppIntents.swift:599-619`) first calls `authorizeShortcutsAccess`, logging `"Allowed"` in `shortcutsActivityLog`, and then immediately throws an offline error without updating the Shortcuts audit log.
2. Disable Offline Mode and run `Auto-Fill from Catalog` in background Siri/Shortcuts on a slow connection or when primary cover URL returns 404/timeouts: `shortcutsAutoFillDocument` awaits `catalogService.search` (up to 28s across sequential provider fallbacks) and then `resolveAndIngestArtwork` (`lines 201-247`), which tries `downloadAndIngestArtwork` (10s), swallows errors/cancellation via `try?`, calls `WebImageDiscoveryService.searchImages` (up to 24s across Brave/Wikimedia/LOC or TMDB/IMDb), and loops up to 3 `downloadAndIngest` candidates (each trying primary + preview + fallback URLs at 10s each = up to 90s).
3. Even after Apple Shortcuts cancels the timed-out `AppIntent` task at ~30s, every `try?` in `resolveAndIngestArtwork` and `catch` in `downloadAndIngest` swallows `CancellationError` and keeps making outbound requests, while the user loses the entire Auto-Fill document because `upsertDocument` (`CurioVaultSessionStore.swift:1734`) runs only after artwork resolution finishes.
4. Additionally, searching Logos (`WebImageDiscoveryService.swift:1097-1165`) silently transmits queries to `autocomplete.clearbit.com`, `t2.gstatic.com`, `icons.duckduckgo.com`, and `https://<query>.com` with no corresponding toggle in Outbound Network Activity.

#### Concrete Fix

```swift
1. Propagate task cancellation explicitly (`try Task.checkCancellation()` or `if Task.isCancelled { return nil }`) before every fallback stage in `CatalogService.resolveAndIngestArtwork` (`lines 207-246`) and inside `WebImageDiscoveryService.downloadAndIngest` (`WebImageDiscoveryService.swift:428-455`) instead of swallowing `CancellationError` with `try?` / `catch`.
2. Bound `CurioAutoFillCatalogIntent` / `shortcutsAutoFillDocument` (`CurioVaultSessionStore.swift:1683-1740`) with a strict time budget (e.g., 12s for metadata search + 8s best-effort cap for cover art) so background Apple Shortcuts runs always save the matched document metadata cleanly before Shortcuts' ~30s extension/runner watchdog terminates the action.
3. In `CurioAutoFillCatalogIntent.perform()` (`CurioAppIntents.swift:596-620`), check `CurioPrivacyPolicy.shared.isOfflineModeEnabled` *before* `authorizeShortcutsAccess` logs `"Allowed"` (or record `"Blocked (Offline Mode)"` in `shortcutsActivityLog`).
4. In `WebImageDiscoveryService.fetchBrandfetchAndDomainLogos` (`WebImageDiscoveryService.swift:1097-1165, 1518-1566`), gate Clearbit (`autocomplete.clearbit.com`), Google Favicon (`t2.gstatic.com`), DuckDuckGo (`icons.duckduckgo.com`), and direct arbitrary-domain HTML scraping (`fetchDirectDomainHTMLIcons`) behind explicit user-visible `CatalogProviderID` toggles (or disable unannounced third-party endpoints by default).
```

### CURIO-029: Out-of-Process CurioLockVaultsIntent Falsely Reports Vaults Locked While Suspended iOS App Retains Unlocked Keys, and Control/Watch Intents Bypass Policy & Cold-Launch Routing

- **Status:** `RESOLVED` in `v2.9.2` (Build `39`) — Regression-verified in `Audit*BugTests.swift` (`CurioCoreTests` & `CurioTests`)
- **Severity:** `High`
- **Primary Subsystem:** `Apple Shortcuts`
- **Affected Subsystems:** `Apple Shortcuts`, `Exporting`, `API`
- **Target Module:** `CurioMacWidgets / CurioiOSWidgets`
- **File:** `CurioWidgetsShared/CurioWidgetEntitiesAndIntents.swift` (Lines `952-1069`)
- **Symbol:** `public struct CurioLockVaultsIntent / public struct CurioControlQuickAddIntent`

#### Root Cause

`CurioLockVaultsIntent` (`openAppWhenRun: false`) executes out-of-process in the Widget Extension and relies solely on volatile Darwin notifications without writing a durable lock-epoch command into the shared App Group container, while mutating `CurioWidgetSnapshot` optimistically to report `"Locked"`. In addition, Control Center `AppIntents` (`lines 952-1034`) bypass `CurioPrivacyPolicy.allowAppleShortcutsAccess` and per-collection `effectiveShortcutsPolicy`, and invoke optional `CurioWidgetActionRouter` callbacks without buffering cold-launch intents prior to SwiftUI view registration; Watch `AppIntents` (`WatchAppIntents.swift:27, 63, 96`) similarly skip `.requireBiometrics` enforcement and activity logging.

#### Reproduction Scenario

1. On iPhone, set Auto-Lock to `"After 15 Minutes"` (or `"On Quit Only"`), unlock a Protected Collection, and press the Home swipe / switch apps so `CurioiOS` becomes background-suspended.
2. Tap the `"Lock Protected Collections"` Control Center toggle, Lock Screen control, or Action Button (`CurioLockVaultsIntent`, `openAppWhenRun: false`, `lines 1037-1068`), which runs inside the Widget/Control Extension process.
3. `CurioLockVaultsIntent` posts a coalesced, unqueued Darwin notification (`com.curiodb.app.command.lockVaults`), immediately overwrites `CurioWidgetSnapshot.unlockedProtectedCount = 0`, reloads widgets/controls to display `"Locked"`, and tells the user `"Locked all protected Curio collections."`
4. Because iOS does not wake a suspended app to deliver `CFNotificationCenterGetDarwinNotifyCenter()` notifications (or delivers them only after scene activation), when the user reopens `CurioiOS` within the 15-minute window, `handleScenePhaseChange(.active)` (`MobileWorkspaceStore.swift:668-679`) cancels `backgroundAutoLockTask` and reveals the protected collection **still unlocked in memory**.
5. Separately, tapping `CurioControlQuickAddIntent` / `CurioControlScanBarcodeIntent` / `CurioControlOpenPinnedIntent` when `allowAppleShortcutsAccess == false` or for a `.disabled` collection bypasses all Shortcuts policy checks, and if the app is cold-launched before `onAppear` registers `CurioWidgetActionRouter.shared` closures, the optional closure call (`onOpenNewDocument?(targetID)`) is a silent no-op.

#### Concrete Fix

```swift
1. Persist a monotonic `lastExternalLockRequestedAt` timestamp in the shared App Group container whenever `CurioLockVaultsIntent.perform()` (`CurioWidgetEntitiesAndIntents.swift:1049-1068`) runs. In `MobileWorkspaceStore.handleScenePhaseChange(.active)` (`MobileWorkspaceStore.swift:668-679`) and `WorkspaceStore` foreground activation, inspect `lastExternalLockRequestedAt > lastUnlockTimestamp` **before** cancelling `backgroundAutoLockTask` or rendering unlocked content, and immediately call `lockAllProtectedCollections()` if a lock was requested while suspended. Do not set `snap.unlockedProtectedCount = 0` until the lock request timestamp is durably written to the App Group container.
2. In `CurioControlQuickAddIntent`, `CurioControlScanBarcodeIntent`, and `CurioControlOpenPinnedIntent` (`CurioWidgetEntitiesAndIntents.swift:952-1034`), check `CurioPrivacyPolicy.shared.allowAppleShortcutsAccess`, enforce `effectiveShortcutsPolicy != .disabled` for targeted collections, record activity in `shortcutsActivityLog`, and queue pending navigation actions in `CurioWidgetActionRouter` (or App Group / URL deep link) if invoked on cold launch before `onOpenNewDocument` / `onOpenBarcodeScanner` / `onOpenPinned` closures are registered.
3. In `WatchAppIntents.swift` (`lines 27, 63, 96`), enforce biometric/wrist authentication (or block headless execution) when `collection.effectiveShortcutsPolicy == .requireBiometrics`, and log executions to `CurioPrivacyPolicy.shared.recordShortcutsActivity`.
```

### CURIO-030: Revealed .secret and .group([.secret]) Passwords Persist in View @State Across Auto-Lock and Manual Vault Lock, Allowing Unauthenticated Clipboard Export From Locked Documents

- **Status:** `RESOLVED` in `v2.9.2` (Build `39`) — Regression-verified in `Audit*BugTests.swift` (`CurioCoreTests` & `CurioTests`)
- **Severity:** `High`
- **Primary Subsystem:** `Exporting`
- **Affected Subsystems:** `Exporting`
- **Target Module:** `CurioiOS`
- **File:** `CurioiOS/Views/Document/MobileDocumentDetailView.swift` (Lines `854-886`)
- **Symbol:** `@ViewBuilder private func fieldRowContextMenu(field: FieldDefinition, doc: DocumentRecord) -> some View`

#### Root Cause

MobileDocumentDetailView stores decrypted plaintext passwords in `@State private var revealedSecrets: [UUID: String]` and `@State private var revealedGroupSecrets: [String: String]` (lines 379-380), and macOS DocumentInspectorView stores them in `@State private var revealedSecrets` / `revealedGroupItemSecrets` (DocumentInspectorView.swift:470-471). Both views clear these dictionaries ONLY on `.onChange(of: documentID)` / `.onChange(of: doc.id)` (MobileDocumentDetailView.swift:521-525, DocumentInspectorView.swift:793-798) — never when `lockAllProtectedCollections()` or `lockCollectionSession(_:)` runs on idle timeout, backgrounding, or manual lock. On iOS, MobileDocumentDetailView does not hide or pop when `!store.isCollectionAccessible(col)` (line 395); even after `reloadFromDatabase()` strips `doc.values` to `[:]`, the `.secret` row still attaches `.contextMenu { fieldRowContextMenu(field: field, doc: doc) }` (lines 1550, 1738), and `fieldRowContextMenu` (lines 855-885) reads `revealedSecrets[field.id]` directly without checking `store.isCollectionAccessible(col)` or `store.vaultKeyManager.isVaultKeyAvailable`, letting an unauthenticated user long-press the row and tap 'Copy Value' to export the plaintext secret to UIPasteboard while the vault is locked. Additionally, for `.secret` fields in unlocked collections, auto-lock leaves revealed passwords visible on screen indefinitely.

#### Reproduction Scenario

1. Open a document containing an Encrypted Password (.secret) field inside a protected collection on iPhone/iPad (e.g., navigated from the Pinned or Collections tab).
2. Tap the eye icon, authenticate with Face ID, and reveal the password.
3. Background the app past the Auto-Lock timeout (e.g. 'Immediately' / 1s) so `lockAllProtectedCollections()` runs, then return to Curio without changing the active document.
4. Long-press the password row on the locked document: `fieldRowContextMenu` reads the stale `revealedSecrets[field.id]` string and presents 'Copy Value' / 'Copy Field & Value', copying the decrypted password to the clipboard without authentication.

#### Concrete Fix

```swift
// 1. In MobileDocumentDetailView.swift, clear revealed secrets immediately whenever accessibility or vault key state changes, and guard the detail body when `!store.isCollectionAccessible(col)`:
.onChange(of: store.unlockedCollectionIDs) { _, unlocked in
    if !unlocked.contains(col.id) {
        revealedSecrets.removeAll()
        revealedGroupSecrets.removeAll()
    }
}
.onChange(of: store.vaultKeyManager.isVaultKeyAvailable) { _, available in
    if !available {
        revealedSecrets.removeAll()
        revealedGroupSecrets.removeAll()
    }
}

// 2. Guard `fieldRowContextMenu` (MobileDocumentDetailView.swift:854-886):
@ViewBuilder
private func fieldRowContextMenu(field: FieldDefinition, doc: DocumentRecord) -> some View {
    let isAccessible = store.collections.first(where: { $0.id == doc.collectionID }).map { store.isCollectionAccessible($0) } ?? false
    let isGroupSecret = (field.kind == .group && field.configuration.groupItemKind == .secret)
    let plainValue: String = {
        guard isAccessible, !isGroupSecret else { return "" }
        if field.kind == .secret {
            guard case .secret = doc.values[field.id] else { return "" }
            return revealedSecrets[field.id] ?? ""
        }
        return store.displayString(for: field, on: doc)
    }()
    if !plainValue.isEmpty {
        Button {
            if field.kind == .secret {
                store.copySensitiveSecret(plainValue)
            } else {
                UIPasteboard.general.string = plainValue
                store.showToast("Copied \(field.name)")
            }
        } label: {
            Label("Copy Value", systemImage: "doc.on.doc")
        }
        Button {
            let pair = "\(field.name): \(plainValue)"
            if field.kind == .secret {
                store.copySensitiveSecret(pair)
            } else {
                UIPasteboard.general.string = pair
                store.showToast("Copied field & value")
            }
        } label: {
            Label("Copy Field & Value", systemImage: "list.clipboard")
        }
        Divider()
    }
}
```

### CURIO-031: iOS Search Tab File Export Writes Plaintext Protected-Collection Data to temporaryDirectory/CurioExports Without FileProtectionType.complete and Never Cleans Up Temp Files on Share Dismissal or Vault Lock

- **Status:** `RESOLVED` in `v2.9.2` (Build `39`) — Regression-verified in `Audit*BugTests.swift` (`CurioCoreTests` & `CurioTests`)
- **Severity:** `High`
- **Primary Subsystem:** `Exporting`
- **Affected Subsystems:** `Exporting`, `CSV Handling`
- **Target Module:** `CurioiOS`
- **File:** `CurioiOS/Views/MobilePinnedAndNewCollectionViews.swift` (Lines `1205-1241`)
- **Symbol:** `private func presentExportedCollectionFile(_ col: CollectionSchema, format: SpreadsheetExportFormat)`

#### Root Cause

In MobilePinnedAndNewCollectionViews.swift:1205-1241, both `presentExportedCollectionFile(_:format:)` and `presentExportedDocumentFile(_:format:)` serialize full plaintext CSV, TSV, Markdown, or JSON records—including from protected (`col.isLocked == true`) collections while unlocked—into `FileManager.default.temporaryDirectory.appendingPathComponent("CurioExports", isDirectory: true)` using `Data(...).write(to: fileURL, options: .atomic)` without `.completeFileProtection`. On iOS/iPadOS, `.atomic` writes inherit default `NSFileProtectionCompleteUntilFirstUserAuthentication`, remaining readable on disk whenever the device has unlocked once since boot. Furthermore, MobileActivityShareSheet (CameraScannerSheet.swift:18-30) registers no `completionWithItemsHandler`, and neither `MobileWorkspaceStore.lockCollectionSession(_:)`, `lockAllProtectedCollections()` (MobileWorkspaceStore.swift:735-754), nor app launch/background lifecycle ever purges `temporaryDirectory/CurioExports`. Even in RAM-Only Passphrase Mode, locking the vault leaves unencrypted plaintext CSV/JSON copies of protected collections persisted indefinitely in `tmp/CurioExports/`.

#### Reproduction Scenario

1. On iPhone/iPad, create a protected collection ('Protect with password / Face ID'), add sensitive documents, and unlock the collection.
2. Go to the Search tab, long-press the protected collection card (or any document card inside it), and choose Export Collection -> CSV (.csv) (or Export Document -> JSON (.json)).
3. Dismiss or complete the iOS share sheet, then tap Settings -> Privacy & Security -> Lock Protected Collections.
4. Inspect the app sandbox's `tmp/CurioExports/` directory: the plaintext `.csv` / `.json` file remains intact on disk without `NSFileProtectionComplete`.

#### Concrete Fix

```swift
// 1. Write export temp files in a per-share UUID subdirectory with `.completeFileProtection` and `isExcludedFromBackup = true`:
private func writeProtectedTemporaryExportFile(data: Data, filename: String) throws -> URL {
    let fm = FileManager.default
    let rootDir = fm.temporaryDirectory.appendingPathComponent("CurioExports", isDirectory: true)
    let sessionDir = rootDir.appendingPathComponent(UUID().uuidString, isDirectory: true)
    try fm.createDirectory(
        at: sessionDir,
        withIntermediateDirectories: true,
        attributes: [.protectionKey: FileProtectionType.complete]
    )
    var excludedValues = URLResourceValues()
    excludedValues.isExcludedFromBackup = true
    var mutableRoot = rootDir
    try? mutableRoot.setResourceValues(excludedValues)
    let fileURL = sessionDir.appendingPathComponent((filename as NSString).lastPathComponent, isDirectory: false)
    try data.write(to: fileURL, options: [.atomic, .completeFileProtection])
    var mutableFile = fileURL
    try? mutableFile.setResourceValues(excludedValues)
    return fileURL
}

// 2. In MobileActivityShareSheet (CameraScannerSheet.swift:25-27), clean up temp export URLs on completion:
public func makeUIViewController(context: Context) -> UIActivityViewController {
    let vc = UIActivityViewController(activityItems: payload.items, applicationActivities: nil)
    let tempURLs = payload.items.compactMap { $0 as? URL }.filter {
        $0.path.contains("/CurioExports/")
    }
    vc.completionWithItemsHandler = { _, _, _, _ in
        for url in tempURLs {
            try? FileManager.default.removeItem(at: url.deletingLastPathComponent())
        }
    }
    return vc
}

// 3. Also purge `FileManager.default.temporaryDirectory.appendingPathComponent("CurioExports")` inside MobileWorkspaceStore.lockCollectionSession(_:) and lockAllProtectedCollections().
```

### CURIO-032: Plaintext Workspace JSON Export (exportPlaintextArchiveData) Leaks CustomRESTCatalogConfig Endpoint Credentials/API Keys and Emits Dangling MediaReference Records Without Bundled Media

- **Status:** `RESOLVED` in `v2.9.2` (Build `39`) — Regression-verified in `Audit*BugTests.swift` (`CurioCoreTests` & `CurioTests`)
- **Severity:** `High`
- **Primary Subsystem:** `Exporting`
- **Affected Subsystems:** `Exporting`, `Importing`, `API`
- **Target Module:** `CurioCore`
- **File:** `Packages/CurioCore/Sources/CurioCore/Store/CurioVaultArchiveSupport.swift` (Lines `121-146`)
- **Symbol:** `public func exportPlaintextArchiveData() throws -> Data`

#### Root Cause

In CurioVaultArchiveSupport.swift:121-146, `exportPlaintextArchiveData()` filters out locked collections (`collections.filter { !$0.isLocked }`) and scrubs document `.secret` field values via `val.scrubbedForPlaintextExport`, but serializes each `CollectionSchema` struct verbatim—including `customCatalogConfig` (`CustomRESTCatalogConfig.endpointTemplate`, DomainModels.swift:412, 439). Users configuring custom REST auto-fill endpoints must place query-parameter API keys or bearer tokens directly inside `endpointTemplate` (e.g., `https://api.example.com/items?api_key=sk_live_ExampleRedactedToken&q={query}`), so exporting a plaintext JSON archive leaks those credentials in cleartext. Additionally, `exportPlaintextArchiveData()` leaves `mediaAssets: nil` while retaining `.media(MediaReference)` field values and `doc.coverBanner` hashes in `scrubbedDocs`, so restoring the exported JSON archive (advertised as a 'lossless JSON backup' in MobileSettingsDetailViews.swift:712) onto another device creates permanently broken image attachments.

#### Reproduction Scenario

1. Create an unlocked collection with Auto-Fill enabled, Catalog Source = Custom REST Endpoint, and Endpoint URL = `https://api.internal.example/search?token=SECRET_TOKEN_123&q={query}`, plus a document with an attached image.
2. Run Settings -> Spreadsheets, Import & Export -> 'Export Plaintext JSON Archive…'.
3. Inspect the exported `Curio-Workspace-Backup.json`: `customCatalogConfig.endpointTemplate` contains `token=SECRET_TOKEN_123` in plaintext, while `mediaAssets` is omitted (`null`), causing missing images when restored on a clean workspace.

#### Concrete Fix

```swift
private static func scrubURLCredentials(in rawTemplate: String) -> String {
    guard var comps = URLComponents(string: rawTemplate) else { return rawTemplate }
    comps.user = nil
    comps.password = nil
    let sensitiveParamPattern = #"(?i)(key|token|secret|auth|password|passwd|sig|signature|bearer|access_token|api_key|apikey|client_secret)"#
    if let items = comps.queryItems {
        comps.queryItems = items.map { item in
            if item.name.range(of: sensitiveParamPattern, options: .regularExpression) != nil {
                return URLQueryItem(name: item.name, value: "REDACTED")
            }
            return item
        }
    }
    return comps.string ?? rawTemplate
}

public func exportPlaintextArchiveData(includeUnlockedMediaAssets: Bool = true) throws -> Data {
    let unlockedCols: [CollectionSchema] = collections.filter { !$0.isLocked }.map { col in
        var cleanCol = col
        if var cfg = cleanCol.customCatalogConfig {
            cfg.endpointTemplate = Self.scrubURLCredentials(in: cfg.endpointTemplate)
            cleanCol.customCatalogConfig = cfg
        }
        return cleanCol
    }
    let unlockedColIDs = Set(unlockedCols.map(\.id))
    let allFields = fieldsByCollection.values.flatMap { $0 }.filter { unlockedColIDs.contains($0.collectionID) }
    let unlockedViews = savedViews.filter { unlockedColIDs.contains($0.collectionID) }
    var mediaRefsBySHA: [String: MediaReference] = [:]
    var orderedSHAs: [String] = []
    let scrubbedDocs: [DocumentRecord] = orderedDocumentIDs.compactMap { id in
        guard var doc = documentsByID[id], unlockedColIDs.contains(doc.collectionID) else { return nil }
        let recordRef: (MediaReference) -> Void = { ref in
            if mediaRefsBySHA[ref.sha256] == nil {
                mediaRefsBySHA[ref.sha256] = ref
                orderedSHAs.append(ref.sha256)
            }
        }
        if let banner = doc.coverBanner { recordRef(banner) }
        var cleanVals: [UUID: FieldValue] = [:]
        for (fid, val) in doc.values {
            let scrubbed = val.scrubbedForPlaintextExport
            if !scrubbed.isEmpty {
                cleanVals[fid] = scrubbed
                if case .media(let ref) = scrubbed { recordRef(ref) }
                else if case .group(let items) = scrubbed {
                    for item in items { if case .media(let ref) = item { recordRef(ref) } }
                }
            }
        }
        doc.values = cleanVals
        return doc
    }
    var bundled: [BundledArchiveMediaAsset] = []
    if includeUnlockedMediaAssets {
        for sha in orderedSHAs {
            guard let ref = mediaRefsBySHA[sha] else { continue }
            let orig = try? mediaVault.loadImageData(for: ref, preferOriginal: true, isLockedDomain: false, decryptionKey: nil)
            let thumb = try? mediaVault.loadImageData(for: ref, preferOriginal: false, isLockedDomain: false, decryptionKey: nil)
            if orig != nil || thumb != nil {
                bundled.append(BundledArchiveMediaAsset(reference: ref, originalBase64: orig?.base64EncodedString(), thumbnailBase64: thumb?.base64EncodedString()))
            }
        }
    }
    let archive = CurioWorkspaceArchive(
        collections: unlockedCols,
        picklists: picklists,
        fields: allFields,
        savedViews: unlockedViews,
        documents: scrubbedDocs,
        mediaAssets: bundled.isEmpty ? nil : bundled
    )
    return try CSVAndJSONCodec.encodeWorkspaceArchive(archive)
}
```

### CURIO-033: Unhydrated Pending Remote Image URLs Are Lost or Stranded Across JSON/CSV Exports, Document Moves, Dictionary Shortcuts, Background AppIntents, and Multi-Device Sync

- **Status:** `RESOLVED` in `v2.9.2` (Build `39`) — Regression-verified in `Audit*BugTests.swift` (`CurioCoreTests` & `CurioTests`)
- **Severity:** `High`
- **Primary Subsystem:** `Exporting`
- **Affected Subsystems:** `Exporting`, `Importing`, `API`, `Apple Shortcuts`, `CSV Handling`
- **Target Module:** `CurioCore`
- **File:** `Packages/CurioCore/Sources/CurioCore/Codecs/SpreadsheetBridgeCodec.swift` (Lines `209-215, 390-405`)
- **Symbol:** `public static func encodeJSONRecordsData(collection:fields:documents:context:)`

#### Root Cause

Unhydrated remote images are represented by overloading `.text("https://...")` inside `.image` (and `.group` of `.image`) fields whenever Offline Mode is active or an API download fails/is in flight. Downstream subsystems (`SpreadsheetBridgeCodec.exportTable` / `encodeJSONRecordsData`, `CurioVaultSessionStore.moveDocument`, `shortcutsUpdateDocumentWithDictionaryJSON`, `shortcutsAppendItemToField`, post-sync `reloadFromDatabase`, and synchronous-return `AppIntents` spawning unstructured hydration `Task`s) assume `.image` fields only ever hold `.media(MediaReference)`, dropping or stranding pending URLs across five boundaries.

#### Reproduction Scenario

1. With Offline Mode ON (the default posture) or while offline/rate-limited, import a CSV or run `Add Document` / `Update Values with Dictionary` containing remote image URLs (`https://example.com/cover.jpg`) in an `.image` column. Curio stores `.text("https://example.com/cover.jpg")` as a pending remote image.
2. Export the collection as JSON or CSV (via Settings -> Export or `Export Spreadsheet from Collection` Shortcut): `SpreadsheetBridgeCodec.encodeJSONRecordsData` (`lines 400-405`) checks only `if case .media(let ref)` and writes `null` (`NSNull()`) for the `.image` field (also affecting `CurioDocumentEntity.fieldsJSON` and `Get Document Field` JSON), while CSV/TSV export omits `.image` columns entirely—permanently losing all unhydrated image URLs on round-trip.
3. Alternatively: (a) update an `.image` field via `Update Values with Dictionary` or `Append to Group or Tags` while online—hydration is never scheduled at all; (b) pass an image URL to `Add Document` while online and immediately chain `Get Image or File Value`—`scheduleBackgroundRemoteImageHydrationIfOnline` runs in an detached unstructured `Task`, so `Get Image or File Value` sees `.text("https://...")` instead of `.media` and returns `nil` (and headless Shortcuts suspends the process before the detached download completes); (c) move the document to another collection whose image field is named `"Photo"` instead of `"Cover"` (`CurioVaultSessionStore.swift:2191-2242`)—only `.media` is carried over and the pending URL is dropped; or (d) sync the offline-imported collection to an online Mac/iPad—`reloadFromDatabase()` after sync never triggers hydration.

#### Concrete Fix

```swift
1. Preserve unhydrated remote image URLs (`.text("https://...")` / `RemoteImageReference`) during export in `SpreadsheetBridgeCodec`: in `encodeJSONRecordsData` (`lines 400-405`), emit the pending HTTPS URL string when `doc.values[field.id]?.pendingRemoteImageReference != nil` instead of `NSNull()`; in `exportDelimited` / `exportMarkdownTable` (`lines 209-215, 265-271`), include `.image` columns (exporting pending HTTPS URLs or `ref.originalFilename`) or provide a lossless round-trip option so offline CSV/JSON exports do not wipe pending remote image URLs.
2. Trigger `ingestPendingInlineDataImages` (even offline) and `scheduleBackgroundRemoteImageHydrationIfOnline` inside `shortcutsUpdateDocumentWithDictionaryJSON` (`CurioVaultSessionShortcutsExtensions.swift:815`), `shortcutsAppendItemToField` (`line 903`), and `reloadFromDatabase()` (on cold launch and after inbound CloudKit/LAN/Watch sync).
3. In `CurioAppIntents` (`CurioAddDocumentIntent`, `CurioUpdateDocumentIntent`, `CurioUpdateValuesWithDictionaryIntent`, `CurioSyncSpreadsheetIntent`), `await` bounded remote image hydration (e.g., up to 6s when online) before returning from `perform()` so headless Shortcuts neither suspend mid-download nor return `nil` to an immediately chained `Get Image or File Value` action.
4. In `CurioVaultSessionStore.moveDocument` (`lines 2191-2194, 2242`), preserve pending `.text("https://...")` values on `.image` fields when mapping to the destination collection's primary `.image` field.
```

### CURIO-034: 13 Read & Typed-Value AppIntents Capture Unhydrated Pre-Unlock `DocumentRecord` Struct Before `authorizeShortcutsAccess`, Returning Empty/`nil` After Touch ID Succeeds

- **Status:** `RESOLVED` in `v2.9.2` (Build `39`) — Regression-verified in `Audit*BugTests.swift` (`CurioCoreTests` & `CurioTests`)
- **Severity:** `High`
- **Primary Subsystem:** `Apple Shortcuts`
- **Affected Subsystems:** `Apple Shortcuts`, `Exporting`
- **Target Module:** `Curio, CurioiOS`
- **File:** `Curio/Intents/CurioDocumentValueAndNavigationIntents.swift` (Lines `84-93, 118-138, 326-335, 362-371, 398-407, 434-443, 490-508, 536-545, 573-582, 610-619, 649-664, 692-706`)
- **Symbol:** `CurioGetDocumentByIDIntent.perform(), CurioGetDocumentsByIDsIntent.perform(), CurioGetDateValueIntent.perform(), CurioGetDecimalValueIntent.perform(), CurioGetIntegerValueIntent.perform(), CurioGetBooleanValueIntent.perform(), CurioGetTimeValueIntent.perform(), CurioGetLinkedDocumentValueIntent.perform(), CurioGetLinkedDocumentsValueIntent.perform(), CurioGetGroupValuesIntent.perform(), CurioGetImageOrFileValueIntent.perform(), CurioGetLocationValueIntent.perform(), CurioGetDocumentValueIntent.perform()`

#### Root Cause

When a collection has `isLocked == true` and is not yet in `unlockedCollectionIDs`, `CurioDatabase.fetchAllDocumentsLocked(unlockedCollectionIDs:)` (`Packages/CurioCore/Sources/CurioCore/Database/SQLiteDatabase.swift:1069-1105`) populates `documentsByID` with unhydrated shell `DocumentRecord` value-type structs whose `values` dictionary is `[:]` and `coverBanner` is `nil`. In `CurioGetDocumentValueIntent.perform()` (`Curio/Intents/CurioAppIntents.swift:780-824`) and all 12 document/field getter intents in `Curio/Intents/CurioDocumentValueAndNavigationIntents.swift` (`86-91`, `126-135`, `328-333`, `364-369`, `400-405`, `436-441`, `492-497`, `538-543`, `575-580`, `612-617`, `651-657`, `694-700`), `perform()` binds `let doc = host.shortcutsDocument(id: ...)` (or `shortcutsFindDocument(...)`) *before* `try await host.authorizeShortcutsAccess(to: col, ...)`. When `authorizeShortcutsAccess` prompts Touch ID / Face ID and runs `reloadFromDatabase()`, `store.documentsByID` is updated with decrypted field values, but `perform()` continues reading from the stale local `doc` struct copy (`doc.values == [:]`), returning `""`, `nil`, `false`, `[]`, or `"Untitled"` right after the user authenticates.

#### Reproduction Scenario

1. Create a biometric-protected collection (`isLocked = true`, Shortcuts Policy = `Require Biometrics`) with a document containing `Amount = 49.99`, `Date = 2026-12-13`, and a `Cover` image, and note its Short ID.
2. Lock protected collections in Curio.
3. Run `Get Document by ID` (with that Short ID) followed by `Get Decimal Value` (`Field Name = "Amount"`) or `Get Field Text or Document JSON` (`Field Name = "Amount"`), and approve Touch ID / Face ID when prompted.
4. Observe Touch ID succeeds, yet `Get Document by ID` returns a `CurioDocumentEntity` with `title == "Untitled"` and empty `fieldsJSON`, `Get Decimal Value` returns `nil`, and `Get Field Text or Document JSON` returns `""`.

#### Concrete Fix

Re-fetch the hydrated `DocumentRecord` from `host.shortcutsDocument(id: initialDoc.id)` *after* `try await host.authorizeShortcutsAccess(to: col, actionName: ...)` completes in `Curio/Intents/CurioAppIntents.swift:781-790` and all 12 getter intents in `Curio/Intents/CurioDocumentValueAndNavigationIntents.swift`:
```swift
guard let shellDoc = host.shortcutsDocument(id: document.id),
      let col = host.shortcutsCollection(id: shellDoc.collectionID) else {
    throw CurioSecurityError.vaultLocked
}
try await host.authorizeShortcutsAccess(to: col, actionName: actionLabel)
guard let doc = host.shortcutsDocument(id: shellDoc.id) else {
    throw CurioSecurityError.vaultLocked
}
```

### CURIO-035: `.secret` Schema Type-Downgrade, Enumeration, and Deletion via `Add or Configure Field`, `Delete Field`, and Secret Group Assignment Stripping Gaps

- **Status:** `RESOLVED` in `v2.9.2` (Build `39`) — Regression-verified in `Audit*BugTests.swift` (`CurioCoreTests` & `CurioTests`)
- **Severity:** `High`
- **Primary Subsystem:** `Apple Shortcuts`
- **Affected Subsystems:** `Apple Shortcuts`, `Exporting`
- **Target Module:** `CurioCore, Curio, CurioiOS`
- **File:** `Packages/CurioCore/Sources/CurioCore/Automation/CurioVaultSessionShortcutsExtensions.swift` (Lines `135-256`)
- **Symbol:** `CurioVaultSessionStore.shortcutsUpsertField(...), CurioVaultSessionStore.shortcutsDeleteField(id:in:), stripSecretFieldAssignments(_:fields:)`

#### Root Cause

1) `shortcutsUpsertField` (`Packages/CurioCore/Sources/CurioCore/Automation/CurioVaultSessionShortcutsExtensions.swift:145-147, 208-216`, invoked by `CurioUpsertCollectionFieldIntent`) matches an existing field by case-insensitive name and overwrites `existing.kind = kind` without guarding against `existing.kind == .secret` (or `existing.configuration.groupItemKind == .secret`) or rejecting `kind == .secret` downgrades. A Shortcut can call `Add or Configure Field` on an existing `.secret` column (e.g. `'Password'` or `'Matter / Pairing Code'`) with `fieldType = .text`, silently converting the encrypted secret column into `.text` so subsequent `Update Field Value` or `Delete Field` calls overwrite or destroy the `EncryptedSecretEnvelope` values. 2) `CurioFieldEntityQuery` (`Curio/Intents/CurioExtendedEntitiesAndFindIntents.swift:369-408`) and `CurioGetCollectionFieldsIntent` (`804-839`) expose `.secret` fields, and `CurioDeleteCollectionFieldIntent` (`961-999` -> `shortcutsDeleteField` lines `240-256`) permits Shortcuts to permanently delete `.secret` fields and wipe every document's encrypted secret envelope. 3) `stripSecretFieldAssignments` (`Curio/Intents/CurioAppIntents.swift:37-51`) only strips `fields.filter { $0.kind == .secret }` by `field.name`, omitting `.group` fields with `configuration.groupItemKind == .secret` (and UUID keys), while `CurioGetDocumentValueIntent` (`Curio/Intents/CurioAppIntents.swift:791, 809-824`) omits `groupItemKind == .secret` from its `Blocked (Secret Field Redacted)` check.

#### Reproduction Scenario

1. Create a collection from the `Smart Home & Matter` template (which contains `'Matter / Pairing Code'` of `FieldKind.secret`) and save an encrypted pairing code on a device record.
2. Run `Add or Configure Field` (`CurioUpsertCollectionFieldIntent`) on that collection with `Field Name = "Matter / Pairing Code"` and `Field Type = Text`.
3. Observe `shortcutsUpsertField` overwrites `existing.kind` from `.secret` to `.text` without error.
4. Run `Update Field Value` (`Field Name = "Matter / Pairing Code"`, `New Value = "overwritten"`) or `Delete Field`: the encrypted `EncryptedSecretEnvelope` in SQLite is permanently overwritten or deleted.

#### Concrete Fix

Forbid mutating or deleting `.secret` (and `.group` of `.secret`) fields from external Shortcuts automation, and unify secret-field detection across scalar and group fields:
```swift
// In CurioVaultSessionShortcutsExtensions.swift:
private static func isProtectedSecretField(_ field: FieldDefinition) -> Bool {
    field.kind == .secret || (field.kind == .group && field.configuration.groupItemKind == .secret)
}

// In shortcutsUpsertField(...) right after resolving `existingMatch` (line 147):
if let existing = existingMatch, Self.isProtectedSecretField(existing) {
    throw CurioShortcutsActionError.fieldIsEncryptedSecret(existing.name)
}
if kind == .secret && existingMatch != nil {
    throw CurioShortcutsActionError.fieldIsEncryptedSecret(cleanName)
}

// In shortcutsDeleteField(id:in:) (line 248):
if Self.isProtectedSecretField(target) {
    throw CurioShortcutsActionError.fieldIsEncryptedSecret(target.name)
}
```
And in `Curio/Intents/CurioAppIntents.swift:37-51, 791, 810`, treat `field.kind == .secret || (field.kind == .group && field.configuration.groupItemKind == .secret)` and `field.id.uuidString.lowercased()` as protected secrets.

### CURIO-036: Cross-Collection Links, Reciprocal Inverse Injection, and Formula/Rollup Exports Bypass Target Collection .disabled/.requireBiometrics Policies and Leak Locked Document Short IDs & Counts

- **Status:** `RESOLVED` in `v2.9.2` (Build `39`) — Regression-verified in `Audit*BugTests.swift` (`CurioCoreTests` & `CurioTests`)
- **Severity:** `High`
- **Primary Subsystem:** `Apple Shortcuts`
- **Affected Subsystems:** `Apple Shortcuts`, `Exporting`, `CSV Handling`, `Importing`
- **Target Module:** `CurioCore, Curio, CurioiOS`
- **File:** `Packages/CurioCore/Sources/CurioCore/Automation/CurioVaultSessionShortcutsExtensions.swift` (Lines `190-196, 233-235, 711-731`)
- **Symbol:** `CurioVaultSessionStore.shortcutsExtractLinkedDocuments(fieldNamed:on:), CurioVaultSessionStore.shortcutsUpsertField(...), SpreadsheetBridgeCodec.formattedCellString(field:doc:context:)`

#### Root Cause

1) `CurioUpsertCollectionFieldIntent.perform()` (`Curio/Intents/CurioExtendedEntitiesAndFindIntents.swift:939-952`) calls `authorizeShortcutsAccess` only on the source `collection`, never on `targetCollection`. When `createReciprocalInverse` is `true` (default), `shortcutsUpsertField` (`CurioVaultSessionShortcutsExtensions.swift:233-235`) injects a reciprocal `Inverse Relationship` field directly into `targetCollection` even if `targetCollection` is a locked `.requireBiometrics` vault or has `effectiveShortcutsPolicy == .disabled`. 2) `shortcutsExtractLinkedDocuments` (`711-720`, backing `Get Linked Document`, `Get Linked Documents`, and `Get Group or Tag Items`) filters target records by `shortcutsEligibleCollections().filter { isCollectionUnlocked($0) }`, which includes `.requireBiometrics` collections whenever unlocked in the foreground app (or unlocked in background RAM via Finding 2) — returning full `CurioDocumentEntity` payloads (including `fieldsJSON`) from a `.requireBiometrics` collection without running `authorizeShortcutsAccess` (zero Touch ID / Face ID prompt). 3) `SpreadsheetBridgeCodec.formattedCellString` (`Packages/CurioCore/Sources/CurioCore/Codecs/SpreadsheetBridgeCodec.swift:304-319`), `encodeJSONRecordsData` (`364-379`), `CurioGetDocumentValueIntent` (`Curio/Intents/CurioAppIntents.swift:794-824`), `CurioDocumentEntity.fieldsJSON` (`259-267`), and `CurioExportSpreadsheetIntent` (`1145-1155`) evaluate cross-collection links, rollups, and `{Link.TargetField}` formulas against unfiltered `formulaContext`, leaking titles, Short IDs, and field values from collections set to `effectiveShortcutsPolicy == .disabled` or `.requireBiometrics`. 4) Even when a target collection is completely locked (`isCollectionHydrationAllowed == false`), `SQLiteDatabase.fetchAllDocumentsLocked` (`SQLiteDatabase.swift:1055-1106`) populates `documentsByID` with shell `DocumentRecord`s carrying real `id`, `shortID`, and `collectionID`. Because `FormulaEvaluationContext`, `SpreadsheetBridgeCodec.resolveTargetDocumentID` (`SpreadsheetBridgeCodec.swift:799-821`), and `FormulaAndSummaryEngine.resolveLinkedDocuments` (`FormulaAndSummaryEngine.swift:38-83`) do not filter out locked collections, unauthenticated CSV upserts can probe 6-character Short IDs/UUIDs to confirm locked document existence, and CSV/JSON/Summary/Shortcuts exports of an unlocked collection leak `"Untitled (<shortID>)"` and locked link counts.

#### Reproduction Scenario

1. Create Collection B ('Executive Compensation'), add records, and set Collection B's Shortcuts Policy to `.disabled` ('Disabled for Shortcuts') — or `.requireBiometrics` while unlocked in Curio's window.
2. Create Collection A ('Projects', Shortcuts Policy = `.allowed`) with a `Document` link field pointing to Collection B and a `Formula` field `{CompLink.Salary}`.
3. Run `Export Collection to Spreadsheet` or `Get Field Text or Document JSON` (or `Get Linked Document` when Collection B is `.requireBiometrics`) on Collection A.
4. Observe Collection B's titles, Short IDs, and `{CompLink.Salary}` values are exported in plaintext with zero biometric prompt and despite Collection B being explicitly disabled for Shortcuts.

#### Concrete Fix

```swift
1. In `CurioUpsertCollectionFieldIntent.perform()` (`Curio/Intents/CurioExtendedEntitiesAndFindIntents.swift:939-952`), if `let targetEntity = targetCollection`, resolve `targetCol` via `host.shortcutsCollection(id: targetEntity.id)`, reject if `targetCol.effectiveShortcutsPolicy == .disabled`, and call `try await host.authorizeShortcutsAccess(to: targetCol, actionName: "Link Target Collection (\(fieldName))")` before mutating schema.
2. Build a policy-scoped `shortcutsScopedFormulaContext(authorizedCollectionIDs: Set<UUID>)` on `CurioVaultSessionStore` that filters `documentsByID` and `fieldsByCollection` strictly to collections where `(col.effectiveShortcutsPolicy == .allowed && isCollectionUnlocked(col)) || authorizedCollectionIDs.contains(col.id)`, and use that scoped context in `shortcutsFormulaContext()`, `shortcutsExtractLinkedDocuments`, `CurioDocumentEntity.from`, `CurioGetDocumentValueIntent`, and `shortcutsExportSpreadsheet`.
3. Exclude locked unhydrated collections (`!isCollectionUnlocked(col)`) from `CurioVaultSessionStore.formulaEvaluationContext()` so `SpreadsheetBridgeCodec.resolveTargetDocumentID` and `FormulaAndSummaryEngine.resolveLinkedDocuments` never resolve or leak shell `DocumentRecord` Short IDs or counts from locked vaults.
```

### CURIO-037: Apple Shortcuts .requireBiometrics Authentication Bypass in shortcutsEligibleSavedViews, CurioSavedViewEntityQuery, CurioFieldEntityQuery, and CurioFindViewsIntent Exports Saved Views, Schema Fields, and Formulas Without Biometric Prompt

- **Status:** `RESOLVED` in `v2.9.2` (Build `39`) — Regression-verified in `Audit*BugTests.swift` (`CurioCoreTests` & `CurioTests`)
- **Severity:** `High`
- **Primary Subsystem:** `Exporting`
- **Affected Subsystems:** `Exporting`, `Apple Shortcuts`
- **Target Module:** `CurioCore`
- **File:** `Packages/CurioCore/Sources/CurioCore/Automation/CurioVaultSessionShortcutsExtensions.swift` (Lines `258-269`)
- **Symbol:** `public func shortcutsEligibleSavedViews(in collectionID: UUID? = nil) -> [SavedViewDefinition]`

#### Root Cause

CurioShortcutsBridge.authorizeShortcutsAccess(to:actionName:) (CurioShortcutsBridge.swift:318-323) specifies that collections configured with `.requireBiometrics` must require LocalAuthentication on every Shortcut execution, even if the collection is unlocked in the active app UI (or is an unencrypted collection whose Shortcuts Access policy was explicitly set to 'Require Touch ID / Face ID'). Unlike shortcutsEvaluatedSummaries (CurioVaultSessionShortcutsExtensions.swift:379), which restricts unscoped queries to `$0.effectiveShortcutsPolicy == .allowed`, shortcutsEligibleSavedViews (lines 258-269) returns views for all unlocked `shortcutsEligibleCollections()` (which includes `.requireBiometrics`). Consequently, CurioSavedViewEntityQuery (CurioExtendedEntitiesAndFindIntents.swift:223-253), CurioFindViewsIntent when `collection == nil` (lines 778-799), and CurioFieldEntityQuery (lines 372-407) export Saved View names, collection names, Field names/types, and live `formulaExpression` strings from `.requireBiometrics` collections to Apple Shortcuts with zero biometric authentication.

#### Reproduction Scenario

1. Configure a collection (either unlocked, or protected and currently open in Curio) with Shortcuts Access = 'Require Touch ID / Face ID' (.requireBiometrics), add custom fields including a Formula field, and save a Smart View.
2. Run an Apple Shortcut containing 'Find Views' (with Collection left empty) or an entity lookup on CurioFieldEntityQuery / CurioSavedViewEntityQuery.
3. All Saved Views, field names, field types, and formula expressions from the `.requireBiometrics` collection are exported immediately without prompting Touch ID / Face ID.

#### Concrete Fix

```swift
// In CurioVaultSessionShortcutsExtensions.swift:258-269:
public func shortcutsEligibleSavedViews(
    in collectionID: UUID? = nil,
    includeBiometricGatedWhenAuthorized: Bool = false
) -> [SavedViewDefinition] {
    let allowedColIDs = Set(
        shortcutsEligibleCollections()
            .filter {
                isCollectionUnlocked($0)
                    && (includeBiometricGatedWhenAuthorized || $0.effectiveShortcutsPolicy == .allowed)
            }
            .map(\.id)
    )
    return savedViews.filter { view in
        guard allowedColIDs.contains(view.collectionID) else { return false }
        if let collectionID, view.collectionID != collectionID { return false }
        return true
    }
}

// In CurioFindViewsIntent.perform() (CurioExtendedEntitiesAndFindIntents.swift:789), pass:
// core.shortcutsEligibleSavedViews(in: collection?.id, includeBiometricGatedWhenAuthorized: collection != nil)
// And in CurioFieldEntityQuery (CurioExtendedEntitiesAndFindIntents.swift:376, 392), filter:
// for col in core.shortcutsEligibleCollections() where col.effectiveShortcutsPolicy == .allowed && core.isCollectionUnlocked(col)
```

### CURIO-038: All 10 Shared List (`PicklistDefinition`) EntityQueries and AppIntents Bypass Vault Lock State, Per-Collection Shortcuts Policy, and Read Audit Logging

- **Status:** `RESOLVED` in `v2.9.2` (Build `39`) — Regression-verified in `Audit*BugTests.swift` (`CurioCoreTests` & `CurioTests`)
- **Severity:** `High`
- **Primary Subsystem:** `Apple Shortcuts`
- **Affected Subsystems:** `Apple Shortcuts`
- **Target Module:** `Curio, CurioiOS`
- **File:** `Curio/Intents/CurioExtendedEntitiesAndFindIntents.swift` (Lines `51-175, 623-707, 1049-1317`)
- **Symbol:** `CurioListEntityQuery, CurioListItemEntityQuery, CurioFindListsIntent, CurioFindListItemsIntent, CurioAddListIntent, CurioGetListItemsIntent, CurioAddListItemIntent, CurioFindOrAddListItemIntent, CurioDeleteListItemIntent, CurioDeleteListIntent`

#### Root Cause

`CurioVaultSessionStore.reloadFromDatabase()` (`Packages/CurioCore/Sources/CurioCore/Store/CurioVaultSessionStore.swift:184, 190`) loads all workspace `picklists` unconditionally regardless of collection lock state. In `Curio/Intents/CurioExtendedEntitiesAndFindIntents.swift`, `CurioListEntityQuery` (`51-101`), `CurioListItemEntityQuery` (`128-175`), `CurioFindListsIntent` (`623-661`), `CurioFindListItemsIntent` (`663-707`), `CurioAddListIntent` (`1049-1097`), `CurioGetListItemsIntent` (`1099-1130`), `CurioAddListItemIntent` (`1132-1188`), `CurioFindOrAddListItemIntent` (`1190-1234`), `CurioDeleteListItemIntent` (`1236-1276`), and `CurioDeleteListIntent` (`1278-1317`) only call `resolveShortcutsCoreVaultStore()` (which checks the global `isShortcutsEnabled` switch) and never inspect whether collections referencing a `PicklistDefinition` (`field.configuration.sharedPicklistID == list.id`) are locked or configured with `effectiveShortcutsPolicy == .disabled` / `.requireBiometrics`. Additionally, `CurioGetListItemsIntent.perform()` (`1122-1129`) omits `CurioPrivacyPolicy.shared.recordShortcutsActivity(...)`. Even when 100% of collections in Curio are locked or disabled for Shortcuts, external Shortcuts can enumerate, modify, and delete Shared Lists and their items without authentication.

#### Reproduction Scenario

1. Create a Shared List named 'Private Clients' used exclusively by a biometric-locked collection whose Shortcuts Policy is `.disabled` (or lock all collections in Curio).
2. From the Shortcuts app, run `Find Lists` -> `Get List Items` -> `Delete List` targeting `'Private Clients'`.
3. Observe all items in `'Private Clients'` are leaked and the entire Shared List is permanently deleted without any biometric prompt or policy block, and `Get List Items` writes no entry to the Shortcuts Activity Log.

#### Concrete Fix

Add a policy helper on `CurioVaultSessionStore` that determines which `PicklistDefinition` records are accessible and require biometric authorization when referenced by protected collections:
```swift
public func shortcutsAccessiblePicklists() -> [PicklistDefinition] {
    let allColsByID = Dictionary(uniqueKeysWithValues: collections.map { ($0.id, $0) })
    return picklists.filter { list in
        let referencingCols = fieldsByCollection.values.joined()
            .filter { $0.configuration.sharedPicklistID == list.id }
            .compactMap { allColsByID[$0.collectionID] }
        guard !referencingCols.isEmpty else {
            return collections.contains { $0.effectiveShortcutsPolicy == .allowed && isCollectionUnlocked($0) }
        }
        return referencingCols.contains { $0.effectiveShortcutsPolicy != .disabled && isCollectionUnlocked($0) }
            && !referencingCols.contains { $0.isLocked && !isCollectionUnlocked($0) }
    }
}
```
Before mutating or deleting a Shared List in `CurioAddListItemIntent`, `CurioFindOrAddListItemIntent`, `CurioDeleteListItemIntent`, and `CurioDeleteListIntent`, call `try await host.authorizeShortcutsAccess(to: col, ...)` for every referencing collection (rejecting if any referencing collection is locked or `.disabled`), and add `CurioPrivacyPolicy.shared.recordShortcutsActivity(...)` to `CurioGetListItemsIntent`.

### CURIO-039: Cold-Launch CurioProStore StoreKit 2 Entitlement Race Falsely Caps or Blocks Paid Pro Subscribers in Headless Shortcuts and Cold-Launch Share Extension CSV Drains

- **Status:** `RESOLVED` in `v2.9.2` (Build `39`) — Regression-verified in `Audit*BugTests.swift` (`CurioCoreTests` & `CurioTests`)
- **Severity:** `High`
- **Primary Subsystem:** `Apple Shortcuts`
- **Affected Subsystems:** `Apple Shortcuts`, `Importing`, `CSV Handling`, `API`
- **Target Module:** `Curio, CurioiOS, CurioCore, CurioWatch`
- **File:** `Curio/Store/CurioProStore.swift` (Lines `145-186, 242-286`)
- **Symbol:** `CurioProStore.isProUnlocked, CurioProStore.startLifecycleListeners(), MobileWorkspaceStore.init()`

#### Root Cause

In `AppStoreRelease` (`CURIO_APP_STORE`), `CurioProStore.hasPurchasedStoreKitPro` initializes to `false` in RAM (`Curio/Store/CurioProStore.swift:151`) with no Keychain-cached verified entitlement state, and `startLifecycleListeners()` (`lines 242-269`) spawns an unstructured `Task { await self.checkCurrentEntitlements() }` without awaiting completion. Two cold-launch data-loss/blocking races result:
1) Cold-launch iOS Share Extension CSV spool truncation (`CurioiOS/CurioiOSApp.swift:50-55`): `let sharedStore = MobileWorkspaceStore.shared` executes `MobileWorkspaceStore.init()` -> `drainPendingWebClipsAndShareSpool()` synchronously *before* line 54 calls `sharedStore.proStore.startLifecycleListeners()`, so `drainPendingShareCSVSpool` passes `freeTierCapPerCollection: 100` and silently truncates 400 rows of a 500-row CSV shared by a paying Pro subscriber.
2) Cold-launch headless `AppIntents` (`Add Document`, `Auto-Fill from Catalog`, `Clone Document`, `Sync Spreadsheet`): `perform()` runs on `@MainActor` before `Transaction.currentEntitlements` finishes (and before `App.init()` runs if launched headlessly), reading `proStore.isProUnlocked == false` and falsely rejecting or truncating paid Pro users at 100 documents.

#### Reproduction Scenario

1. Purchase Curio Pro (`com.curiodb.app.pro.lifetime`) in an `AppStoreRelease` build and force-quit Curio.
2. Share a 500-row CSV via the iOS Share Extension and launch CurioiOS: `MobileWorkspaceStore.init()` drains the CSV spool while `hasPurchasedStoreKitPro == false`, silently discarding 400 rows.
3. Alternatively, with 100 documents in a collection and Curio not running, execute `Add Document` or `Sync Spreadsheet into Collection` from a background Shortcut (`openAppWhenRun = false`): `perform()` executes before `checkCurrentEntitlements()` completes and rejects or truncates the paid Pro user.

#### Concrete Fix

```swift
1. Cache a Keychain-backed verified StoreKit 2 Pro flag in `CurioProStore` (set on verified `Transaction.currentEntitlements` / `Transaction.updates`, cleared only after `Transaction.currentEntitlements` finishes enumerating zero active verified entitlements).
2. Add an idempotent `public func ensureEntitlementsLoaded() async` on `CurioProStore` that starts and awaits the initial `checkCurrentEntitlements()` task once; `await store.proStore.ensureEntitlementsLoaded()` inside `resolveShortcutsHostStore()` (`Curio/Intents/CurioAppIntents.swift:8-24`) and defer `drainPendingWebClipsAndShareSpool()` on cold launch until `ensureEntitlementsLoaded()` resolves.
```

### CURIO-040: `CurioCalculateSummaryIntent` Silently Returns Total Document Count for Non-Existent Field Names and Ignores `.checkbox` Fields on `.percentTrue`

- **Status:** `RESOLVED` in `v2.9.2` (Build `39`) — Regression-verified in `Audit*BugTests.swift` (`CurioCoreTests` & `CurioTests`)
- **Severity:** `High`
- **Primary Subsystem:** `Apple Shortcuts`
- **Affected Subsystems:** `Apple Shortcuts`
- **Target Module:** `Curio, CurioiOS`
- **File:** `Curio/Intents/CurioAppIntents.swift` (Lines `946-1023`)
- **Symbol:** `CurioCalculateSummaryIntent.perform()`

#### Root Cause

1) In `CurioCalculateSummaryIntent.perform()` (`Curio/Intents/CurioAppIntents.swift:983-998`), when `metric` is `.sum`, `.average`, `.minimum`, `.maximum`, or `.percentTrue` and the caller passes an explicit `fieldName` that does not match any non-secret field in `collection` (for example, running `Water Habit Tracker in Curio.shortcut` with `fieldName = "Amount (oz)"` against a collection whose field is named `Amount`, or making a typo), `targetField` resolves to `nil`. Instead of throwing `CurioShortcutsActionError.fieldNotFound`, lines 992-998 return `"\(docs.count)"` as the result value, silently substituting document count for a monetary/numeric Sum or Average! 2) When `metric == .percentTrue` ('Percent Checked') and `fieldName` is blank, the auto-selection predicate at lines 987-989 (`$0.kind == .currency || $0.kind == .decimal || $0.kind == .integer || $0.kind == .formula`) omits `$0.kind == .checkbox`, selecting an unrelated numeric field or falling back to document count. 3) In `.overview` (`968-978`), `CollectionSummaryEntry` items with `entry.function == .count` (`entry.fieldID == nil`) are skipped, and `.percentTrue` / `.rating` entries bypass `CurioVaultSessionStore.evaluateSummaryEntry`'s `"75%"` / `"4.5 ★"` formatting (`Packages/CurioCore/Sources/CurioCore/Store/CurioVaultSessionStore.swift:1596-1622`).

#### Reproduction Scenario

1. Open an `Expenses` collection containing 5 items totaling `$250.00` (field named `Amount`).
2. Run `Calculate Collection Summary` with `Metric = Sum` and `Field Name = "Price"` (or run `Water Habit Tracker in Curio.shortcut` connected to `Expenses`).
3. Observe `Calculate Collection Summary` succeeds without error and returns `"5"` (the item count!) instead of throwing `Field "Price" was not found`.
4. Next, run `Calculate Collection Summary` on `Wishlist & Gift Ideas` with `Metric = Percent Checked` and `Field Name` left blank: observe it computes `.percentTrue` against `Price` (`.currency`) instead of `Purchased` (`.checkbox`).

#### Concrete Fix

Throw `CurioShortcutsActionError.fieldNotFound` when an explicit `fieldName` is not found, prioritize `.checkbox` fields for `.percentTrue`, and delegate `.overview` formatting to `evaluateSummaryEntry`:
```swift
if metric == .overview {
    var parts: [String] = ["\(docs.count) document\(docs.count == 1 ? "" : "s")"]
    if let core = (store as? any CurioShortcutsHostStore)?.shortcutsCoreVaultStore {
        for entry in col.summaryEntries {
            if let fid = entry.fieldID, !safeFields.contains(where: { $0.id == fid }) { continue }
            parts.append("\(entry.title): \(core.evaluateSummaryEntry(entry, in: col.id))")
        }
    }
    let summaryLine = "\(colLabel) — " + parts.joined(separator: " • ")
    return .result(value: summaryLine, dialog: "\(summaryLine)")
}

let trimmedField = fieldName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
let field: FieldDefinition
if !trimmedField.isEmpty {
    guard let matched = safeFields.first(where: { $0.name.caseInsensitiveCompare(trimmedField) == .orderedSame }) else {
        throw CurioShortcutsActionError.fieldNotFound(trimmedField)
    }
    field = matched
} else if metric == .percentTrue,
          let checkboxField = safeFields.first(where: { $0.kind == .checkbox }) {
    field = checkboxField
} else if let numericField = safeFields.first(where: {
    $0.kind == .currency || $0.kind == .decimal || $0.kind == .integer || $0.kind == .rating || $0.kind == .formula
}) {
    field = numericField
} else {
    throw CurioShortcutsActionError.fieldNotFound(metric.rawValue)
}
```

### CURIO-041: Bundled Showcase `.shortcut` Workflows Drop/Erase `.date` Fields on Unformatted `CurrentDate` Tokens, Target Non-Existent Template Columns, and Misconfigure `WFPropertyVariableAggrandizement`

- **Status:** `RESOLVED` in `v2.9.2` (Build `39`) — Regression-verified in `Audit*BugTests.swift` (`CurioCoreTests` & `CurioTests`)
- **Severity:** `High`
- **Primary Subsystem:** `Apple Shortcuts`
- **Affected Subsystems:** `Apple Shortcuts`, `Importing`, `CSV Handling`
- **Target Module:** `Curio, CurioiOS, CurioCore`
- **File:** `scripts/generate_starter_shortcuts.py` (Lines `66-68, 250-299, 345-397, 420-440, 480-539`)
- **Symbol:** `current_date_token(), build_showcase_workflows(), FieldValue.parseCachedCSVDate(_:)`

#### Root Cause

1) `current_date_token()` (`scripts/generate_starter_shortcuts.py:66-68`) emits a bare `{"Type": "CurrentDate"}` attachment with no `WFDateFormatVariableAggrandizement` (`ISO 8601`). At runtime in Shortcuts, coercing an unformatted `CurrentDate` token into a `WFTextTokenString` parameter produces a locale-formatted Medium-Date + Short-Time string (e.g. `"Dec 13, 2026 at 9:41 AM"` in `en_US` or localized month/date text in non-English locales). Both `CurioAddDocumentIntent` and `CurioSetSingleFieldValueIntent` parse `.date` fields through `FieldValue.parseCSVCell(_:as:)` -> `parseCachedCSVDate` (`Packages/CurioCore/Sources/CurioCore/Models/FieldValue.swift:1495-1499, 1541-1564`), which only accepts `en_US_POSIX` date-only strings (`yyyy-MM-dd`, `MM/dd/yyyy`, `dd/MM/yyyy`, `MMM d, yyyy`, `yyyy/MM/dd`) or strict ISO-8601, returning `nil` -> `.empty`! Consequently: (a) `Smart Home Battery & Matter Lookup in Curio.shortcut` calls `CurioSetSingleFieldValueIntent(fieldName: "Last Battery Swap", value: CurrentDate)`, which parses to `.empty` and *deletes* any existing `Last Battery Swap` date (`CurioVaultSessionShortcutsExtensions.swift:418`), breaking `Days Since Battery Swap` and resetting `Battery Health` to `"Set Swap Date"`; (b) `Water Habit Tracker in Curio.shortcut` silently drops `Logged At` on every drink logged; (c) `Auto-Log iPhone Trigger Event to Curio.shortcut` and `Smart Home Away & Vault Lock in Curio.shortcut` silently drop `Date`. 2) Template schema mismatches: `Smart Home Away & Vault Lock in Curio.shortcut` (`517-524`) writes `Date` and `Body` (fields of `BuiltInTemplates.notesTemplate` at `BuiltInTemplates.swift:1485-1516`, which is missing from both `BuiltInTemplates.all` at `46-64` and `CurioShortcutTemplateChoice` at `CurioAppIntents.swift:463-515`), while `Auto-Log iPhone Trigger Event to Curio.shortcut` (`263-271`) writes `Date`, `Notes`, and `Source` (none of `Notes` or `Source` exist in `Expenses`, `BuiltInTemplates.swift:878-914`). 3) In `Navigate to Curio Address in Apple Maps.shortcut` (`424-436`), `WFPropertyVariableAggrandizement` sets `"PropertyName": "directionsURL"` and `"OutputName": "Location"` instead of the localized `@Property(title: "Directions URL")` display name (`"Directions URL"` with `"PropertyUserInfo": "directionsURL"`) and `CurioLocationEntity` type name `"Curio Location"` (`CurioDocumentValueAndNavigationIntents.swift:654, 661`).

#### Reproduction Scenario

1. Create a `Smart Home & Matter` collection with a device whose `Last Battery Swap` is `2025-01-01` (`Battery Health` = `'Replace Soon'`).
2. Install and run bundled `Smart Home Battery & Matter Lookup in Curio.shortcut`, connect step 2 to `Smart Home & Matter`, and pick the device.
3. Open the device in Curio: instead of stamping today's date and setting `Battery Health` to `'Good'`, `Last Battery Swap` has been wiped to empty and `Battery Health` reads `'Set Swap Date'`.
4. Run `Water Habit Tracker in Curio.shortcut` on `Water & Habit Log`: `Logged At` is completely blank on the newly created drink entry.

#### Concrete Fix

1. In `Packages/CurioCore/Sources/CurioCore/Models/FieldValue.swift:1553-1564`, extend `parseCachedCSVDate` (or fall back to `CurioVaultSessionStore.parseFlexibleDate` / `DateFormatter` with `.medium`/`.short` date+time styles and `NSDataDetector(types: NSTextCheckingResult.CheckingType.date.rawValue)`) so localized Shortcuts `CurrentDate` strings with time components parse reliably into `Date`.
2. In `scripts/generate_starter_shortcuts.py:66-68`, attach an ISO-8601 date aggrandizement to `current_date_token()`:
```python
def current_date_token() -> dict:
    return {
        "Type": "CurrentDate",
        "Aggrandizements": [
            {
                "Type": "WFDateFormatVariableAggrandizement",
                "WFDateFormatStyle": "ISO 8601",
                "WFISO8601IncludeTime": False,
            }
        ],
    }
```
3. Add `notesTemplate` (plus `gamesTemplate` and `credentialsVaultTemplate`) to `BuiltInTemplates.all` and `CurioShortcutTemplateChoice`, fix `WFPropertyVariableAggrandizement` in `Navigate to Curio Address in Apple Maps` to include `"PropertyName": "Directions URL"` and `"PropertyUserInfo": "directionsURL"`, and re-run `scripts/generate_starter_shortcuts.py` with `force_resign = True`.

### CURIO-042: Intra-batch duplicate collision in planSpreadsheetUpsert emits duplicate UUIDs and clobbers later row updates with stale Row 1 data

- **Status:** `RESOLVED` in `v2.9.2` (Build `39`) — Regression-verified in `Audit*BugTests.swift` (`CurioCoreTests` & `CurioTests`)
- **Severity:** `High`
- **Primary Subsystem:** `Importing`
- **Affected Subsystems:** `Importing`, `CSV Handling`, `Apple Shortcuts`
- **Target Module:** `CurioCore`
- **File:** `Packages/CurioCore/Sources/CurioCore/Codecs/SpreadsheetBridgeCodec.swift` (Lines `581-688`)
- **Symbol:** `public static func planSpreadsheetUpsert(data: Data, into collection: CollectionSchema, existingFields: [FieldDefinition], existingDocuments: [DocumentRecord], context: FormulaEvaluationContext, addNewColumns: Bool) throws -> SpreadsheetUpsertPlan`

#### Root Cause

In `SpreadsheetBridgeCodec.planSpreadsheetUpsert` (lines 581-688), newly created documents are appended to `inserted` (line 672) and simultaneously registered in `docsByShortID` and `docsByTitle` (lines 673-678). When a subsequent row in the same CSV/TSV matches that newly inserted document by `Short ID` or `Primary Title` (lines 619-625), the merged result is written into `updatedByID[existing.id]` (line 653) without updating or removing the original entry in `inserted`. Consequently, the same document UUID is emitted in both `plan.insertedDocuments` (stale first-row values) and `plan.updatedDocuments` (merged latest-row values), and because `upsertSpreadsheetData` concatenates `plan.updatedDocuments + plan.insertedDocuments` (`CurioVaultSessionStore.swift:1076`), the stale `insertedDocuments` copy overwrites the newer `updatedDocuments` copy.

#### Reproduction Scenario

1. Sync or paste a CSV/TSV into an unlocked collection containing two new rows with the same Primary Title (or same `Short ID`) that does not yet exist in the collection, e.g.:
   `Title,Notes,Amount`
   `Acme Hosting,Initial quote,10`
   `Acme Hosting,Final invoice,25`
2. Row 1 is not in `existingDocuments`, so `planSpreadsheetUpsert` creates `fresh` (UUID `U`, `Notes = "Initial quote"`, `Amount = 10`), appends it to `inserted` (line 672), and indexes `docsByTitle["acme hosting"] = fresh` (line 677).
3. Row 2 matches `fresh` via `docsByTitle` (line 624), merges `Notes = "Final invoice"` and `Amount = 25`, and stores the updated record in `updatedByID[U]` (line 653) while leaving the stale Row 1 copy inside `inserted`.
4. `CurioVaultSessionStore.upsertSpreadsheetData` (`CurioVaultSessionStore.swift:1076`) builds `let combinedDocs = plan.updatedDocuments + plan.insertedDocuments`, writing the newer Row 2 state first and immediately clobbering it in SQLite and memory with the stale Row 1 state (`Amount = 10`, `Notes = "Initial quote"`), while reporting `"1 added, 1 updated"` for a single document!

#### Concrete Fix

```swift
var insertedByID: [UUID: DocumentRecord] = [:]
var insertedOrder: [UUID] = []
var updatedByID: [UUID: DocumentRecord] = [:]
var skipped = 0

// ... inside `if var existing = matchedDoc` (lines 628-655):
// After merging incomingCells into `existing`:
if insertedByID[existing.id] != nil {
    // Intra-batch collision with a newly inserted row: update in-place inside `insertedByID`
    // instead of duplicating the UUID into `updatedByID`!
    insertedByID[existing.id] = existing
} else {
    updatedByID[existing.id] = existing
}
docsByShortID[existing.shortID.uppercased()] = existing
if let primaryTitleField {
    let newTitle = existing.values[primaryTitleField.id]?.stringValue
        .trimmingCharacters(in: .whitespacesAndNewlines)
        .lowercased() ?? ""
    if !newTitle.isEmpty {
        docsByTitle[newTitle] = existing
    }
}

// ... inside `else` (new row insert, lines 656-679):
insertedOrder.append(fresh.id)
insertedByID[fresh.id] = fresh

// At return (lines 682-687):
let finalInserted = insertedOrder.compactMap { insertedByID[$0] }
return SpreadsheetUpsertPlan(
    insertedDocuments: finalInserted,
    updatedDocuments: Array(updatedByID.values),
    createdFields: createdFields,
    skippedRowCount: skipped
)
```

### CURIO-043: upsertSpreadsheetData leaks created schema fields on failure, drops forward intra-batch links in memory, and over-stamps sync HLCs

- **Status:** `RESOLVED` in `v2.9.2` (Build `39`) — Regression-verified in `Audit*BugTests.swift` (`CurioCoreTests` & `CurioTests`)
- **Severity:** `High`
- **Primary Subsystem:** `Importing`
- **Affected Subsystems:** `Importing`, `CSV Handling`, `Apple Shortcuts`
- **Target Module:** `CurioCore`
- **File:** `Packages/CurioCore/Sources/CurioCore/Store/CurioVaultSessionStore.swift` (Lines `1040-1092`)
- **Symbol:** `public func upsertSpreadsheetData(_ data: Data, into collectionID: UUID, addNewColumns: Bool, freeTierCapPerCollection: Int?, scheduleSync: Bool) throws -> SpreadsheetUpsertPlan`

#### Root Cause

`CurioVaultSessionStore.upsertSpreadsheetData` (lines 1040-1092) has three transactional and state-hydration defects: (1) lines 1071-1073 commit each `newField` in `plan.createdFields` via separate `saveField` SQLite transactions and mutate `fieldsByCollection` prior to `database.bulkUpsertDocuments` (line 1077), with no rollback if `bulkUpsertDocuments` throws; (2) lines 1083-1086 (and `applyClipboardBatchQuickRecipe` at lines 2398-2401) run `applyIncrementalDocumentUpsertInMemory` in a single pass without pre-populating `documentsByID` for newly inserted batch siblings, causing `applyIncrementalDocumentUpsertInMemory` (lines 507, 513) to discard valid intra-batch `.documentRef` / `.documentRefs` links that exist in SQLite; (3) line 1084 passes `Set(d.values.keys)` to `syncCoordinator.recordLocalFieldEdits` for `updatedDocuments`, stamping untouched pre-existing fields with new HLC timestamps.

#### Reproduction Scenario

1. Schema leak on rollback: Sync a CSV with 5 new columns into a collection when `database.bulkUpsertDocuments` throws (e.g. locked-record ciphertext guard or disk full). Lines 1071-1073 already committed the 5 new `FieldDefinition`s in separate SQLite transactions, leaving orphan columns permanently in the collection schema.
2. Dropped in-memory links: Sync a CSV into a self-referencing collection where Row 1 updates an existing document to reference a newly inserted Row 2 (or via `applyClipboardBatchQuickRecipe` at lines 2398-2401). `SQLiteDatabase.bulkUpsertDocuments` persists the link in `document_links`, but during the single-pass loop at lines 1083-1086, `documentsByID[row2.id]` is still `nil` when Row 1 runs through `applyIncrementalDocumentUpsertInMemory`, which strips `row2.id` from `documentsByID[row1.id]` and `incomingLinkSourcesByTargetDocID` until the database is reloaded.
3. Sync clobber: Sync a 2-column CSV (`Short ID, Price`) updating 100 existing 10-column documents; line 1084 stamps a fresh local HLC on all 10 populated fields of every updated document, overwriting concurrent edits to the other 8 fields on peer devices during sync.

#### Concrete Fix

```swift
// 1. Commit `plan.createdFields` and `combinedDocs` atomically in a single SQLite transaction
// (e.g. via `database.bulkUpsertArchive` or a combined transaction helper) before mutating `fieldsByCollection`:
var candidateFieldsByCol = fieldsByCollection
if !plan.createdFields.isEmpty {
    var colList = candidateFieldsByCol[col.id] ?? []
    colList.append(contentsOf: plan.createdFields)
    colList.sort { $0.sortOrder < $1.sortOrder }
    candidateFieldsByCol[col.id] = colList
}
let combinedDocs = plan.updatedDocuments + plan.insertedDocuments
try database.bulkUpsertFieldsAndDocuments(
    fields: plan.createdFields,
    documents: combinedDocs,
    fieldsByCollection: candidateFieldsByCol,
    lockedCollectionIDs: Set(collections.filter(\.isLocked).map(\.id))
)
fieldsByCollection = candidateFieldsByCol

// 2. Record sync HLC edits ONLY for fields actually changed compared to pre-import `documentsByID`,
// and perform a two-pass in-memory hydration so forward intra-batch `.documentRef` / `.documentRefs` links are preserved:
let previousDocsByID = documentsByID
for d in combinedDocs where documentsByID[d.id] == nil {
    documentsByID[d.id] = d
}
let colFields = fieldsByCollection[col.id] ?? []
for d in combinedDocs {
    let changedFieldIDs: Set<UUID>
    if let prev = previousDocsByID[d.id] {
        let allKeys = Set(prev.values.keys).union(d.values.keys)
        changedFieldIDs = Set(allKeys.filter { prev.values[$0] != d.values[$0] })
    } else {
        changedFieldIDs = Set(d.values.keys)
    }
    if !changedFieldIDs.isEmpty {
        syncCoordinator.recordLocalFieldEdits(docID: d.id, editedFieldIDs: changedFieldIDs)
    }
    _ = applyIncrementalDocumentUpsertInMemory(d, collectionFields: colFields)
}
```

### CURIO-044: Cross-collection Short ID collisions silently desynchronize in-memory DocumentRecord.shortID from SQLite and emit 8-char IDs

- **Status:** `RESOLVED` in `v2.9.2` (Build `39`) — Regression-verified in `Audit*BugTests.swift` (`CurioCoreTests` & `CurioTests`)
- **Severity:** `High`
- **Primary Subsystem:** `Importing`
- **Affected Subsystems:** `Importing`, `CSV Handling`, `API`, `Apple Shortcuts`
- **Target Module:** `CurioCore`
- **File:** `Packages/CurioCore/Sources/CurioCore/Database/SQLiteDatabase.swift` (Lines `1256-1300`)
- **Symbol:** `private func upsertDocumentLocked(_ document: DocumentRecord, collectionFields: [FieldDefinition], collectionIsLocked: Bool) throws`

#### Root Cause

SQLite enforces a workspace-global unique index `idx_documents_short_id ON documents(short_id)` (`SQLiteDatabase.swift:485`), whereas `SpreadsheetBridgeCodec.planSpreadsheetUpsert` (`SpreadsheetBridgeCodec.swift:563-565`) checks `docsByShortID` only within the target collection's `existingDocuments`. When a cross-collection `Short ID` collision reaches `SQLiteDatabase.upsertDocumentLocked` (lines 1256-1300), the retry loop silently mutates `effectiveShortID` in SQLite (falling back at `attempt == 10`, line 1297, to an 8-character hex prefix that violates the 6-character Short ID invariant) without propagating `effectiveShortID` back to `CurioVaultSessionStore`, desynchronizing in-memory `documentsByID` from SQLite.

#### Reproduction Scenario

1. Collection A contains a document with Short ID `AB12CD`.
2. User imports or syncs a CSV into Collection B containing a row with `Short ID = AB12CD`.
3. `SpreadsheetBridgeCodec.planSpreadsheetUpsert` (`SpreadsheetBridgeCodec.swift:563-565`) only indexes `existingDocuments` from Collection B, sees no collision for `AB12CD`, and emits a new `DocumentRecord` for Collection B with `shortID = "AB12CD"`.
4. `SQLiteDatabase.upsertDocumentLocked` hits the global `UNIQUE INDEX idx_documents_short_id ON documents(short_id)` (`SQLiteDatabase.swift:485`), silently rewrites the SQLite row's `short_id` to a random ID (or an 8-char UUID prefix on attempt 10, line 1297), and returns `Void`.
5. `CurioVaultSessionStore.upsertSpreadsheetData` (line 1085) inserts the un-mutated `DocumentRecord` (`shortID == "AB12CD"`) into `documentsByID`, leaving two documents in memory sharing `AB12CD` while SQLite holds a different `short_id`—breaking `curio://open?id=`, Shortcuts `Get Document by ID`, and subsequent CSV syncs until the app restarts.

#### Concrete Fix

```swift
// 1. In `SpreadsheetBridgeCodec.planSpreadsheetUpsert` (`SpreadsheetBridgeCodec.swift:563-565`),
// seed `docsByShortID` with ALL workspace Short IDs from `context.documentsByID.values` for collision checks,
// while restricting in-collection upsert matching to `existingDocuments`:
var reservedShortIDs = Set(context.documentsByID.values.map { $0.shortID.uppercased() })
for doc in existingDocuments {
    reservedShortIDs.insert(doc.shortID.uppercased())
}
// When assigning a `fresh` document's `shortID` (lines 669-671):
while reservedShortIDs.contains(fresh.shortID.uppercased()) {
    fresh.shortID = DocumentRecord.generateRandomShortID()
}
reservedShortIDs.insert(fresh.shortID.uppercased())

// 2. In `SQLiteDatabase.upsertDocumentLocked` (`SQLiteDatabase.swift:1256-1300`), always generate valid
// 6-character Crockford/alphanumeric Short IDs (never an 8-char UUID hex prefix) and return the final
// `effectiveShortID` from `upsertDocument` / `bulkUpsertDocuments` so `CurioVaultSessionStore` updates `d.shortID` in `documentsByID`:
@discardableResult
private func upsertDocumentLocked(
    _ document: DocumentRecord,
    collectionFields: [FieldDefinition],
    collectionIsLocked: Bool
) throws -> String {
    // ...
    var effectiveShortID = document.shortID
    for attempt in 0..<24 {
        do {
            // INSERT ...
            break
        } catch {
            guard error.localizedDescription.contains("documents.short_id"), attempt < 23 else {
                throw error
            }
            effectiveShortID = DocumentRecord.generateRandomShortID()
        }
    }
    // ...
    return effectiveShortID
}
```

### CURIO-045: Spreadsheet upsert unconditionally overwrites unchanged .address cells, wiping stored GPS coordinates, place labels, and map overrides

- **Status:** `RESOLVED` in `v2.9.2` (Build `39`) — Regression-verified in `Audit*BugTests.swift` (`CurioCoreTests` & `CurioTests`)
- **Severity:** `High`
- **Primary Subsystem:** `CSV Handling`
- **Affected Subsystems:** `CSV Handling`, `Importing`, `Exporting`, `Apple Shortcuts`
- **Target Module:** `CurioCore`
- **File:** `Packages/CurioCore/Sources/CurioCore/Codecs/SpreadsheetBridgeCodec.swift` (Lines `628-648`)
- **Symbol:** `public static func planSpreadsheetUpsert(data: Data, into collection: CollectionSchema, existingFields: [FieldDefinition], existingDocuments: [DocumentRecord], context: FormulaEvaluationContext, addNewColumns: Bool = true) throws -> SpreadsheetUpsertPlan`

#### Root Cause

SpreadsheetBridgeCodec.formattedCellString (line 343) exports `.address(AddressFieldValue)` via `FieldValue.stringValue` -> `AddressFieldValue.singleLineSummary` (`"Label · Street Address"`), which omits geocoded `latitude`, `longitude`, and `mapDisplayOverride`. During `planSpreadsheetUpsert` (line 646), unlike `.image` fields (lines 636-640, which preserve the existing `MediaReference` when `rawText == existingRef.originalFilename`), `.address` fields unconditionally overwrite `existing.values[field.id]` with `resolveIncomingFieldValue(rawText, ...)` -> `AddressFieldValue.parse(from: rawText)` (FieldValue.swift:536-560). Because `AddressFieldValue.parse` does not split `"Label · Address"` and has no access to the existing `AddressFieldValue`, even an untouched Copy Table -> Paste Rows round-trip sets `latitude = nil`, `longitude = nil`, `label = nil`, and `mapDisplayOverride = nil` on every matched record (removing all offline map pins) and permanently bakes `"Label · "` into `address`.

#### Reproduction Scenario

1. In a Places collection, create a document with an Address / Map field having label `"Apple Park"`, address `"One Apple Park Way, Cupertino, CA"`, geocoded coordinates `(37.3349, -122.0090)`, and `mapDisplayOverride = .large`.
2. Press Shift-Command-C (Copy Table), edit a completely unrelated field (e.g. Rating) in Numbers/Excel without touching the Address column, and press Option-Command-V (Paste Spreadsheet Rows).
3. Inspect the document: `latitude`, `longitude`, `label`, and `mapDisplayOverride` are all `nil` (map pin is gone in Offline Mode), and `address` has been mutated to `"Apple Park · One Apple Park Way, Cupertino, CA"`.

#### Concrete Fix

```swift
// Inside planSpreadsheetUpsert's `if var existing = matchedDoc` loop (SpreadsheetBridgeCodec.swift:629-648):
if field.kind == .address,
   case .address(let existingAddr) = existing.values[field.id],
   !rawText.isEmpty {
    let unescapedAddr = FieldValue.stripFormulaEscapePrefix(rawText)
    if unescapedAddr == existingAddr.singleLineSummary || unescapedAddr == existingAddr.displayAddressBody {
        continue
    }
}
if field.kind == .group,
   field.configuration.groupItemKind == .address,
   case .group(let existingItems) = existing.values[field.id],
   !rawText.isEmpty {
    let currentFormatted = FieldValue.group(existingItems).formatted(for: field)
    if FieldValue.stripFormulaEscapePrefix(rawText) == currentFormatted {
        continue
    }
}

// Additionally in AddressFieldValue.parse(from:) (FieldValue.swift:536-560), split `"Label · Address"` when present:
if let midDotRange = trimmed.range(of: " · ") {
    let candidateLabel = String(trimmed[..<midDotRange.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
    let candidateBody = String(trimmed[midDotRange.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
    if !candidateLabel.isEmpty && !candidateBody.isEmpty {
        var parsedBody = Self.parse(from: candidateBody)
        if parsedBody.label == nil { parsedBody.label = candidateLabel }
        return parsedBody
    }
}
```

### CURIO-046: Formula-injection neutralization bypass (+inf/-nan/+0x floats, fullwidth triggers, CRLF) and incomplete stripFormulaEscapePrefix corrupting '= cells, headers, and links

- **Status:** `RESOLVED` in `v2.9.2` (Build `39`) — Regression-verified in `Audit*BugTests.swift` (`CurioCoreTests` & `CurioTests`)
- **Severity:** `High`
- **Primary Subsystem:** `CSV Handling`
- **Affected Subsystems:** `CSV Handling`, `Importing`, `Exporting`, `Apple Shortcuts`
- **Target Module:** `CurioCore`
- **File:** `Packages/CurioCore/Sources/CurioCore/Codecs/CSVAndJSONCodec.swift` (Lines `45-63`)
- **Symbol:** `public static func neutralizeFormulaInjection(_ cell: String) -> String`

#### Root Cause

Two asymmetric defects exist between CSV/TSV formula neutralization and import unescaping:
1. Export bypass in `CSVAndJSONCodec.neutralizeFormulaInjection` (lines 47-61): Line 59 exempts `+`/`-` prefixes whenever `Double(candidate) != nil`. In Swift stdlib, `Double("+inf")`, `Double("-infinity")`, `Double("+nan")`, `Double("-nan(0x1)")`, and C99 hex floats `Double("+0x1p4")` all return non-nil, allowing `+INF` / `-NAN` formula-like tokens to bypass `'` prefixing. Line 47 blocks fullwidth `"＝"` (U+FF1D) but misses fullwidth `"＋"` (U+FF0B), `"－"` (U+FF0D), and `"＠"` (U+FF20). Line 48 checks `rawFirst == "\r"`, which evaluates to `false` in Swift when a cell starts with `"\r\n"` because `Character("\r\n")` is a single extended grapheme cluster unequal to `Character("\r")`.
2. Import corruption in `FieldValue.stripFormulaEscapePrefix` (FieldValue.swift:1287-1292) and `SpreadsheetBridgeCodec` (lines 506, 624, 799-821): `stripFormulaEscapePrefix` only strips `'` before `"+"`, `"-"`, `"@"`, omitting `"'="`, `"'＝"`, `"'＋"`, `"'－"`, `"'＠"`, `"'\t"`, `"'\r"`, `"'\n"`, and `'` followed by whitespace/BOM + a trigger (`"' =1+1"`). Moreover, column headers in `planSpreadsheetUpsert` (line 506) / `importCSVAsNewCollection` (line 263) and link tokens in `resolveTargetDocumentID` (line 800) never call `stripFormulaEscapePrefix`, causing fields named `@Handle` or `+EV` to duplicate as `'@Handle`, titles starting with `=` to fail title-based upsert and retain a permanent `'`, and `.documentReference`/`.documents` links to records titled `@alice` or `+1 Tier` to fail resolution and wipe to `.empty`.

#### Reproduction Scenario

1. Create Collection A ('Handles') with a document titled `@alice`, and Collection B ('Posts') with field `@Author` (`.documentReference` -> Handles) pointing to `@alice` and a Text/Code field containing `=SUM(A1)`.
2. Copy Table (Shift-Command-C) on Collection B and immediately Paste Spreadsheet Rows (Option-Command-V).
3. Observe three corruptions: (a) a brand-new duplicate column literally named `'@Author` is created because header `'@Author` was not unescaped; (b) if synced against `@Author`, `resolveTargetDocumentID("'@alice")` returns `nil` and wipes the link; (c) the text field value permanently becomes `"'=SUM(A1)"` with a leading apostrophe.

#### Concrete Fix

```swift
// 1. In CSVAndJSONCodec.swift (lines 45-63):
public static let formulaTriggerScalars: Set<UnicodeScalar> = [
    "=", "+", "-", "@", "\t", "\r", "\n",
    "\u{FF1D}", "\u{FF0B}", "\u{FF0D}", "\u{FF20}"
]

private static func isPlainDecimalNumberLiteral(_ s: String) -> Bool {
    let bytes = Array(s.utf8)
    guard !bytes.isEmpty else { return false }
    var idx = 0
    if bytes[idx] == UInt8(ascii: "+") || bytes[idx] == UInt8(ascii: "-") { idx += 1 }
    guard idx < bytes.count else { return false }
    var sawDigit = false
    var sawDot = false
    while idx < bytes.count {
        let b = bytes[idx]
        if b >= UInt8(ascii: "0") && b <= UInt8(ascii: "9") {
            sawDigit = true
            idx += 1
        } else if b == UInt8(ascii: ".") && !sawDot {
            sawDot = true
            idx += 1
        } else {
            break
        }
    }
    guard sawDigit else { return false }
    if idx < bytes.count && (bytes[idx] == UInt8(ascii: "e") || bytes[idx] == UInt8(ascii: "E")) {
        idx += 1
        if idx < bytes.count && (bytes[idx] == UInt8(ascii: "+") || bytes[idx] == UInt8(ascii: "-")) { idx += 1 }
        var sawExpDigit = false
        while idx < bytes.count, bytes[idx] >= UInt8(ascii: "0"), bytes[idx] <= UInt8(ascii: "9") {
            sawExpDigit = true
            idx += 1
        }
        guard sawExpDigit else { return false }
    }
    return idx == bytes.count && (Double(s)?.isFinite == true)
}

public static func neutralizeFormulaInjection(_ cell: String) -> String {
    guard let firstScalar = cell.unicodeScalars.first else { return cell }
    if firstScalar == "\t" || firstScalar == "\r" || firstScalar == "\n" {
        return "'" + cell
    }
    let strippedScalars = cell.unicodeScalars.drop { sc in
        CharacterSet.whitespacesAndNewlines.contains(sc) || sc == "\u{FEFF}"
    }
    guard let firstNonWS = strippedScalars.first, formulaTriggerScalars.contains(firstNonWS) else {
        return cell
    }
    let candidate = String(String.UnicodeScalarView(strippedScalars))
    if (firstNonWS == "-" || firstNonWS == "+"), isPlainDecimalNumberLiteral(candidate) {
        return cell
    }
    return "'" + cell
}

// 2. In FieldValue.stripFormulaEscapePrefix (FieldValue.swift:1287-1292), strip `'` whenever the remainder begins (directly or after whitespace/BOM) with any scalar in CSVAndJSONCodec.formulaTriggerScalars, and apply `FieldValue.stripFormulaEscapePrefix` to headers in `importCSVAsNewCollection` / `planSpreadsheetUpsert` and to `token` in `SpreadsheetBridgeCodec.resolveTargetDocumentID`.
```

### CURIO-047: Locale-dependent and 4-decimal-capped .decimal / .currency CSV export causes 1,000x multiplication on round-trip in comma-decimal locales

- **Status:** `RESOLVED` in `v2.9.2` (Build `39`) — Regression-verified in `Audit*BugTests.swift` (`CurioCoreTests` & `CurioTests`)
- **Severity:** `High`
- **Primary Subsystem:** `CSV Handling`
- **Affected Subsystems:** `CSV Handling`, `Importing`, `Exporting`
- **Target Module:** `CurioCore`
- **File:** `Packages/CurioCore/Sources/CurioCore/Models/FieldValue.swift` (Lines `1125-1140`)
- **Symbol:** `public var stringValue: String`

#### Root Cause

Both `SpreadsheetBridgeCodec.formattedCellString` (SpreadsheetBridgeCodec.swift:343) and `CSVAndJSONCodec.exportCSV` (CSVAndJSONCodec.swift:134) serialize `.decimal` and `.currency` cells via `FieldValue.stringValue` (FieldValue.swift:1127-1140). In `stringValue`, `.decimal` formats whole numbers with C-locale `String(format: "%.2f", v)` (dot separator) but fractional numbers with `v.formatted(.number.precision(.fractionLength(0...4)))` using `Locale.current` (enabling thousands grouping and locale decimal commas, and rounding beyond 4 decimal places); `.currency` formats via `dec.formatted(.number.precision(.fractionLength(2...4)).grouping(.never))` using `Locale.current` without a currency symbol. Consequently:
1. In any comma-decimal locale (`de_DE`, `fr_FR`, `es_ES`, `it_IT`), a 3-fraction value like `.decimal(1.255)` or `.currency(12.345)` exports as `"1,255"` / `"12,345"` (no `€` symbol). On re-import or Paste Rows, `FieldValue.parseFlexibleNumberString` (lines 1364-1370) sees `fracPart.count == 3` and `working.contains("€") == false`, treats `,` as a thousands separator, and corrupts `1.255` into `1255.0` (1,000x inflation!).
2. In comma-decimal locales, whole numbers (`12.00`) and fractional numbers (`12,5`) emit mixed `.` and `,` decimal separators in the same CSV column.
3. Any `.decimal` or `.currency` precision beyond 4 decimal places (e.g. `0.00004521` or `37.3349285`) is rounded to 4 digits (`"0"` / `"37.3349"`), permanently destroying precision on spreadsheet round-trip.

#### Reproduction Scenario

1. Run Curio under a European locale (`de_DE` or `fr_FR`) and create a document with a Decimal field = `1.255` (or Currency field = `12.345`) and another Decimal field = `0.000045`.
2. Copy Table (Shift-Command-C) and immediately Paste Spreadsheet Rows (Option-Command-V) without editing anything.
3. `1.255` is overwritten with `1255.00`, `12.345` is overwritten with `12345.00`, and `0.000045` is overwritten with `0.00`.

#### Concrete Fix

```swift
// Export canonical POSIX base-10 numeric literals in SpreadsheetBridgeCodec.formattedCellString (lines 340-344) and CSVAndJSONCodec.exportCSV (lines 133-135):
case .decimal:
    if case .decimal(let d) = doc.values[field.id] {
        guard d.isFinite else { return "" }
        if let exact = FieldValue.exactDecimal(from: d) {
            return FieldValue.canonicalDecimalString(exact)
        }
        return String(d)
    }
    return (doc.values[field.id] ?? .empty).scrubbedForPlaintextExport.stringValue
case .currency:
    if case .currency(let dec) = doc.values[field.id] {
        return dec.isNaN ? "" : FieldValue.canonicalDecimalString(dec)
    }
    return (doc.values[field.id] ?? .empty).scrubbedForPlaintextExport.stringValue
```

### CURIO-048: parseFlexibleNumberString flips negative currency with leading symbol ("$-45.00", "USD -45.00") to positive, parses arbitrary text/dates as numbers, and admits NaN/Infinity

- **Status:** `RESOLVED` in `v2.9.2` (Build `39`) — Regression-verified in `Audit*BugTests.swift` (`CurioCoreTests` & `CurioTests`)
- **Severity:** `High`
- **Primary Subsystem:** `CSV Handling`
- **Affected Subsystems:** `CSV Handling`, `Importing`, `Apple Shortcuts`, `API`
- **Target Module:** `CurioCore`
- **File:** `Packages/CurioCore/Sources/CurioCore/Models/FieldValue.swift` (Lines `1294-1394`)
- **Symbol:** `public static func parseFlexibleNumberString(_ raw: String) -> String?`

#### Root Cause

Three defects in `FieldValue.parseFlexibleNumberString` and its `parseCSVCell` / `inferFieldKind` callers:
1. Sign loss (lines 1331-1335): ASCII `"-"` only sets `isNegative = true` if `working.hasPrefix("-") || working.hasSuffix("-")`. Common currency strings where the symbol or ISO code precedes the minus sign (e.g. `"$-45.00"`, `"$ -45.00"`, `"USD -45.00"`, `"€ -12,99"`, `"CA$-19.99"`) fail both checks; line 1335 strips `"-"` from `numericChars`, silently flipping negative amounts to positive `+45.00`.
2. Indiscriminate character stripping (line 1335): `working.filter { ($0 >= "0" && $0 <= "9") || $0 == "." || $0 == "," }` strips arbitrary words and internal hyphens instead of validating a single numeric token with currency/whitespace affixes. As a result, `"2026-05-01"` parses as `"20260501"`, `"Tier 1"` as `"1"`, and `"AES-256"` as `"256"`. Combined with `CSVAndJSONCodec.inferFieldKind` (CSVAndJSONCodec.swift:375-378), any column whose header contains `"value"`, `"price"`, `"cost"`, or `"amount"` (e.g. `"Header Value"`, `"Default Value"`, `"Price Tier"`) whose cells contain any digit passes `!parseCSVCell($0, as: .currency).isEmpty` and is converted to `.currency` (`"2026-01-15"` -> `$20,260,115.00`).
3. Non-finite floats (lines 1324, 1488 & CSVAndJSONCodec.swift:405): `Double("NaN")` and `Double("Inf")` succeed on line 1324, and `parseCSVCell` for `.decimal` (line 1488) omits `d.isFinite`, storing `.decimal(.nan)` for pandas/R `"NaN"` cells and breaking strict weak ordering in `CurioVaultSessionStore.compareDocuments` (line 2103).

#### Reproduction Scenario

1. Import a CSV with columns `Title,Amount,Default Value,Score` and row `Refund,"USD -45.00",2026-01-15,NaN`.
2. Observe that `Amount` imports as `+$45.00` (positive instead of `-$45.00`), `Default Value` is inferred as `.currency` and corrupted into `$20,260,115.00`, and `Score` is inferred as `.decimal` with `.decimal(Double.nan)` instead of `.empty`.

#### Concrete Fix

```swift
// In FieldValue.parseFlexibleNumberString (lines 1322-1393):
let asciiTrimmed = working.trimmingCharacters(in: .whitespacesAndNewlines)
if let fastVal = Double(asciiTrimmed), fastVal.isFinite {
    if isNegative && !asciiTrimmed.hasPrefix("-") {
        return "-" + asciiTrimmed.trimmingCharacters(in: CharacterSet(charactersIn: "+"))
    }
    return asciiTrimmed
}

// Reject strings containing letters other than a single leading/trailing 3-letter ISO currency code, or digits separated by internal hyphens/spaces:
var strippedAffixes = working
let currencyAffixPattern = #"^\s*(?:[A-Za-z]{3}\b|[\p{Sc}])\s*|\s*(?:\b[A-Za-z]{3}|[\p{Sc}])\s*$"#
if let rx = try? NSRegularExpression(pattern: currencyAffixPattern) {
    strippedAffixes = rx.stringByReplacingMatches(
        in: strippedAffixes,
        range: NSRange(strippedAffixes.startIndex..<strippedAffixes.endIndex, in: strippedAffixes),
        withTemplate: ""
    ).trimmingCharacters(in: .whitespacesAndNewlines)
}
if strippedAffixes.hasPrefix("-") || strippedAffixes.hasSuffix("-") {
    isNegative = true
    strippedAffixes = strippedAffixes.trimmingCharacters(in: CharacterSet(charactersIn: "-+ "))
} else if strippedAffixes.hasPrefix("+") {
    strippedAffixes = String(strippedAffixes.dropFirst()).trimmingCharacters(in: .whitespaces)
}
// Reject if any unexpected letters, internal signs, or ungrouped spaces remain:
guard !strippedAffixes.isEmpty,
      strippedAffixes.allSatisfy({ ($0 >= "0" && $0 <= "9") || $0 == "." || $0 == "," || $0 == " " || $0 == "'" }) else {
    return nil
}
let numericChars = strippedAffixes.filter { ($0 >= "0" && $0 <= "9") || $0 == "." || $0 == "," }
// ... keep dot/comma normalization, then at end:
guard !normalized.isEmpty, let finalDouble = Double(normalized), finalDouble.isFinite else { return nil }
return (isNegative && finalDouble != 0) ? ("-" + normalized) : normalized

// Also in FieldValue.parseCSVCell (.decimal, line 1488): require `d.isFinite`, and in CSVAndJSONCodec.inferFieldKind (line 405): require `Double($0)?.isFinite == true`.
```

### CURIO-049: Multi-document relationship (.documents) round-trip splits on commas and deletes links to records whose titles contain commas

- **Status:** `RESOLVED` in `v2.9.2` (Build `39`) — Regression-verified in `Audit*BugTests.swift` (`CurioCoreTests` & `CurioTests`)
- **Severity:** `High`
- **Primary Subsystem:** `CSV Handling`
- **Affected Subsystems:** `CSV Handling`, `Importing`, `Exporting`, `Apple Shortcuts`, `API`
- **Target Module:** `CurioCore`
- **File:** `Packages/CurioCore/Sources/CurioCore/Codecs/SpreadsheetBridgeCodec.swift` (Lines `758-766`)
- **Symbol:** `public static func resolveIncomingFieldValue(_ rawText: String, for field: FieldDefinition, in context: FormulaEvaluationContext) -> FieldValue`

#### Root Cause

`SpreadsheetBridgeCodec.formattedCellString` (line 309) and `CSVAndJSONCodec.exportCSV` (line 103) serialize `.documents` multi-link fields by joining linked document titles with `".joined(separator: "; ")"` (e.g. `"Herbert, Frank; Asimov, Isaac"` or a single linked record `"Paris, France"`). However, `resolveIncomingFieldValue` (lines 758-766) unconditionally splits `.documents` cells on both `;` AND `,` (`.split(whereSeparator: { $0 == ";" || $0 == "," })`). Whenever a linked target document's title contains a comma (`"Acme, Inc."`, `"Paris, France"`, `"Herbert, Frank"`), splitting on `,` breaks the title into non-existent fragments (`"Paris"` and `"France"`), `resolveTargetDocumentID` returns `nil` for both, and `planSpreadsheetUpsert` (line 646) overwrites the existing `.documents` relationship with `.empty` even when the user never touched that column.

#### Reproduction Scenario

1. Create a Places collection with a document titled `"Paris, France"`, and a Trips collection with a `.documents` multi-link field `Destinations` linking to `"Paris, France"`.
2. In Trips, Copy Table (Shift-Command-C) and immediately Paste Spreadsheet Rows (Option-Command-V).
3. `Destinations` is wiped to `.empty` because `"Paris, France"` was split on `,` into `"Paris"` and `"France"`.

#### Concrete Fix

```swift
case .documents:
    // 1. Try resolving the entire cell as a single target first (handles titles containing `;` or `,`):
    if let singleID = resolveTargetDocumentID(trimmed, targetCollectionID: field.configuration.targetCollectionID, in: context) {
        return .documentRefs([singleID])
    }
    // 2. Prefer Curio's canonical `;` export separator before falling back to `,`:
    let rawTokens: [String]
    if trimmed.contains(";") {
        rawTokens = trimmed.components(separatedBy: ";")
    } else {
        rawTokens = trimmed.components(separatedBy: ",")
    }
    let ids = rawTokens
        .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        .filter { !$0.isEmpty }
        .compactMap { resolveTargetDocumentID($0, targetCollectionID: field.configuration.targetCollectionID, in: context) }
    return ids.isEmpty ? .empty : .documentRefs(ids)
```

### CURIO-050: UTF-16 Excel exports, Windows-1252 characters (€), binary files, and European semicolon CSVs are corrupted by CSV/delimited decoders

- **Status:** `RESOLVED` in `v2.9.2` (Build `39`) — Regression-verified in `Audit*BugTests.swift` (`CurioCoreTests` & `CurioTests`)
- **Severity:** `High`
- **Primary Subsystem:** `CSV Handling`
- **Affected Subsystems:** `CSV Handling`, `Importing`, `Apple Shortcuts`
- **Target Module:** `CurioCore`
- **File:** `Packages/CurioCore/Sources/CurioCore/Codecs/CSVAndJSONCodec.swift` (Lines `152-163`)
- **Symbol:** `public static func parseCSVRows(_ data: Data) throws -> [[String]]`

#### Root Cause

Three closely related text-decoding and delimiter-routing bugs in `CSVAndJSONCodec` (lines 156, 231-240) and `SpreadsheetBridgeCodec.parseDelimitedRows` (SpreadsheetBridgeCodec.swift:88):
1. UTF-16 & binary file corruption: `String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1)` never checks UTF-16 LE (`FF FE`) or UTF-16 BE (`FE FF`) BOMs (Microsoft Excel's standard 'Unicode Text (*.txt)' / UTF-16 CSV/TSV export). Because ISO-8859-1 maps every byte `0x00...0xFF`, `.isoLatin1` never returns `nil`—making `CurioCodecError.invalidUTF8Encoding` dead unreachable code, corrupting UTF-16 files into NUL-interleaved strings (`"ÿþT\0i\0t\0l\0e\0"`) where every number/date fails parsing, and silently ingesting arbitrary binary files (such as renamed `.xlsx`/`.numbers` ZIP archives `PK\x03\x04`) as garbage rows.
2. Windows-1252 (`cp1252`) corruption: Legacy Windows Excel CSVs encode `€` (`0x80`), `–`/`—` (`0x96`/`0x97`), and curly quotes (`0x91`-`0x94`) in `0x80...0x9F`. Decoding via `.isoLatin1` instead of `.windowsCP1252` maps `0x80` (`€`) to C1 control scalar `U+0080`, corrupting text and breaking `working.contains("€")` in `FieldValue.parseFlexibleNumberString` (FieldValue.swift:1365).
3. Broken delimiter routing in `importCSVAsNewCollection` (lines 231-240): `importCSVAsNewCollection` only delegates to `SpreadsheetBridgeCodec.parseDelimitedRows` when `String(data: data, encoding: .utf8)` succeeds AND naive `rawText.split(whereSeparator: \.isNewline).first` has `\t > ,`. Consequently, all European semicolon-delimited CSVs (`Name;Price;Date`), non-UTF-8 TSVs, and TSVs with multiline quoted headers fall through to comma-only `parseCSVRows`, collapsing all columns into a single column (and `WebClipShareSheetUI.swift:536` likewise previews `.tsv` / `;`-CSVs as `1 column`).

#### Reproduction Scenario

1. Save a spreadsheet from Excel as either (a) UTF-16 'Unicode Text' (`FF FE` BOM) or (b) European semicolon-delimited CSV (`Title;Price\nEspresso;3,50 €`).
2. Choose File -> Import CSV… in Curio and select the file.
3. The UTF-16 file imports as garbled `ÿþ` headers with NUL bytes and empty numeric cells; the semicolon CSV collapses into a single column named `Title;Price`.

#### Concrete Fix

```swift
// Shared text decoder for both CSVAndJSONCodec and SpreadsheetBridgeCodec:
public static func decodeSpreadsheetText(_ data: Data) throws -> String {
    guard data.count <= maxImportBytes else {
        throw CurioCodecError.payloadTooLarge(maxImportBytes)
    }
    // Reject ZIP/XLSX/Numbers/PDF/PNG binary magic headers up front:
    if data.starts(with: [0x50, 0x4B, 0x03, 0x04]) || data.starts(with: [0x89, 0x50, 0x4E, 0x47]) || data.starts(with: [0x25, 0x50, 0x44, 0x46]) {
        throw CurioCodecError.invalidUTF8Encoding
    }
    var text: String?
    if data.starts(with: [0xFF, 0xFE]) {
        text = String(data: data.dropFirst(2), encoding: .utf16LittleEndian)
    } else if data.starts(with: [0xFE, 0xFF]) {
        text = String(data: data.dropFirst(2), encoding: .utf16BigEndian)
    } else if data.starts(with: [0xEF, 0xBB, 0xBF]) {
        text = String(data: data.dropFirst(3), encoding: .utf8)
    } else if let utf8 = String(data: data, encoding: .utf8) {
        text = utf8
    } else if !data.contains(0x00) {
        text = String(data: data, encoding: .windowsCP1252) ?? String(data: data, encoding: .isoLatin1)
    }
    guard var resolved = text, !resolved.utf8.contains(0x00) else {
        throw CurioCodecError.invalidUTF8Encoding
    }
    if resolved.hasPrefix("\u{FEFF}") { resolved.removeFirst() }
    return resolved
}

// And in CSVAndJSONCodec.importCSVAsNewCollection (lines 231-240) and WebClipShareSheetUI.swift (line 536):
// Unify on `let rows = try SpreadsheetBridgeCodec.parseDelimitedRows(data)` so CSV (`,`), TSV (`\t`), and European `;`-CSV work identically.
```

### CURIO-051: Two-digit year CSV dates ("5/1/26") parse as 0026 AD (2,000 years ago) and UTC ISO timestamps shift calendar days across timezones

- **Status:** `RESOLVED` in `v2.9.2` (Build `39`) — Regression-verified in `Audit*BugTests.swift` (`CurioCoreTests` & `CurioTests`)
- **Severity:** `High`
- **Primary Subsystem:** `CSV Handling`
- **Affected Subsystems:** `CSV Handling`, `Importing`, `Exporting`, `Apple Shortcuts`
- **Target Module:** `CurioCore`
- **File:** `Packages/CurioCore/Sources/CurioCore/Models/FieldValue.swift` (Lines `1455-1564`)
- **Symbol:** `private static func parseCachedCSVDate(_ raw: String) -> Date?`

#### Root Cause

Two date defects in `FieldValue.swift` (lines 1455-1459 and 1534-1564):
1. 1st-Century AD year corruption: `csvDateFormatters` uses 4-digit year ICU patterns `"MM/dd/yyyy"` and `"dd/MM/yyyy"` under `en_US_POSIX`. When given Excel's default short-year CSV export format (e.g. `"5/1/26"` or `"05/01/26"`), ICU `yyyy` parses `"26"` literally as year 26 CE (`0026-05-01`) rather than `2026-05-01`, corrupting `DAYS_SINCE()`, `NEXT_RENEWAL()`, sorting, and charts by ~730,000 days.
2. Timezone day-shift asymmetry: `csvISOFormatter` and `SpreadsheetBridgeCodec.encodeJSONRecordsData` (SpreadsheetBridgeCodec.swift:359, 454) use UTC (`GMT`), whereas `csvDateFormatters` / `formatISODateOnly` use `TimeZone.current`. Importing a UTC midnight ISO date (`"2026-05-01T00:00:00Z"`) in any Americas timezone (`UTC-4` to `UTC-10`) and exporting to CSV/TSV via `formatISODateOnly` shifts the calendar date back by one full day to `"2026-04-30"`.

#### Reproduction Scenario

1. Create a collection with a Date field `Renewal Date`.
2. Sync or paste a CSV row from Excel containing `5/1/26` (or `2026-05-01T00:00:00Z` while in `America/Los_Angeles` timezone) and export back to CSV.
3. `5/1/26` becomes `0026-05-01`, and `2026-05-01T00:00:00Z` shifts backward to `2026-04-30`.

#### Concrete Fix

```swift
private static let csvTwoDigitYearDateFormatters: [DateFormatter] = {
    let formats = ["M/d/yy", "d/M/yy", "yy-MM-dd"]
    let posix = Locale(identifier: "en_US_POSIX")
    return formats.map { fmt in
        let df = DateFormatter()
        df.locale = posix
        df.timeZone = TimeZone.current
        df.twoDigitStartDate = Date(timeIntervalSince1970: 0) // 1970..2069 window
        df.dateFormat = fmt
        return df
    }
}()

private static func parseCachedCSVDate(_ raw: String) -> Date? {
    let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty, trimmed.count <= 64 else { return nil }
    csvDateLock.lock()
    defer { csvDateLock.unlock() }
    // If ISO string carries midnight UTC `T00:00:00Z`, preserve calendar YYYY-MM-DD in local calendar:
    if trimmed.count >= 10,
       (trimmed.hasSuffix("T00:00:00Z") || trimmed.hasSuffix("T00:00:00.000Z")),
       let localDay = csvDateFormatters[0].date(from: String(trimmed.prefix(10))) {
        return localDay
    }
    if let d = csvISOFractionalFormatter.date(from: trimmed) { return d }
    if let d = csvISOFormatter.date(from: trimmed) { return d }
    // Route 2-digit year slash/dash dates before 4-digit `yyyy` formatters so `5/1/26` -> `2026-05-01` rather than `0026-05-01`:
    if let lastSep = trimmed.lastIndex(where: { $0 == "/" || $0 == "-" }),
       trimmed[trimmed.index(after: lastSep)...].count == 2 {
        for df in csvTwoDigitYearDateFormatters {
            if let d = df.date(from: trimmed) { return d }
        }
    }
    for df in csvDateFormatters {
        if let d = df.date(from: trimmed) { return d }
    }
    return nil
}
```

### CURIO-052: parseKeyValueAssignments, stringifyJSONValue, and parseKeyValueOrDelimitedClipboard Corrupt 'Key: URL?a=b' Lines, Single-Document JSON Array Envelopes, and Nested JSON Objects (NextSTEP Plists)

- **Status:** `RESOLVED` in `v2.9.2` (Build `39`) — Regression-verified in `Audit*BugTests.swift` (`CurioCoreTests` & `CurioTests`)
- **Severity:** `High`
- **Primary Subsystem:** `CSV Handling`
- **Affected Subsystems:** `CSV Handling`, `Importing`, `Exporting`, `Apple Shortcuts`, `API`
- **Target Module:** `CurioCore`
- **File:** `Packages/CurioCore/Sources/CurioCore/Codecs/SpreadsheetBridgeCodec.swift` (Lines `694-740`)
- **Symbol:** `SpreadsheetBridgeCodec.parseKeyValueAssignments(_:) / stringifyJSONValue(_:) / QuickRecipeEngine.parseKeyValueOrDelimitedClipboard(_:targetFields:)`

#### Root Cause

Four cross-boundary failures in `SpreadsheetBridgeCodec.parseKeyValueAssignments` and `stringifyJSONValue` (used by `CurioAddDocumentIntent`, `CurioUpdateDocumentIntent`, `CurioOpenDocumentFormIntent`, and `shortcutsUpdateDocumentWithDictionaryJSON`):
1. `=` precedence hijacks `Key: Value` lines containing `=` (line 713, and identical bug in `QuickRecipeEngine.parseKeyValueOrDelimitedClipboard` at CurioShortcutsBridge.swift:845): On `"Website: https://youtube.com/watch?v=abc"`, `line.range(of: "=")` matches `?v=` before `else if let colonRange = line.range(of: ":")`, producing key `"Website: https://youtube.com/watch?v"` and silently dropping the field.
2. Missing semicolon support: Despite the doc comment (line 692) specifying `"newline/semicolon-separated Key = Value / Key: Value pairs"`, line 709 only splits on `CharacterSet.newlines`, corrupting single-line `"Amount = 12.99; Duration = Month"` Siri/Shortcuts inputs.
3. Incompatible JSON envelope from `CurioGetDocumentValueIntent` / `CurioDocumentEntity.fieldsJSON` (CurioAppIntents.swift:260, 800): Both return `encodeJSONRecordsData(...)`—a top-level JSON Array `[{"uuid": ..., "fields": {...}}]`. Passing that JSON into `parseKeyValueAssignments` fails `trimmed.hasPrefix("{")` and falls into naive `:` splitting with quoted keys (updating 0 fields), while passing it into `shortcutsUpdateDocumentWithDictionaryJSON` (CurioVaultSessionShortcutsExtensions.swift:847) throws `invalidDictionaryPayload`; even unwrapping `[0]` fails because neither unwraps the nested `"fields"` dictionary.
4. `stringifyJSONValue` (lines 726-740) joins JSON arrays with `", "` (line 737), causing `.group` fields (which only split on `"•"` or `";"` at lines 779-785) to collapse `["Step 1", "Step 2"]` into 1 item; and JSON dictionary values (like `.address` `{"address": ..., "latitude": ...}` or `.documentReference` `{"shortID": ...}`) fall through to `"\(value)"` (line 739), writing raw Objective-C `NSDictionary` plist debug descriptions into the document.
5. Identical `=`-before-`:` URL splitting bug in `QuickRecipeEngine.parseKeyValueOrDelimitedClipboard` (`Packages/CurioCore/Sources/CurioCore/Automation/CurioShortcutsBridge.swift:844-865`): clipboard `Key: Value` imports such as `Website: https://www.youtube.com/watch?v=abc123` match `line.range(of: "=")` first, producing key `"Website: https://www.youtube.com/watch?v"` and dropping the imported field.

#### Reproduction Scenario

1. Run Curio's 'Add Document' Shortcut with Additional Fields set to `Website: https://example.com/item?id=42` -> `Website` field is silently blank.
2. Run 'Get Field Text or Document JSON' (blank Field Name) on a document and pass its output into 'Update Document Fields' or 'Update Values with Dictionary' on another document -> 'Update Values with Dictionary' throws `invalidDictionaryPayload`, and 'Update Document Fields' updates 0 fields.

#### Concrete Fix

```swift
public static func parseKeyValueAssignments(_ rawInput: String) -> [String: String] {
    let trimmed = rawInput.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else { return [:] }

    if (trimmed.hasPrefix("{") || trimmed.hasPrefix("[")),
       let data = trimmed.data(using: .utf8),
       let parsed = try? JSONSerialization.jsonObject(with: data) {
        let dict: [String: Any]?
        if let d = parsed as? [String: Any] {
            dict = (d["fields"] as? [String: Any]) != nil && d["uuid"] != nil ? (d["fields"] as? [String: Any]) : d
        } else if let arr = parsed as? [[String: Any]], let first = arr.first {
            dict = (first["fields"] as? [String: Any]) ?? first
        } else {
            dict = nil
        }
        if let dict {
            var out: [String: String] = [:]
            for (k, v) in dict { out[k] = stringifyJSONValue(v) }
            return out
        }
    }

    var result: [String: String] = [:]
    let lines = trimmed.components(separatedBy: .newlines)
    let segments: [String] = lines.count == 1 && trimmed.contains(";")
        ? trimmed.components(separatedBy: ";")
        : lines
    for rawSeg in segments {
        let line = rawSeg.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !line.isEmpty else { continue }
        let eqIdx = line.firstIndex(of: "=")
        let colonIdx: String.Index? = {
            guard let c = line.firstIndex(of: ":") else { return nil }
            let after = line[line.index(after: c)...]
            return after.hasPrefix("//") ? nil : c
        }()
        let splitIdx: String.Index?
        if let e = eqIdx, let c = colonIdx { splitIdx = min(e, c) }
        else { splitIdx = eqIdx ?? colonIdx }
        if let idx = splitIdx {
            let k = String(line[..<idx]).trimmingCharacters(in: .whitespaces)
            let v = String(line[line.index(after: idx)...]).trimmingCharacters(in: .whitespaces)
            if !k.isEmpty { result[k] = v }
        }
    }
    return result
}

public static func stringifyJSONValue(_ value: Any) -> String {
    if value is NSNull { return "" }
    if let s = value as? String { return s }
    if let b = value as? Bool { return b ? "true" : "false" }
    if let n = value as? NSNumber {
        if CFGetTypeID(n) == CFBooleanGetTypeID() { return n.boolValue ? "true" : "false" }
        return n.stringValue
    }
    if let dict = value as? [String: Any] {
        if let sid = dict["shortID"] as? String, !sid.isEmpty { return sid }
        if let addr = dict["address"] as? String {
            var formatted = addr
            if let label = dict["label"] as? String, !label.isEmpty { formatted = "\(label) · \(formatted)" }
            if let lat = (dict["latitude"] as? NSNumber)?.doubleValue,
               let lon = (dict["longitude"] as? NSNumber)?.doubleValue {
                formatted += String(format: " (%.5f, %.5f)", lat, lon)
            }
            return formatted
        }
        if let data = try? JSONSerialization.data(withJSONObject: dict), let s = String(data: data, encoding: .utf8) {
            return s
        }
    }
    if let arr = value as? [Any] {
        return arr.map { stringifyJSONValue($0) }.filter { !$0.isEmpty }.joined(separator: "; ")
    }
    return "\(value)"
}

// Also apply the exact same `min(eqIdx, colonIdx)` (ignoring `://`) delimiter precedence in `QuickRecipeEngine.parseKeyValueOrDelimitedClipboard` (`CurioShortcutsBridge.swift:844-865`) and accept `[{"fields": {...}}]` / `{"fields": {...}}` in `shortcutsUpdateDocumentWithDictionaryJSON` (`CurioVaultSessionShortcutsExtensions.swift:847`).
```

---

## 5.3 Medium Severity Findings (24)

### CURIO-053: Missing HTTP Status Validation, Zero 429/503 Backoff, and Misleading providerDisabled Error Masking Across CatalogService

- **Status:** `RESOLVED` in `v2.9.2` (Build `39`) — Regression-verified in `AuditWave2And3BugTests.swift` & live platform targets
- **Severity:** `Medium`
- **Primary Subsystem:** `API`
- **Affected Subsystems:** `API`, `Importing`, `Apple Shortcuts`
- **Target Module:** `CurioCore`
- **File:** `Packages/CurioCore/Sources/CurioCore/Catalog/CatalogService.swift` (Lines `80-170`)
- **Symbol:** `public func search(query:category:customConfig:)`

#### Root Cause

All 10 search methods in `CatalogService` (`lines 356, 404, 578, 595, 646, 693, 750, 791, 828, 874`) discard the `HTTPURLResponse` returned by `NetworkBoundaryGuard.secureFetch` (`let (data, _) = ...`), performing zero HTTP status validation, zero `429`/`503` `Retry-After` backoff, and passing raw HTML gateway error bodies into `JSONSerialization`. In addition, `CatalogService.search` (`lines 82-140`) suppresses errors from configured Pro providers with `try?` and throws `CurioSecurityError.providerDisabled` naming a fallback provider whenever fallback providers are toggled off.

#### Reproduction Scenario

1. Save an invalid or expired Google Books, TMDB, or Discogs API key in Settings -> Catalog API Keys, and disable free fallback providers (OpenLibrary / Apple Books / IMDb / MusicBrainz) in Outbound Network Activity so only the specialist provider is used.
2. Run Auto-Fill in the Document Editor or via the `Catalog Auto-Fill` AppIntent.
3. `searchGoogleBooks` / `searchTMDB` / `searchDiscogs` ignores the `401` / `429` `HTTPURLResponse` (`let (data, _) = ...`), returns `[]` (or throws a JSON error swallowed by `try?`), and falls through to lines 90, 111, or 137—displaying `"OpenLibrary is disabled in Privacy & Security"` even though Google Books was enabled and actually returned HTTP 401/429.
4. Similarly, rapid MusicBrainz lookups hit MusicBrainz's strict 1-req/sec HTTP `503` throttle and either silently return `[]` or fail with `"The data couldn't be read because it isn't in the correct format"` when an HTML 502/503 body is passed directly to `JSONSerialization.jsonObject`.

#### Concrete Fix

Add a shared HTTP status & retry helper in `CatalogService` that inspects `HTTPURLResponse.statusCode`, honors `Retry-After` (with bounded jittered backoff on `429` / `503`), surfaces `401`/`403`/`429` errors explicitly for configured API-key providers instead of swallowing them with `try?`, and returns `[]` (or the actual upstream error) rather than throwing a false `providerDisabled` error for unrelated fallback providers:

```swift
private func fetchCatalogJSONData(
    request: URLRequest,
    providerName: String,
    maxRetries: Int = 1
) async throws -> Data {
    var attempt = 0
    while true {
        let (data, http) = try await NetworkBoundaryGuard.secureFetch(request: request, policy: policy)
        if (200..<300).contains(http.statusCode) {
            return data
        }
        if (http.statusCode == 429 || http.statusCode == 503), attempt < maxRetries {
            attempt += 1
            let retryHeader = http.value(forHTTPHeaderField: "Retry-After").flatMap(Double.init) ?? 1.2
            let boundedDelay = min(max(retryHeader, 0.5), 4.0)
            try await Task.sleep(nanoseconds: UInt64(boundedDelay * 1_000_000_000))
            continue
        }
        if http.statusCode == 401 || http.statusCode == 403 {
            throw NSError(
                domain: "CurioCatalog",
                code: http.statusCode,
                userInfo: [NSLocalizedDescriptionKey: "\(providerName) rejected the configured API key (HTTP \(http.statusCode))."]
            )
        }
        if http.statusCode == 429 {
            throw NSError(
                domain: "CurioCatalog",
                code: 429,
                userInfo: [NSLocalizedDescriptionKey: "\(providerName) rate limit reached (HTTP 429). Try again shortly."]
            )
        }
        throw NSError(
            domain: "CurioCatalog",
            code: http.statusCode,
            userInfo: [NSLocalizedDescriptionKey: "\(providerName) returned HTTP \(http.statusCode)."]
        )
    }
}
```
In `CatalogService.search`, track `var attemptedEnabledProvider = false` when a configured Pro provider (`Google Books`, `TMDB`, `Discogs`) runs so that if fallback providers are disabled in Privacy & Security, an empty 200 result returns `[]` and an auth/rate error rethrows that provider's error instead of `CurioSecurityError.providerDisabled("OpenLibrary" / "IMDb" / "MusicBrainz")`.

### CURIO-054: Unescaped Query and Path Delimiters in Custom REST Catalog Templates and Brandfetch Search URLs

- **Status:** `RESOLVED` in `v2.9.2` (Build `39`) — Regression-verified in `AuditWave2And3BugTests.swift` & live platform targets
- **Severity:** `Medium`
- **Primary Subsystem:** `API`
- **Affected Subsystems:** `API`, `Importing`, `Apple Shortcuts`
- **Target Module:** `CurioCore`
- **File:** `Packages/CurioCore/Sources/CurioCore/Catalog/CatalogService.swift` (Lines `863-875`)
- **Symbol:** `public func searchDeclarativeCustomREST(query:config:)`

#### Root Cause

Foundation's `CharacterSet.urlQueryAllowed` contains `&`, `=`, `+`, `?`, `/`, `:`, and `@` (characters legal in an entire query string, NOT inside an individual query parameter value), and `CharacterSet.urlPathAllowed` contains `/` and `:` (legal across a whole path, NOT inside a single path segment). `CatalogService.searchDeclarativeCustomREST` (`line 867`) and `WebImageDiscoveryService.fetchBrandfetchAndDomainLogos` (`WebImageDiscoveryService.swift:1066`) use those broad sets directly for single parameter/segment interpolation.

#### Reproduction Scenario

1. Configure a Custom REST catalog with template `https://api.example.com/items?search={{query}}&limit=10` and search for `"Simon & Garfunkel"` or `"C++"`.
2. `query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed)` encodes spaces (`Simon%20&%20Garfunkel`) but leaves `&` and `+` unescaped, producing `?search=Simon%20&%20Garfunkel&limit=10`—truncating `search` to `"Simon "` and injecting a bogus `%20Garfunkel` query key (or turning `"C++"` into `"C  "` on form-urlencoded servers).
3. In Web Image Search (App Icons & Logos), search for `"AC/DC"` or paste `"https://stripe.com"`: `WebImageDiscoveryService.fetchBrandfetchAndDomainLogos` (`WebImageDiscoveryService.swift:1066`) uses `.urlPathAllowed`, leaving `/` and `:` unescaped in `https://api.brandfetch.io/v2/search/AC/DC` (a multi-segment 404 route).

#### Concrete Fix

Define a strict RFC 3986 component character set (excluding `&`, `=`, `+`, `?`, `/`, `:`, `@`, `;`, `#`) when substituting `{{query}}` or single URL path segments:

```swift
private static let strictURIComponentAllowed: CharacterSet = {
    var cs = CharacterSet.alphanumerics
    cs.insert(charactersIn: "-._~")
    return cs
}()

// In CatalogService.searchDeclarativeCustomREST (line 867):
guard let encodedQuery = query.addingPercentEncoding(withAllowedCharacters: Self.strictURIComponentAllowed) else {
    return []
}

// In WebImageDiscoveryService.fetchBrandfetchAndDomainLogos (line 1066):
if let encodedPath = trimmed.addingPercentEncoding(withAllowedCharacters: Self.strictURIComponentAllowed),
   var bfComps = URLComponents(string: "https://api.brandfetch.io/v2/search/\(encodedPath)") {
```

### CURIO-055: curio:// URL Router Bypasses Per-Collection Automation Policies, and URL Automation Token / Brave & Proxy Keychain Controls Have Zero UI Wiring

- **Status:** `RESOLVED` in `v2.9.2` (Build `39`) — Regression-verified in `AuditWave2And3BugTests.swift` & live platform targets
- **Severity:** `Medium`
- **Primary Subsystem:** `API`
- **Affected Subsystems:** `API`, `Apple Shortcuts`
- **Target Module:** `CurioCore`
- **File:** `Packages/CurioCore/Sources/CurioCore/Store/CurioVaultSessionURLRouter.swift` (Lines `28-210`)
- **Symbol:** `public func routeIncomingCurioURL(_:fallbackCollectionID:policy:)`

#### Root Cause

`CurioVaultSessionStore.routeIncomingCurioURL` checks global `policy.allowExternalURLScheme` and `unlockedOnly: true`, but completely ignores per-collection `CollectionSchema.effectiveShortcutsPolicy` (`.disabled` / `.requireBiometrics`). Simultaneously, the Keychain token & BYOK proxy management APIs (`ensureURLAutomationToken`, `rotateURLAutomationToken`, `CatalogAPIKeyKind.braveSearch`, and `CatalogAPIKeyKind.catalogProxyBaseURL`) are wired in `SecretFieldCipher` and consumed by `CurioVaultSessionURLRouter`, `WebImageDiscoveryService`, and `CatalogService`, but omitted from both macOS and iOS Settings UIs (and `rotateURLAutomationToken` ignores `SecRandomCopyBytes` status and `try? store.writeData` failures).

#### Reproduction Scenario

1. Set a sensitive collection's Automation/Shortcuts Access policy to `Hidden` (`.disabled`) or `Require Face ID / Touch ID` (`.requireBiometrics`) while viewing it unlocked in Curio, and open `curio://add?collection=Sensitive&title=Injected&Cover=https://example.com/ping.png` (or `curio://open?id=...`). `routeIncomingCurioURL` checks only `isCollectionUnlocked` (`unlockedOnly: true`) and never checks `col.effectiveShortcutsPolicy`, allowing external URLs to target hidden/biometric-gated collections.
2. Attempt to use headless `curio://add?...&token=...` or configure a custom Brave Search API key / Cloudflare Worker Proxy URL in the UI on macOS or iOS: neither macOS `SettingsModalSheet.swift` nor iOS `MobileSyncAndSettingsViews.swift` provides any UI to view/copy/rotate `URLAutomationToken` or to save `CatalogAPIKeyKind.braveSearch` / `.catalogProxyBaseURL`.

#### Concrete Fix

```swift
1. In `routeIncomingCurioURL` (`CurioVaultSessionURLRouter.swift:67-210`), block external `curio://` actions on collections whose `effectiveShortcutsPolicy == .disabled` (and require interactive draft confirmation rather than headless `token` writes when `effectiveShortcutsPolicy == .requireBiometrics`).
2. In `SecretFieldCipher.rotateURLAutomationToken()` (`SecurityVault.swift:1610-1620`), check `guard SecRandomCopyBytes(...) == errSecSuccess` and propagate/handle Keychain `store.writeData` errors rather than ignoring them with `try?`.
3. Expose URL Automation Token view/copy/rotate controls (`ensureURLAutomationToken()` / `rotateURLAutomationToken()`) in both macOS Settings and iOS `URLAutomationSettingsPage` (`MobileSyncAndSettingsViews.swift:1858-1931`), and add `.braveSearch` and `.catalogProxyBaseURL` fields to both macOS (`SettingsModalSheet.swift:664-718`) and iOS (`MobileSyncAndSettingsViews.swift:1935-2002`) Catalog API Keys settings views.
```

### CURIO-056: Split-Brain curio:// Deep-Link Interception Drops Widget Chart, Saved-View, and iOS Search Parameters and Bypasses macOS Offline Web Clips Guard

- **Status:** `RESOLVED` in `v2.9.2` (Build `39`) — Regression-verified in `AuditWave2And3BugTests.swift` & live platform targets
- **Severity:** `Medium`
- **Primary Subsystem:** `Apple Shortcuts`
- **Affected Subsystems:** `Apple Shortcuts`, `Exporting`, `Importing`, `API`
- **Target Module:** `Curio / CurioiOS / CurioCore`
- **File:** `Curio/ViewModels/WorkspaceStore.swift` (Lines `1205-1264`)
- **Symbol:** `public func handleIncomingURL(_:) / public func routeIncomingCurioURL(_:policy:)`

#### Root Cause

`curio://` URL routing is split across three divergent parsers (`WorkspaceStore.handleIncomingURL`, `MobileWorkspaceStore.handleIncomingURL`, and `CurioVaultSessionStore.routeIncomingCurioURL`). The platform stores short-circuit `collection`, `document`, `new-sheet`, `pinned`, and `search` hosts with partial query-parameter extraction before reaching `routeIncomingCurioURL`, while `routeIncomingCurioURL` itself computes and discards `matchedViewID` and ignores `q` on `curio://search`.

#### Reproduction Scenario

1. Tap a `Chart Pulse` widget on macOS or iOS (`CurioWidgetCollectionSummary.chartsDeepLinkURL()` -> `curio://collection?id=<UUID>&charts=true`): both `WorkspaceStore.handleIncomingURL` (`lines 1221-1228`) and `MobileWorkspaceStore.handleIncomingURL` (`lines 1471-1479`) intercept `host == "collection"` before `routeIncomingCurioURL` and call `selectCollection(col.id)` while ignoring `charts=true`, never opening the Charts view.
2. Open `curio://search?q=Matter` on iOS: `MobileWorkspaceStore.handleIncomingURL` falls through to `routeIncomingCurioURL`, which ignores `q`/`query` (`CurioVaultSessionURLRouter.swift:100-108`), leaving the search bar blank.
3. Open `curio://collection?id=<UUID>&view=Active` via URL or Shortcut: `routeIncomingCurioURL` computes `matchedViewID` (`CurioVaultSessionURLRouter.swift:92-97`) and immediately discards it (`_ = matchedViewID`) without selecting the Saved View.
4. With Offline Mode ON (default), click the `+` button on a macOS `Web Clips` widget (`curio://new-sheet?collection=C2000000-0000-4000-8000-000000000003`): `WorkspaceStore.handleIncomingURL` (`lines 1232-1238`) bypasses the Offline Mode consent prompt and opens a raw document editor sheet for `Web Clips`.

#### Concrete Fix

```swift
Unify `curio://` URL handling by routing all `curio://` deep links through `CurioVaultSessionStore.routeIncomingCurioURL` (after enforcing `CurioPrivacyPolicy.shared.allowExternalURLScheme` for external callers while allowing verified internal widget deep links) and forwarding the full `CurioIncomingURLRouteResult`—including `openCharts`, `matchedViewID`, `searchQuery`, `host == "scan"`, and Offline Mode guards for `Web Clips` composer sheets—to `WorkspaceStore` and `MobileWorkspaceStore`:
1. In `WorkspaceStore.handleIncomingURL` (`lines 1221-1231`) and `MobileWorkspaceStore.handleIncomingURL` (`lines 1471-1479`), stop intercepting `host == "collection"` early without reading `charts=true` / `1` and `view=<name|uuid>`, so `CurioChartPulseWidget` deep links (`curio://collection?id=...&charts=true`) actually open Charts and `?view=` activates the requested `SavedViewDefinition`.
2. Parse `q` / `query` in `curio://search?q=...` inside `routeIncomingCurioURL` (`CurioVaultSessionURLRouter.swift:100-108`) and apply `store.searchQuery = q` on iOS (`MobileWorkspaceStore.swift:1491-1505`), and support parameterless `curio://search` on macOS (`WorkspaceStore.swift:1244`).
3. Gate `curio://new-sheet?collection=<WebClipsID>` on macOS (`WorkspaceStore.swift:1232-1238` / `MacWidgetWorkspaceSupport.swift:65-70`) with the same Offline Mode consent prompt used by `MobileWidgetAndQuickActionSupport.swift:119-125` rather than opening a generic offline document form for `Web Clips`.
```

### CURIO-057: Unthrottled MKLocalSearch Batch Geocoding Triggers MKError.loadingThrottled and Permanently Poisons Session failedQueries Cache

- **Status:** `RESOLVED` in `v2.9.2` (Build `39`) — Regression-verified in `AuditWave2And3BugTests.swift` & live platform targets
- **Severity:** `Medium`
- **Primary Subsystem:** `API`
- **Affected Subsystems:** `API`
- **Target Module:** `Curio`
- **File:** `Curio/DesignSystem/CurioAddressMapUI.swift` (Lines `63-150`)
- **Symbol:** `public func geocode(_:policy:)`

#### Root Cause

`CurioAddressGeocoderCache.geocode` has no concurrency limiter or request pacing for `MKLocalSearch.start()`, and its `catch` block (`lines 125-133`) collapses `MKError.loadingThrottled`, `MKError.serverFailure`, `CancellationError`, and transient `NSURLErrorDomain` failures into `nil`, causing line `147` (`failedQueries.insert(key)`) to permanently negative-cache valid addresses that were merely throttled.

#### Reproduction Scenario

1. Disable Offline Mode and open a collection of 60+ restaurants/contacts with Street Address fields in Gallery mode (`mapPreview` cards) or open the Collection Map view (`CurioCollectionMapSheet` / `CurioInlineCollectionMapCanvasView`).
2. Gallery cards fire concurrent `MKLocalSearch` tasks simultaneously (`line 1572`), or the Collection Map loops back-to-back over all 60+ addresses (`lines 1673, 1983`), exceeding Apple MapKit's ~50-request/60-second rate limit.
3. MapKit throws `MKError(.loadingThrottled)`. `CurioAddressGeocoderCache.geocode` catches the error (`line 125`), returns `nil`, and inserts every throttled address key into `failedQueries` (`line 147`).
4. Even after waiting several minutes and reopening the map, those valid addresses are skipped (`!geocoder.hasFailed(entry.geocodeQuery)`) and remain missing from the map for the entire app session.

#### Concrete Fix

Bound concurrent `MKLocalSearch` requests (e.g., max 2 in flight with short pacing), inspect `MKError` in `catch`, retry once after backoff on `.loadingThrottled`, and only insert into `failedQueries` on definitive `.placemarkNotFound` / empty-item responses (never on throttling, cancellation, or transient network errors):

```swift
} catch is CancellationError {
    return nil
} catch let mkErr as MKError where mkErr.code == .loadingThrottled || mkErr.code == .serverFailure {
    policy.recordOutboundAttempt(
        host: "maps.apple.com",
        method: "GEOCODE",
        outcome: "Throttled/Transient (\(mkErr.code.rawValue))",
        wasBlocked: false
    )
    return (coord: nil, cacheNegative: false)
} catch let nsErr as NSError where nsErr.domain == NSURLErrorDomain {
    policy.recordOutboundAttempt(host: "maps.apple.com", method: "GEOCODE", outcome: "Network Error", wasBlocked: false)
    return (coord: nil, cacheNegative: false)
}
```
Only insert `key` into `failedQueries` when `cacheNegative == true`.

### CURIO-058: Unbounded Main-Actor Full-Resolution Bitmap Decompression Without 12,000px / 100MP Bomb Guards in Remote Image Preview Grids

- **Status:** `RESOLVED` in `v2.9.2` (Build `39`) — Regression-verified in `AuditWave2And3BugTests.swift` & live platform targets
- **Severity:** `Medium`
- **Primary Subsystem:** `API`
- **Affected Subsystems:** `API`, `Importing`
- **Target Module:** `Curio`
- **File:** `Curio/Views/Modals/FormulaWebImageAndRecipesModals.swift` (Lines `322-368`)
- **Symbol:** `internal struct GuardedRemoteImageThumb / private func runSearch()`

#### Root Cause

`GuardedRemoteImageThumb` (`FormulaWebImageAndRecipesModals.swift:322-368`) and `MobileSecureRemoteThumbnailView` (`MobileFormulaWebImageAndRecipesSheets.swift:359-397`) bypass `MediaVault`'s `12,000px` / `100MP` decompression-bomb checks and `ImageIO` thumbnail downsampling, decoding raw untrusted network bytes up to 15 MB directly into full-resolution bitmaps on `@MainActor` with unbounded grid concurrency. In the same sheets (and inline catalog lookup in `DocumentEditorModal.swift:1544-1562` / `MobileDocumentEditorSheet.swift:1824-1842`), search functions spawn untracked `Task`s without cancelling prior in-flight tasks, creating classic last-finisher-wins UI state races.

#### Reproduction Scenario

1. Open Web Image Search on macOS (`WebImageDiscoverySheet`) or iOS (`MobileWebImageSearchSheet`) and run a query returning 36 third-party image candidates, where one or more `previewURL` entries point to high-resolution PNG/JPEG files (e.g., 10,000x10,000 compressed under 15 MB).
2. All visible `GuardedRemoteImageThumb` / `MobileSecureRemoteThumbnailView` cells launch simultaneous `NetworkBoundaryGuard.secureFetch` requests and decode full-resolution `NSImage(data:)` / `UIImage(data:)` bitmaps (~400 MB uncompressed RGBA per 10,000x10,000 image) directly on `@MainActor`, causing severe UI stalls or memory spikes.
3. While the first search is still in flight, switch scopes (`Logos` -> `Photos & Covers`) or submit a new query: because `runSearch()` (`lines 774-802`) and `performSearch()` (`MobileFormulaWebImageAndRecipesSheets.swift:692-718`) do not cancel the previous `Task`, a slower earlier query finishing second overwrites `candidates` and clears `isSearching` for the newer query.

#### Concrete Fix

```swift
1. Decode remote preview thumbnails off the main actor via `ImageIO` (`CGImageSourceCreateWithData` + dimension check `<= 12_000` + `CGImageSourceCreateThumbnailAtIndex` with `kCGImageSourceThumbnailMaxPixelSize: 360`) behind a bounded concurrency limiter (e.g., max 6 concurrent thumbnail downloads) in both `GuardedRemoteImageThumb` and `MobileSecureRemoteThumbnailView`.
2. Store an `@State private var searchTask: Task<Void, Never>?` (plus a monotonic generation token) in `WebImageDiscoverySheet`, `MobileWebImageSearchSheet`, `CommandAndCatalogSheet`, `DocumentEditorModal`, and `MobileDocumentEditorSheet`, cancelling `searchTask?.cancel()` before starting a new search and guarding `!Task.isCancelled` before mutating `candidates` / `autoFillResults` / `isSearching`.
```

### CURIO-059: Uncancelled Editor & Web-Image Tasks Race Stale Results, Mutate Collection Schemas Before Save, Drop Late Covers on iOS Save, and Orphan MediaVault Files

- **Status:** `RESOLVED` in `v2.9.2` (Build `39`) — Regression-verified in `AuditWave2And3BugTests.swift` & live platform targets
- **Severity:** `Medium`
- **Primary Subsystem:** `API`
- **Affected Subsystems:** `API`, `Importing`
- **Target Module:** `CurioiOS / Curio`
- **File:** `CurioiOS/Views/Document/MobileDocumentEditorSheet.swift` (Lines `147-164, 1824-1886`)
- **Symbol:** `private func executeCatalogLookup(in:) / private func applyCatalogResult(_:in:)`

#### Root Cause

Both platform Document Editors (`DocumentEditorModal.swift:1544-1610`, `MobileDocumentEditorSheet.swift:1824-1886`) and Web Image Discovery sheets (`FormulaWebImageAndRecipesModals.swift:774-830`, `MobileFormulaWebImageAndRecipesSheets.swift:692-739`) launch unstructured `Task`s without storing task handles, checking generation IDs, or cancelling on view dismissal; commit schema mutations (`store.saveField(newCover)`) eagerly during draft preview; and on iOS allow `commitSave()` + `dismiss()` to complete while `resolveAndIngestArtwork` is still running against local `@State`.

#### Reproduction Scenario

1. Open `New document` on iOS (`MobileDocumentEditorSheet`), toggle Auto-Fill ON, search for a book/film, and tap a result (`applyCatalogResult`, `line 1844`) in a collection without an existing image field.
2. `applyCatalogResult` immediately calls `store.saveField(newCover)` (`line 1857`, mutating SQLite before Save) and starts an unstructured `Task` running `resolveAndIngestArtwork` (`lines 1871-1885`).
3. Tap Save (`checkmark`, `line 156`, which is NOT disabled while `isDownloadingCover == true`): `commitSave()` saves the document without cover art and dismisses the sheet. Seconds later, `resolveAndIngestArtwork` finishes, writes the image file into `MediaVault`, and mutates `draft.values[targetCover.id] = .media(coverRef)` on the dismissed view's `@State`, permanently losing the cover on the saved document and leaving an orphaned file in `MediaVault`.
4. Alternatively, tap Cancel on either macOS or iOS during cover download: the newly created `"Cover"` field remains permanently committed in the collection schema and the uncancelled background download still writes an orphaned image to `MediaVault`.
5. Rapidly switching scopes or queries in Auto-Fill or Web Image Search spawns overlapping unstructured `Task`s where a slower earlier response overwrites `autoFillResults` / `candidates` with stale results from the wrong tab/query.

#### Concrete Fix

```swift
1. Track `@State private var catalogSearchTask: Task<Void, Never>?` and `@State private var coverDownloadTask: Task<Void, Never>?` (plus a monotonic `searchGeneration` token) in `EditDocumentSheet` (`DocumentEditorModal.swift`), `MobileDocumentEditorSheet` (`MobileDocumentEditorSheet.swift`), `WebImageDiscoverySheet` (`FormulaWebImageAndRecipesModals.swift`), and `MobileWebImageSearchSheet` (`MobileFormulaWebImageAndRecipesSheets.swift`). Cancel any prior search task before starting a new query/scope search, and cancel in-flight tasks in `.onDisappear` / Cancel button handlers (deleting any newly ingested `MediaReference` via `store.mediaVault.deleteUnreferencedMedia` if the draft was cancelled).
2. In `MobileDocumentEditorSheet.swift:156`, disable the Save button while `isDownloadingCover == true` (matching macOS `DocumentEditorModal.swift:182`)—or persist the downloaded `coverRef` onto the saved document via `store.coreStore.updateDocumentValue` if Save already completed.
3. Defer adding a new `"Cover"` `FieldDefinition` (`store.saveField(newCover)` at `DocumentEditorModal.swift:1578` and `MobileDocumentEditorSheet.swift:1857`) until `commitAndSave()` / `commitSave()` so cancelling a draft never permanently mutates the collection schema in SQLite.
```

### CURIO-060: Pre-Pairing Watch Starter Seeding Creates Divergent Duplicate Collections After iPhone Pairing, and WCSessionDelegate Blocks WatchConnectivity Delivery Thread Synchronously

- **Status:** `RESOLVED` in `v2.9.2` (Build `39`) — Core framing/cursor invariants covered in `CurioCoreTests`; `CurioWatch` watchOS target retired
- **Severity:** `Medium`
- **Primary Subsystem:** `API`
- **Affected Subsystems:** `API`, `Importing`, `Apple Shortcuts`
- **Target Module:** `CurioWatch / CurioiOS`
- **File:** `CurioWatch/ViewModels/WatchWorkspaceStore.swift` (Lines `142-149, 205-246`)
- **Symbol:** `private func seedInitialWristCollections() / public func session(_:didReceiveMessageData:replyHandler:)`

#### Root Cause

`WatchWorkspaceStore.init` unconditionally seeds random-UUID starter collections on first boot prior to pairing and never reconciles or clears untouched seed collections when `applyJoinGrantFrame` ingests the iPhone's authoritative snapshot. In addition, both `WatchSessionClient` and `IOSWatchSessionBridge` execute heavy synchronous `sessionSerialQueue.sync` work directly on `WCSession`'s delegate callback thread instead of invoking the `@escaping` `replyHandler` asynchronously.

#### Reproduction Scenario

1. Launch `CurioWatch` on Apple Watch before pairing with iPhone: `WatchWorkspaceStore.init` (`lines 143-148`) sees `collections.isEmpty` and calls `seedInitialWristCollections()`, inserting `"Daily Habits"` and `"Focus & Timers"` with fresh random UUIDs via `coreStore.bulkImportArchive(archive, scheduleSync: false)` (without `FieldHLCStamp`s).
2. Pair Apple Watch with an existing iPhone workspace (`WatchSessionClient.applyJoinGrantFrame`, `lines 184-218`): iPhone sends its `startSeq == 0` workspace snapshot, which merges alongside the Watch's randomly-UUID'd starter `"Daily Habits"` and `"Focus & Timers"` collections—leaving duplicate collections on the Watch (and if the Watch's `"watch"` export cursor advances or starter items remain untouched, schemas/workflows diverge between Watch and iPhone).
3. During active Watch <-> iPhone sync bursts, `session(_:didReceiveMessageData:replyHandler:)` (`WatchSessionClient.swift:262`, `IOSWatchSessionBridge.swift:350`) blocks `WCSession`'s internal delegate thread synchronously via `sessionSerialQueue.sync` while performing SQLite transactions and envelope sealing, risking `WCSession` message reply timeouts on watchOS hardware.

#### Concrete Fix

```swift
1. Defer `seedInitialWristCollections()` on `WatchWorkspaceStore` (`lines 143-148`) until the user explicitly chooses standalone Watch mode (or mark starter unedited wrist collections as replaceable/record their `FieldHLCStamp`s and `sync_change_log` entries via `syncCoordinator.recordLocalFieldEdits`—or purge untouched starter seed collections inside `WatchSessionClient.applyJoinGrantFrame` (`WatchSessionClient.swift:191-214`) before applying the paired iPhone's initial `startSeq == 0` snapshot).
2. In `WatchSessionClient.session(_:didReceiveMessageData:replyHandler:)` (`WatchSessionClient.swift:257-266`) and `IOSWatchSessionBridge.session(_:didReceiveMessageData:replyHandler:)` (`IOSWatchSessionBridge.swift:345-355`), switch from synchronous `sessionSerialQueue.sync` (which blocks WatchConnectivity's internal delivery thread across LZFSE decompression, post-quantum/ratchet decryption, and SQLite transactions) to `sessionSerialQueue.async { let reply = ...; replyHandler(reply) }`.
```

### CURIO-061: Inconsistent Free-Tier 100-Document Cap Enforcement: Silent Truncation in upsertSpreadsheetData, Misleading Error in Clone Document, and Cap Bypasses in Share Spools, Watch Shortcuts, and Cross-Collection Archive Reassignment

- **Status:** `RESOLVED` in `v2.9.2` (Build `39`) — Regression-verified in `AuditWave2And3BugTests.swift` & live platform targets
- **Severity:** `Medium`
- **Primary Subsystem:** `Importing`
- **Affected Subsystems:** `Importing`, `CSV Handling`, `Apple Shortcuts`
- **Target Module:** `CurioCore`
- **File:** `Packages/CurioCore/Sources/CurioCore/WebClips/ShareSheetDocumentBridge.swift` (Lines `851-976`)
- **Symbol:** `public func ingestShareDocumentDraft(_ draft: ShareDocumentDraftPayload, scheduleSync: Bool = true) throws -> ShareDocumentIngestionOutcome`

#### Root Cause

`CurioProStore.freeDocumentCapPerCollection` (`100` documents per collection on Free Tier) is bypassed across three import codepaths:
1. Share Sheet Document Spool (`ShareSheetDocumentBridge.swift:851-976`): `ingestShareDocumentDraft` calls `try upsertDocument(record, ...)` directly (line 952) without checking `hostDelegate?.vaultSessionCanInsertDocuments(currentCountInCollection:adding:)` or accepting a `freeTierCapPerCollection` argument, and neither `WorkspaceStore.ingestPendingShareItems` (`WebClipsWorkspaceSupport.swift:41`) nor `MobileWorkspaceStore.ingestPendingShareItems` (`MobileWebClipsViews.swift:61`) checks `proStore.canInsertDocuments`.
2. Share Sheet Web Clip Spool (`WebClipService.swift:807-894`): `ingestWebClipDraft` similarly calls `try upsertDocument(record, ...)` directly (line 874) without consulting `hostDelegate?.vaultSessionCanInsertDocuments(...)`, allowing unlimited (>100) documents in `Web Clips` on Free Tier.
3. Plaintext JSON / Workspace Archive Cross-Collection Reassignment (`CurioVaultArchiveSupport.swift:25-43`): In `bulkImportArchive`, lines 30-31 check `if documentsByID[doc.id] != nil { allowed.append(doc) }` without verifying that `doc.collectionID == existingDoc.collectionID`. Because `SQLiteDatabase.upsertDocumentLocked` (`SQLiteDatabase.swift:1268`) executes `ON CONFLICT(id) DO UPDATE SET collection_id = excluded.collection_id`, importing a `.json` archive that reassigns existing document UUIDs from Collection A into Collection B (already at 100 documents) bypasses `countByCol[B] < cap` and exceeds 100 documents in Collection B (while intra-archive duplicate new `doc.id`s increment `countByCol` multiple times at line 36, prematurely starving distinct documents).
4. Silent Spreadsheet Truncation (`CurioVaultSessionStore.swift:1064-1073`): When `freeTierCapPerCollection` caps `plan.insertedDocuments` in `upsertSpreadsheetData`, Curio silently truncates `plan.insertedDocuments` to `0` without calling `hostDelegate?.vaultSessionDidHitFreeTierLimit()` or throwing/reporting truncation, while still committing `plan.createdFields`.
5. Watch/Headless Cap Bypass & Misleading Clone Error (`CurioVaultSessionStore.swift:1929-1935`, `CurioVaultSessionShortcutsExtensions.swift:346-349`): `shortcutsUpsertSpreadsheet` omits `freeTierCapPerCollection` (`nil`), while `shortcutsCloneDocumentAsCleanTemplate` throws `CurioShortcutsActionError.coreStoreUnavailable` ('Curio workspace is not currently open or unlocked.') instead of a Free-Tier limit error.

#### Reproduction Scenario

1. On a Free Tier installation (`isProUnlocked == false`), populate Collection X (or `Web Clips`) with 100 documents so the in-app "New Document" button triggers the Curio Pro paywall.
2. Share any text, image, or webpage URL from Safari/Notes into Collection X (Add Document mode) or `Web Clips` (Web Clip mode) via the Curio Share Extension, then return to Curio.
3. `drainPendingShareDocumentSpool` / `drainPendingWebClipSpool` ingests the 101st, 102nd, ... documents straight into Collection X / `Web Clips` without triggering the Free Tier cap.
4. Alternatively, export a `.json` archive, change an existing document's `collectionID` from Collection Y to Collection X (already at 100 documents), and import the `.json`: Collection X now holds 101 documents on Free Tier.

#### Concrete Fix

Enforce `hostDelegate?.vaultSessionCanInsertDocuments` (re-queuing or halting uncapped drafts instead of dropping them after dequeue) in `ingestShareDocumentDraft` and `ingestWebClipDraft`, and track per-collection net membership accurately in `bulkImportArchive`:

```swift
// Before upserting a new document in ingestShareDocumentDraft / ingestWebClipDraft:
if documentsByID[record.id] == nil {
    let currentCount = totalDocumentCount(in: targetCollection.id)
    if let delegate = hostDelegate,
       !delegate.vaultSessionCanInsertDocuments(currentCountInCollection: currentCount, adding: 1) {
        delegate.vaultSessionDidHitFreeTierLimit()
        throw CurioFreeTierLimitError.collectionDocumentCapReached(targetCollection.id)
    }
}

// In CurioVaultArchiveSupport.bulkImportArchive (lines 25-43):
if let cap = freeTierCapPerCollection {
    var countByCol = documentCountByCollection
    var assignedColByDocID: [UUID: UUID] = documentsByID.mapValues(\.collectionID)
    var allowed: [DocumentRecord] = []
    for doc in archive.documents {
        if let prevColID = assignedColByDocID[doc.id] {
            if prevColID == doc.collectionID {
                allowed.append(doc)
            } else if countByCol[doc.collectionID, default: 0] < cap {
                countByCol[prevColID] = max(0, countByCol[prevColID, default: 1] - 1)
                countByCol[doc.collectionID, default: 0] += 1
                assignedColByDocID[doc.id] = doc.collectionID
                allowed.append(doc)
            } else {
                didCapRows = true
            }
        } else if countByCol[doc.collectionID, default: 0] < cap {
            countByCol[doc.collectionID, default: 0] += 1
            assignedColByDocID[doc.id] = doc.collectionID
            allowed.append(doc)
        } else {
            didCapRows = true
        }
    }
    effectiveArchive.documents = allowed
}
```
// Also in `upsertSpreadsheetData` (`CurioVaultSessionStore.swift:1064-1073`), invoke `hostDelegate?.vaultSessionDidHitFreeTierLimit()`, record `truncatedRowCount` on `SpreadsheetUpsertPlan`, skip committing `plan.createdFields` when 0 rows can be inserted/updated, consult `hostDelegate?.vaultSessionCanInsertDocuments` in `shortcutsUpsertSpreadsheet`, and throw `CurioShortcutsActionError.freeCollectionItemLimitReached(limit: 100)` in `shortcutsCloneDocumentAsCleanTemplate`.

### CURIO-062: WebClipMetadataParser Mid-Scalar UTF-8 Slice Mojibake, Double HTML-Entity Unescaping, Quoted-'>' Meta Truncation, and og:image HTTP Shadowing

- **Status:** `RESOLVED` in `v2.9.2` (Build `39`) — Regression-verified in `AuditWave2And3BugTests.swift` & live platform targets
- **Severity:** `Medium`
- **Primary Subsystem:** `Importing`
- **Affected Subsystems:** `Importing`, `API`
- **Target Module:** `CurioCore`
- **File:** `Packages/CurioCore/Sources/CurioCore/WebClips/WebClipService.swift` (Lines `216-307`)
- **Symbol:** `public static func parseHTML(_ html: String, baseURL: URL?) -> WebClipResolvedMetadata`

#### Root Cause

`WebClipMetadataParser` (and `Curio/ShareExtensionShared/WebClipPreprocessor.js`) contains four HTML/OpenGraph parsing bugs that corrupt or drop imported web-clip metadata:
1. Mid-Scalar UTF-8 Prefix Truncation -> Full-Page ISO-8859-1 Mojibake (`WebClipService.swift:301-304`): `fetchMetadata` slices `Data(rawData.prefix(maxHTMLScanBytes))` at exactly `393,216` raw bytes and calls `String(data: sliceData, encoding: .utf8) ?? String(data: sliceData, encoding: .isoLatin1)`. Whenever byte `393,216` lands inside a 2/3/4-byte UTF-8 sequence (e.g., an emoji, CJK character, or typographic quote/dash anywhere in the body), `String(data:encoding:.utf8)` returns `nil` for the entire slice and falls back to `.isoLatin1` (ignoring `response.textEncodingName`), corrupting every non-ASCII UTF-8 character in `<head>` (`og:title`, `<title>`, `og:description`, `og:site_name`) into Mojibake (`â`, `Ã©`).
2. Double HTML-Entity Unescaping (`lines 430-481`): `decodeHTMLEntities` replaces `&amp;` FIRST (line 434) before `&lt;`, `&gt;`, `&quot;`, `&#...;`, and `&#x...;`, causing escaped entities such as `&amp;lt;script&amp;gt;` or `&amp;#60;` in article titles/descriptions to be double-decoded into `<script>` / `<`.
3. `og:image` HTTP Shadowing `og:image:secure_url` (`lines 216-227, 252` & `WebClipPreprocessor.js:32`): Both `metaValue(["og:image", "og:image:secure_url", ...])` and `document.querySelector('meta[property="og:image"], meta[property="og:image:secure_url"], ...')` return the FIRST tag in DOM order rather than prioritizing key order. Per the OpenGraph spec, pages emit `<meta property="og:image" content="http://...">` before `<meta property="og:image:secure_url" content="https://...">`; picking the `http://` tag causes `NetworkBoundaryGuard.validateOutgoingHTTPSURL` (line 254) to reject the preview image.
4. Quoted-`>` Meta Tag Truncation (`line 398`): `<meta\b[^>]*>` stops at any `>` character inside a quoted attribute (e.g. `<meta property="og:title" content="A > B">`), truncating `tagText` before the closing quote so `attrRegex` drops `content` completely.

#### Reproduction Scenario

1. Fetch metadata via `WebClipMetadataParser.fetchMetadata` for any UTF-8 webpage > 384 KB where byte `393,216` splits a multi-byte UTF-8 character (e.g., an em-dash `0xE2 0x80 0x94` at offsets `393215..393217`) and `<title>` contains `Café — Guide`: the imported Web Clip title is corrupted to `CafÃ© â Guide`.
2. Parse HTML containing `<meta property="og:title" content="Use &amp;lt;div&amp;gt; &gt; &amp;lt;span&amp;gt;">` or `<meta property="og:title" content="React > Angular">`: the first double-decodes `&amp;lt;` to `<div`, and the second drops `og:title` entirely because `>` inside quotes terminates `<meta\b[^>]*>`.
3. Clip a page declaring `<meta property="og:image" content="http://cdn.example.com/img.jpg">` followed by `<meta property="og:image:secure_url" content="https://cdn.example.com/img.jpg">`: `previewImageURL` resolves to `nil` instead of the HTTPS URL.

#### Concrete Fix

```swift
1. Decode `sliceData` honoring `response.textEncodingName` (via `CFStringConvertIANACharSetNameToEncoding`) and use lossy/boundary-trimmed UTF-8 (`String(decoding: sliceData, as: UTF8.self)` after trimming up to 3 trailing continuation bytes) before falling back to `.isoLatin1`.
2. Match quoted attributes inside `<meta>` tags with `<meta\b(?:[^"'>]|"[^"]*"|'[^']*')*>`.
3. Iterate `keys` in priority order (`["og:image:secure_url", "og:image", "twitter:image", "twitter:image:src"]` — and mirror that priority in `WebClipPreprocessor.js` by querying `og:image:secure_url` before `og:image`).
4. Decode `&amp;` LAST (or decode all entities in a single regex pass `(?:&([a-zA-Z]+);|&#([0-9]{1,7});|&#x([0-9a-fA-F]{1,6});)`) so `&amp;lt;` decodes once to `&lt;`.
```

### CURIO-063: bulkUpsertDocumentsLocked Falsely Stamps field_hlc Clear Events on Relationship Fields and Exposes Locked-Collection document_links While Locked

- **Status:** `RESOLVED` in `v2.9.2` (Build `39`) — Regression-verified in `AuditWave2And3BugTests.swift` & live platform targets
- **Severity:** `Medium`
- **Primary Subsystem:** `Importing`
- **Affected Subsystems:** `Importing`, `CSV Handling`
- **Target Module:** `CurioCore`
- **File:** `Packages/CurioCore/Sources/CurioCore/Database/SQLiteDatabase.swift` (Lines `1491-1559`)
- **Symbol:** `private func bulkUpsertDocumentsLocked(_ documents: [DocumentRecord], fieldsByCollection: [UUID: [FieldDefinition]], lockedCollectionIDs: Set<UUID>) throws`

#### Root Cause

`bulkUpsertDocumentsLocked` (invoked by `bulkUpsertArchive`, `upsertSpreadsheetData`, and `applyClipboardBatchQuickRecipe`) contains two relationship-handling bugs:
1. Spurious `field_hlc` Deletion/Edit Timestamps on Unchanged Relationship Fields: In Pass 1 (lines 1508-1522), `bulkUpsertDocumentsLocked` strips `.documentRef` and `.documentRefs` out of `scalarDoc.values` before calling `upsertDocumentLocked(scalarDoc, ...)` so links can be written in Pass 2 (`insertDocumentLinksOnlyLocked`, line 1529). Inside `upsertDocumentLocked`, lines 1305-1312 query existing `document_links` for `document.id` into `previouslyPopulatedFieldIDs`; because `scalarDoc.values` omitted all link fields, `stillPopulatedFieldIDs` lacks them, and lines 1416-1431 (`clearedFieldIDs = previouslyPopulatedFieldIDs.subtracting(stillPopulatedFieldIDs)`) falsely stamp a brand-new `field_hlc` (`MAX(Date(), document.updatedAt)`) for every existing `.documentReference` / `.documents` field on every re-imported/synced row — causing stale re-imported relationships to win LWW conflict resolution over newer peer edits.
2. Plaintext `document_links` Exposure While Vault Is Locked: Even when `isLocked == true`, `upsertDocumentLocked` (lines 1327-1346) and `insertDocumentLinksOnlyLocked` (lines 1533-1559) store `.documentRef` / `.documentRefs` targets unencrypted in `document_links`, and `fetchAllDocumentsLocked` (lines 1183-1192) unconditionally hydrates `docMap[sourceID]?.values[fieldID]` for locked collections without checking `isCollectionHydrationAllowed`, exposing the relationship graph of locked documents before unlock.

#### Reproduction Scenario

1. Create Document A linked to Document B via a `.documentReference` field `F_rel` at `t = 100`.
2. On Linked Device 2, update `F_rel` on Document A to point to Document C at `t = 200` (not yet synced).
3. On Device 1 at `t = 300`, re-import a spreadsheet/CSV update or workspace archive updating only an unrelated text column on Document A while keeping `F_rel -> B`.
4. Pass 1 of `bulkUpsertDocumentsLocked` strips `F_rel` from `scalarDoc`, causing `upsertDocumentLocked` (lines 1416-1431) to advance `field_hlc(A, F_rel)` to `t = 300`, overwriting Device 2's newer link edit on sync.
5. Additionally, lock the collection and restart Curio: `fetchAllDocuments(unlockedCollectionIDs: [])` still populates `doc.values[F_rel] = .documentRef(...)` and `inverseIndex` for locked records.

#### Concrete Fix

```swift
1. Pass `deferredLinkFieldIDs: Set<UUID>` into `upsertDocumentLocked` during `bulkUpsertDocumentsLocked` so `clearedFieldIDs` excludes fields whose links are still populated and deferred to Pass 2 (`previouslyPopulatedFieldIDs.subtracting(stillPopulatedFieldIDs).subtracting(deferredLinkFieldIDs)`).
2. In `fetchAllDocumentsLocked` (lines 1183-1192), guard link hydration and `inverseIndex` population on `allowedLocked.contains(sourceCollectionID)` when `sourceCollection` is locked (and encrypt `.documentRef` / `.documentRefs` inside `document_values` with `value_tag = 'vault_enc'` for locked collections instead of storing plaintext rows in `document_links`).
```

### CURIO-064: SpreadsheetBridgeCodec.encodeJSONRecordsData Coerces Boolean, Date, Empty, and Leading-Zero String Formulas via numericValue and Overwrites Duplicate Field Names

- **Status:** `RESOLVED` in `v2.9.2` (Build `39`) — Regression-verified in `AuditWave2And3BugTests.swift` & live platform targets
- **Severity:** `Medium`
- **Primary Subsystem:** `Exporting`
- **Affected Subsystems:** `Exporting`, `Apple Shortcuts`, `API`, `CSV Handling`
- **Target Module:** `CurioCore`
- **File:** `Packages/CurioCore/Sources/CurioCore/Codecs/SpreadsheetBridgeCodec.swift` (Lines `349-425`)
- **Symbol:** `public static func encodeJSONRecordsData(collection: CollectionSchema, fields: [FieldDefinition], documents: [DocumentRecord], context: FormulaEvaluationContext) -> Data`

#### Root Cause

In SpreadsheetBridgeCodec.swift:364-370, `encodeJSONRecordsData` serializes `.formula` and `.summary` fields by testing `if let num = evaluated.numericValue { fieldDict[field.name] = num.isFinite ? num : NSNull() } else { fieldDict[field.name] = evaluated.formatted(for: field) }`. Because `FieldValue.numericValue` (FieldValue.swift:1104-1114) returns `1.0`/`0.0` for `.boolean`, `d.timeIntervalSince1970` for `.date`, and `Double(s)` for any numeric-looking `.text` string, JSON exports and `CurioDocumentEntity.fieldsJSON` corrupt boolean formulas (`true`/`false`) into `1`/`0`, corrupt date formulas into raw Unix epoch floats instead of ISO-8601 strings, strip leading zeroes from string formulas such as ZIP/postal codes (`"02138"` -> `2138`), and export `.empty` formula results as `""` instead of `null`—even though `jsonPrimitive(for:iso:)` at line 427 already handles every `FieldValue` case with proper JSON types. Additionally, `fieldDict[field.name]` (lines 367-408) keys strictly by `field.name`, silently clobbering earlier columns if two fields share a display name.

#### Reproduction Scenario

1. Create a collection with three Formula fields: `IsActive` (`1 == 1`), `PostalCode` (`"02138"`), and `NextDate` (`DATE_ADD({Created}, 7, "days")`).
2. Export the collection as JSON (Settings -> Export Format: JSON, or Shortcuts 'Export Collection to Spreadsheet' / `CurioDocumentEntity.fieldsJSON`).
3. Inspect the JSON output: `IsActive` is `1` instead of `true`, `PostalCode` is `2138` instead of `"02138"`, and `NextDate` is a raw float timestamp (e.g. `1765584000`) instead of an ISO-8601 date string.

#### Concrete Fix

```swift
// In SpreadsheetBridgeCodec.swift:361-409, disambiguate duplicate field names and use `jsonPrimitive(for: evaluated, iso: iso)` when no custom display format is requested:
var usedKeys = Set<String>()
func uniqueFieldKey(for field: FieldDefinition) -> String {
    if usedKeys.insert(field.name).inserted { return field.name }
    let fallback = "\(field.name) (\(field.id.uuidString.prefix(4)))"
    usedKeys.insert(fallback)
    return fallback
}

// Inside `switch field.kind`:
case .formula, .summary:
    let key = uniqueFieldKey(for: field)
    let evaluated = FormulaAndSummaryEngine.evaluateField(field, for: doc, in: context)
    if let fmt = field.configuration.formulaFormat, (fmt == "percent" || fmt == "currency") {
        fieldDict[key] = evaluated.isEmpty ? NSNull() : evaluated.formatted(for: field)
    } else {
        fieldDict[key] = jsonPrimitive(for: evaluated, iso: iso)
    }
```

### CURIO-065: .group of .secret (groupItemKind == .secret) Scrubbing & Redaction Gaps in moveDocument, Apple Shortcuts Summary Aggregates, and stripSecretFieldAssignments

- **Status:** `RESOLVED` in `v2.9.2` (Build `39`) — Regression-verified in `AuditWave2And3BugTests.swift` & live platform targets
- **Severity:** `Medium`
- **Primary Subsystem:** `Exporting`
- **Affected Subsystems:** `Exporting`, `Apple Shortcuts`, `Importing`
- **Target Module:** `CurioCore`
- **File:** `Packages/CurioCore/Sources/CurioCore/Store/CurioVaultSessionStore.swift` (Lines `2201-2248`)
- **Symbol:** `public func moveDocument(_ docID: UUID, toCollectionID targetCollectionID: UUID, appendUnmappedToMultilineField: Bool = true, scheduleSync: Bool = true) throws -> DocumentRecord?`

#### Root Cause

Multiple secret-handling boundaries check only `field.kind == .secret` and miss repeating Group fields of secrets (`field.kind == .group && field.configuration.groupItemKind == .secret`):
1. In `CurioVaultSessionStore.moveDocument` (lines 2201-2248), line 2201 guards `if sf.kind == .secret`, so a `.group` of `.secret` falls through to lines 2219-2247: if the destination collection has a same-named `.group` of `.text`, `sf.kind == tf.kind` (line 2222) copies `.secret(EncryptedSecretEnvelope)` items into a non-secret text group; if `tf` has a different kind (e.g. `.text`), line 2236 writes literal mask bullets `"•••••••• • ••••••••"` into `tf`; and if unmapped, lines 2242-2246 append `"<FieldName>: •••••••• • ••••••••"` into the destination multiline Notes field while discarding the encrypted secrets.
2. In `CurioVaultSessionShortcutsExtensions.shortcutsEvaluatedSummaries` (lines 387, 407-410, 444) and `CurioAppIntents.swift` (`stripSecretFieldAssignments` lines 37-51, `CurioDocumentEntity.from` line 256, `CurioCalculateSummaryIntent` line 954), only `$0.kind != .secret` is filtered, allowing Apple Shortcuts summary actions to evaluate `.countNotEmpty` / `.countEmpty` metadata over `.group` of `.secret` fields.

#### Reproduction Scenario

1. Create Collection A with a Group field named 'Recovery Codes' whose Item Type is 'Encrypted Password' (.secret), and add a document with two recovery codes.
2. Create Collection B with a Multiline Text 'Notes' field (and no 'Recovery Codes' field), then move the document from Collection A to Collection B.
3. Open the moved document in Collection B: 'Notes' has been polluted with literal `'Recovery Codes: •••••••• • ••••••••'`, and if Collection B had a Text field named 'Recovery Codes', its value is overwritten with `'•••••••• • ••••••••'`.
4. Alternatively, run Apple Shortcuts 'Calculate Summary' (`Count Not Empty`) on Collection A's 'Recovery Codes' field: Shortcuts evaluates and returns the secret-group population count instead of redacting the field.

#### Concrete Fix

```swift
// Add a helper property on FieldDefinition (DomainModels.swift):
public var containsEncryptedSecrets: Bool {
    kind == .secret || (kind == .group && configuration.groupItemKind == .secret)
}

// 1. In CurioVaultSessionStore.moveDocument (lines 2201-2221), replace `if sf.kind == .secret` with:
if sf.containsEncryptedSecrets {
    if let tf = targetFields.first(where: {
        $0.kind == sf.kind
            && $0.configuration.groupItemKind == sf.configuration.groupItemKind
            && $0.name.caseInsensitiveCompare(sf.name) == .orderedSame
    }) {
        let rebound = cipher.rebindSecretValue(
            rawVal,
            fromCollectionID: sourceCol.id,
            fromDocID: doc.id,
            fromFieldID: sf.id,
            toCollectionID: targetCol.id,
            toDocID: doc.id,
            toFieldID: tf.id
        )
        if !rebound.isEmpty {
            mappedValues[tf.id] = rebound
        }
    }
    continue
}
// And on line 2220 require `!$0.containsEncryptedSecrets`.

// 2. Replace `$0.kind != .secret` / `$0.kind == .secret` with `!$0.containsEncryptedSecrets` / `$0.containsEncryptedSecrets` in `CurioVaultSessionShortcutsExtensions.swift:387` and `CurioAppIntents.swift:44, 256, 720, 791, 811, 954`.
```

### CURIO-066: Widget Snapshot Export Bugs: referencedUnlockedMediaSHAs() Deletes rediscoverItems Thumbnails, macOS lockCollectionSession Leaves Widget Snapshot & Selection Stale, and App Group Files Bypass excludeFromSystemBackups

- **Status:** `RESOLVED` in `v2.9.2` (Build `39`) — Regression-verified in `AuditWave2And3BugTests.swift` & live platform targets
- **Severity:** `Medium`
- **Primary Subsystem:** `Exporting`
- **Affected Subsystems:** `Exporting`
- **Target Module:** `CurioCore`
- **File:** `Packages/CurioCore/Sources/CurioCore/Models/CurioWidgetSnapshot.swift` (Lines `1333-1406`)
- **Symbol:** `public func referencedUnlockedMediaSHAs() -> Set<String>`

#### Root Cause

Three defects affect the widget snapshot export pipeline:
1. In `CurioWidgetSnapshot.referencedUnlockedMediaSHAs()` (lines 1333-1350), the method collects `coverMediaSHA256` from `collections.recentItems`, `pinnedItems`, `galleryItems`, and `webClipsItems`, but forgets `rediscoverItems` (`self.rediscoverItems`, populated up to 16 items across all unlocked collections). Consequently, `syncWidgetThumbnails` (lines 1377-1404) never writes thumbnails for `rediscoverItems` not present in those other arrays (e.g., gallery items 9-16 or collections beyond index 24) and actively deletes their `<sha>_w360.jpg` files from `WidgetMedia/`, leaving Rediscover widgets with missing cover images.
2. On macOS, `WorkspaceStore.lockCollectionSession(_:)` (Curio/ViewModels/WorkspaceStore.swift:1590-1592) fails to call `scheduleWidgetSnapshotRefresh(delayNanoseconds: 25_000_000)` (and fails to clear `selectedDocumentIDs` / `inlineDocumentEditSession` for the newly locked collection, unlike `lockAllProtectedCollections()` at lines 1594-1612 and iOS `MobileWorkspaceStore.lockCollectionSession` at MobileWorkspaceStore.swift:747-754), leaving WidgetKit's `curio_widget_snapshot_v1.json` (`unlockedProtectedCount`) stale.
3. When `CurioPrivacyPolicy.shared.excludeFromSystemBackups` is enabled, `CurioVaultSessionStore.applyBackupExclusionPolicy` (CurioVaultSessionStore.swift:1230-1248) only marks `storageRootURL`, `CurioLibrary.sqlite`, and `MediaVault`, while `CurioWidgetSnapshot.save` (lines 1464-1489) and `syncWidgetThumbnails` (lines 1373-1405) write `curio_widget_snapshot_v1.json` and `WidgetMedia/*.jpg` in the App Group container without applying `isExcludedFromBackup = true`.

#### Reproduction Scenario

1. Create an unlocked collection with 12 image-bearing unpinned documents; `galleryItems` keeps the top 8 while `rediscoverItems` includes items 9-12. Run widget snapshot refresh: `syncWidgetThumbnails` omits items 9-12 from `WidgetMedia/`, breaking Rediscover widget cover art.
2. On macOS, unlock a protected collection, then lock that single collection via its lock action (`WorkspaceStore.lockCollectionSession`): `curio_widget_snapshot_v1.json` is never regenerated and continues reporting the collection as unlocked in `unlockedProtectedCount`.
3. Enable 'Exclude from System Backups' in Settings -> Privacy & Security and inspect `curio_widget_snapshot_v1.json` and `WidgetMedia/` in the App Group container: `NSURLIsExcludedFromBackupKey` remains `false`.

#### Concrete Fix

```swift
// 1. Include `rediscoverItems` in `referencedUnlockedMediaSHAs()` (CurioWidgetSnapshot.swift:1333-1350):
public func referencedUnlockedMediaSHAs() -> Set<String> {
    var shas = Set<String>()
    for col in collections where !col.isPrivacyRedacted {
        for item in col.recentItems {
            if let sha = item.coverMediaSHA256, sha.count == 64 { shas.insert(sha) }
        }
    }
    for item in pinnedItems + galleryItems + rediscoverItems + webClipsItems {
        if let sha = item.coverMediaSHA256, sha.count == 64 { shas.insert(sha) }
    }
    return shas
}

// 2. Apply `CurioPrivacyPolicy.shared.excludeFromSystemBackups` to `groupDir.appendingPathComponent(Self.snapshotFileName)` and `mediaDir` in `CurioWidgetSnapshot.save` and `syncWidgetThumbnails`.

// 3. In Curio/ViewModels/WorkspaceStore.swift:1590-1592:
public func lockCollectionSession(_ collectionID: UUID) {
    coreStore.lockCollectionSession(collectionID)
    if inlineDocumentEditSession?.collectionID == collectionID {
        inlineDocumentEditSession = nil
    }
    selectedDocumentIDs = selectedDocumentIDs.filter { documentsByID[$0]?.collectionID != collectionID }
    if selectedDocumentIDs.isEmpty {
        isInspectorVisible = false
    }
    scheduleWidgetSnapshotRefresh(delayNanoseconds: 25_000_000)
}
```

### CURIO-067: makeEncryptedArchiveSnapshot() Synchronously Loads and Base64-Encodes All Full-Resolution MediaVault Files Into RAM Simultaneously (~4x MediaVault Size Peak Heap / iOS Jetsam OOM)

- **Status:** `RESOLVED` in `v2.9.2` (Build `39`) — Regression-verified in `AuditWave2And3BugTests.swift` & live platform targets
- **Severity:** `Medium`
- **Primary Subsystem:** `Exporting`
- **Affected Subsystems:** `Exporting`
- **Target Module:** `CurioCore`
- **File:** `Packages/CurioCore/Sources/CurioCore/Store/CurioVaultArchiveSupport.swift` (Lines `186-222`)
- **Symbol:** `public func makeEncryptedArchiveSnapshot() throws -> CurioWorkspaceArchive`

#### Root Cause

In CurioVaultArchiveSupport.swift:186-211, `makeEncryptedArchiveSnapshot()` loops over every unique media hash in `orderedHashes` on `@MainActor`, synchronously reading both the full-resolution `origBytes` (up to 35 MB per image) and `thumbBytes` into memory, Base64-encoding both into heap-allocated Swift `String` properties inside `BundledArchiveMediaAsset` (1.33x expansion), and retaining the entire `[BundledArchiveMediaAsset]` array in RAM at once. Immediately afterward, `encodeEncryptedWorkspaceArchive` (CSVAndJSONCodec.swift:320-355) holds `[BundledArchiveMediaAsset]`, the serialized `rawJSON` `Data` buffer, the LZFSE `compressed` buffer, and the AES-GCM `combined` ciphertext simultaneously—amplifying peak heap usage to ~3.5x-4x total `MediaVault` byte size and triggering iOS/iPadOS Jetsam OOM crashes on photo-heavy workspaces.

#### Reproduction Scenario

1. On an iPhone or iPad, import 40-60 high-resolution photos (e.g. 8-12 MB each, ~450 MB total) across collections.
2. Open Settings -> Spreadsheets, Import & Export -> 'Back Up Workspace (.curioarchive)…' and tap Export.
3. `makeEncryptedArchiveSnapshot()` + `encodeEncryptedWorkspaceArchive` allocates >1.6 GB of simultaneous Base64 strings, JSON Data, and LZFSE/AES-GCM buffers on `@MainActor`, terminating the app via Jetsam OOM before `.fileExporter` can appear.

#### Concrete Fix

```swift
// Wrap each iteration in `autoreleasepool`, skip redundant `thumbnailBase64` when `originalBase64` is already bundled (since restore/ingest regenerates the 360px thumbnail deterministically from `origData`), and run snapshot assembly + encryption off `@MainActor`:
for sha in orderedHashes {
    guard let entry = refsByHash[sha] else { continue }
    autoreleasepool {
        let origBytes = try? mediaVault.loadImageData(
            for: entry.ref,
            preferOriginal: true,
            isLockedDomain: entry.hasLockedRef ? true : nil,
            decryptionKey: activeKey
        )
        let thumbBytes: Data? = (origBytes == nil) ? (try? mediaVault.loadImageData(
            for: entry.ref,
            preferOriginal: false,
            isLockedDomain: entry.hasLockedRef ? true : nil,
            decryptionKey: activeKey
        )) : nil
        if origBytes != nil || thumbBytes != nil {
            bundled.append(
                BundledArchiveMediaAsset(
                    reference: entry.ref,
                    originalBase64: origBytes?.base64EncodedString(),
                    thumbnailBase64: thumbBytes?.base64EncodedString()
                )
            )
        }
    }
}
```

### CURIO-068: macOS Image Export (saveMediaReferenceToDisk & saveImageToDisk) Writes Re-Encoded PNG Bytes Into .jpg/.heic/.gif/.webp Filenames Instead of Exporting Original MediaVault Bytes

- **Status:** `RESOLVED` in `v2.9.2` (Build `39`) — Regression-verified in `AuditWave2And3BugTests.swift` & live platform targets
- **Severity:** `Medium`
- **Primary Subsystem:** `Exporting`
- **Affected Subsystems:** `Exporting`
- **Target Module:** `Curio`
- **File:** `Curio/Views/DocumentInspectorView.swift` (Lines `1234-1252`)
- **Symbol:** `private func saveMediaReferenceToDisk(_ mediaRef: MediaReference)`

#### Root Cause

In DocumentInspectorView.swift:1234-1252 (`saveMediaReferenceToDisk`) and VaultMediaAndSearchPillViews.swift:787-801 (`CurioImageQuickLookSheet.saveImageToDisk`), `NSSavePanel` is pre-populated with `mediaRef.originalFilename` (e.g. `cover.jpg`, `photo.heic`, `clip.gif`, `logo.webp`) and `allowedContentTypes = [.png, .jpeg]`, yet lines 1240-1244 unconditionally re-encode the decoded `NSImage` via `rep.representation(using: .png, properties: [:])` and write raw PNG bytes to `dest` regardless of `dest.pathExtension`. Exporting a `.jpg` writes PNG magic bytes (`89 50 4E 47`) under a `.jpg` filename (inflating photo size 4x-8x and failing strict JPEG parsers), and exporting animated GIFs/WebP/HEIC attachments discards original bytes and animation frames despite `MediaVault` storing the exact original file.

#### Reproduction Scenario

1. On macOS, attach a JPEG (`photo.jpg`) or animated GIF (`anim.gif`) to an Image field on any document.
2. Right-click the image in the Document Inspector (or open Quick Look and click Save) and accept the default filename in `NSSavePanel`.
3. Inspect the saved `photo.jpg` with `file photo.jpg`: the file contains PNG image data inside a `.jpg` extension, and animated GIFs lose all animation frames.

#### Concrete Fix

```swift
private func saveMediaReferenceToDisk(_ mediaRef: MediaReference) {
    let decKey = store.vaultKeyManager.unlockedSymmetricKey
    let rawOriginal = try? store.mediaVault.loadImageData(
        for: mediaRef,
        preferOriginal: true,
        isLockedDomain: nil,
        decryptionKey: decKey
    )
    guard rawOriginal != nil || CurioDocumentShareHelper.loadNSImage(for: mediaRef, vault: store.mediaVault) != nil else { return }

    let panel = NSSavePanel()
    let fallbackExt = mediaRef.fileExtension.isEmpty ? "png" : mediaRef.fileExtension
    panel.nameFieldStringValue = mediaRef.originalFilename.isEmpty ? "Image.\(fallbackExt)" : mediaRef.originalFilename
    if let origUTType = UTType(filenameExtension: fallbackExt) {
        panel.allowedContentTypes = Array(Set([origUTType, .png, .jpeg]))
    } else {
        panel.allowedContentTypes = [.png, .jpeg]
    }
    guard panel.runModal() == .OK, let dest = panel.url else { return }

    let targetExt = dest.pathExtension.lowercased()
    do {
        if let rawOriginal, (targetExt.isEmpty || targetExt == mediaRef.fileExtension.lowercased() || (targetExt == "jpeg" && mediaRef.fileExtension.lowercased() == "jpg")) {
            try rawOriginal.write(to: dest, options: .atomic)
        } else if let nsImage = CurioDocumentShareHelper.loadNSImage(for: mediaRef, vault: store.mediaVault),
                  let tiff = nsImage.tiffRepresentation,
                  let rep = NSBitmapImageRep(data: tiff) {
            let isJPEG = (targetExt == "jpg" || targetExt == "jpeg")
            let encoded = isJPEG
                ? rep.representation(using: .jpeg, properties: [.compressionFactor: 0.92])
                : rep.representation(using: .png, properties: [:])
            guard let outData = encoded else { return }
            try outData.write(to: dest, options: .atomic)
        }
        store.showUndoDeleteBanner = false
        store.alertBannerMessage = "Saved image to \(dest.lastPathComponent)."
    } catch {
        store.showUndoDeleteBanner = false
        store.alertBannerMessage = error.localizedDescription
    }
}
```

### CURIO-069: Direct `coreStore` Shortcuts Mutations Desynchronize Live UI State, iOS `Open View` Drops Saved View Filters/Sort, and Background Debounce Tasks Race Process Suspension

- **Status:** `RESOLVED` in `v2.9.2` (Build `39`) — Regression-verified in `AuditWave2And3BugTests.swift` & live platform targets
- **Severity:** `Medium`
- **Primary Subsystem:** `Apple Shortcuts`
- **Affected Subsystems:** `Apple Shortcuts`
- **Target Module:** `Curio, CurioiOS`
- **File:** `CurioiOS/ViewModels/MobileWorkspaceStore.swift` (Lines `84-92, 387-390, 1598-1602, 1650-1657`)
- **Symbol:** `MobileWorkspaceStore.shortcutsOpenSavedView(id:), MobileWorkspaceStore.shortcutsDeleteDocument(id:), CurioDeleteCollectionIntent.perform(), WorkspaceStore.vaultSessionScheduleAutomaticSync()`

#### Root Cause

1) `CurioDeleteCollectionIntent.perform()` (`Curio/Intents/CurioExtendedEntitiesAndFindIntents.swift:1041`) calls `core.shortcutsDeleteCollection(id: col.id)` directly on `CurioVaultSessionStore`, bypassing `WorkspaceStore.deleteCollection` (`Curio/ViewModels/WorkspaceStore.swift:837-870`) and `MobileWorkspaceStore.deleteCollection` (`CurioiOS/ViewModels/MobileWorkspaceStore.swift:722-745`). When Curio is open, `selectedCollectionID`, `selectedDocumentID`, `inlineDocumentEditSession`, `activeSavedViewID`, and iOS `collectionsNavPath` remain pointed at the deleted collection, leaving dangling UI state (and `MobileWorkspaceStore.shortcutsDeleteDocument` at `1650-1657` likewise fails to clear `inlineEditingDocumentID`). 2) On iOS/iPadOS, `MobileWorkspaceStore.shortcutsOpenSavedView(id:)` (`MobileWorkspaceStore.swift:1598-1602`, invoked by `CurioOpenSavedViewIntent`) sets `pendingExplorerLayout = view.layout` and navigates to `view.collectionID`, completely dropping `view.filterGroup`, `view.sortFieldID`, `view.sortAscending`, and active view selection. 3) Headless background Shortcuts mutations (`openAppWhenRun == false`) notify `vaultSessionScheduleAutomaticSync()`, which sleeps inside unstructured tasks (`180 ms` widget snapshot refresh in `MacWidgetWorkspaceSupport.swift:31-39` / `MobileWidgetAndQuickActionSupport.swift:84-92`, plus `1.2 s` sync & `IOSWatchSessionBridge.shared.pushPendingChanges()` debounce in `WorkspaceStore.swift:532-535` / `MobileWorkspaceStore.swift:387-390`). When iOS suspends the background app process right after `AppIntent.perform()` returns, widget timeline snapshots, Share Extension target catalogs, iCloud/mesh sync envelopes, and Apple Watch delta pushes are lost.

#### Reproduction Scenario

1. On iOS, create a Saved View `'High Priority'` with a filter `Priority == Grail` and descending `Price` sort.
2. Run `Open View` (`CurioOpenSavedViewIntent`) selecting `'High Priority'`.
3. Observe CurioiOS opens the collection in the view's layout mode (`Table`/`Grid`/`Kanban`) with zero filters and default sort applied.
4. Next, select a collection in Curio on macOS or iOS, run `Delete Collection` via Shortcuts (`confirmDelete = true`), and observe `selectedCollectionID` / `collectionsNavPath` remains pointing to the deleted collection UUID.

#### Concrete Fix

```swift
1. Route `CurioDeleteCollectionIntent` through a `host.shortcutsDeleteCollection(id:)` method on `CurioShortcutsHostStore` implemented by `WorkspaceStore.deleteCollection` and `MobileWorkspaceStore.deleteCollection`, and clear `inlineEditingDocumentID` inside `MobileWorkspaceStore.shortcutsDeleteDocument`.
2. In `MobileWorkspaceStore.shortcutsOpenSavedView(id:)` (`CurioiOS/ViewModels/MobileWorkspaceStore.swift:1598-1602`), apply the Saved View's `filterGroup`, `sortFieldID`, `sortAscending`, and `activeSavedViewID` alongside `pendingExplorerLayout = view.layout`.
3. Flush `refreshWidgetSnapshotNow()` synchronously (and kick off non-debounced WatchConnectivity / `UIApplication.beginBackgroundTask`-guarded sync) at the end of background Shortcuts write intents when `!isSceneActive`.
```

### CURIO-070: `CurioFindDocumentsIntent` Bypasses SQLite FTS5 Index with O(N*M) Formula Evaluation and `shortcutsDocumentsInSavedView` Sorts Relationship Columns by Random UUID Strings

- **Status:** `RESOLVED` in `v2.9.2` (Build `39`) — Regression-verified in `AuditWave2And3BugTests.swift` & live platform targets
- **Severity:** `Medium`
- **Primary Subsystem:** `Apple Shortcuts`
- **Affected Subsystems:** `Apple Shortcuts`
- **Target Module:** `Curio, CurioiOS, CurioCore`
- **File:** `Curio/Intents/CurioAppIntents.swift` (Lines `689-743`)
- **Symbol:** `CurioFindDocumentsIntent.perform(), CurioVaultSessionStore.shortcutsDocumentsInSavedView(_:limit:)`

#### Root Cause

1) Despite `CurioFindDocumentsIntent` claiming in its description and Settings documentation (`Curio/Intents/CurioAppIntents.swift:656`, `Curio/Views/Modals/SettingsAutomationAndGuideTabs.swift:154`, `CurioiOS/Views/MobileSyncAndSettingsViews.swift:1383`) to search 'using Curio's instant FTS5 index', `CurioFindDocumentsIntent.perform()` (`CurioAppIntents.swift:718-741`) never queries `database.searchDocumentIDsFTS` (`shortcutsSearchDocuments`). Instead, it scans every document in every target collection and calls `store.shortcutsDisplayString(for: field, on: doc)` (`line 729`) across all fields, forcing `FormulaAndSummaryEngine.evaluateField` to evaluate every formula and cross-collection summary rollup on every document in the workspace (`O(N * M)`). 2) In `CurioVaultSessionStore.shortcutsDocumentsInSavedView(_:limit:)` (`Packages/CurioCore/Sources/CurioCore/Automation/CurioVaultSessionShortcutsExtensions.swift:298-315`, backing `Get Documents by View`), sorting compares `lv.formatted(for: sortField)` against `rv.formatted(for: sortField)` (`line 312`). For `.documentReference`, `.documents`, and `.inverseRelationship` fields, `FieldValue.formatted(for:)` falls back to `FieldValue.stringValue` (`FieldValue.swift:1159-1162`), which returns raw target `UUID.uuidString` hex strings rather than linked document primary titles, producing meaningless random UUID sort order.

#### Reproduction Scenario

1. Create two collections (`Authors` and `Books`) where `Books` links to `Authors` (`Author` field of `FieldKind.documentReference`), and add books linked to `'Zadie Smith'` (UUID `11111111-...`) and `'Albert Camus'` (UUID `EEEEEEEE-...`).
2. Save a View on `Books` sorted ascending by `Author`, then run `Get Documents by View` in Shortcuts.
3. Observe `'Zadie Smith'` sorts before `'Albert Camus'` because `11111111-...` precedes `EEEEEEEE-...` lexicographically by UUID.
4. Populate a collection with 2,500 documents and 4 rollup/formula columns, then run `Find Documents` with a non-matching query: observe `perform()` evaluates 10,000 formulas sequentially instead of short-circuiting through SQLite FTS5.

#### Concrete Fix

```swift
1. In `CurioFindDocumentsIntent.perform()` (`Curio/Intents/CurioAppIntents.swift:718-741`), pre-filter non-computed stored text hits using `database.searchDocumentIDsFTS(query: trimmed, allowedCollectionIDs: ...)` and only evaluate computed `.formula` / `.summary` / `.inverseRelationship` fields when FTS5 does not already match the document.
2. In `CurioVaultSessionStore.shortcutsDocumentsInSavedView(_:limit:)` (`Packages/CurioCore/Sources/CurioCore/Automation/CurioVaultSessionShortcutsExtensions.swift:312`), format relationship fields via `SpreadsheetBridgeCodec.formattedCellString(field: sortField, doc: ..., context: ctx)` so `.documentReference`, `.documents`, and `.inverseRelationship` columns sort by resolved linked document titles rather than raw UUID strings.
```

### CURIO-071: CSV schema inference never infers .date columns, strips leading zeros from codes, turns 0/1 integer counts into .checkbox, truncates .select options at row 40, and wipes non-numeric 'Price'/'Cost'/'Amount' columns

- **Status:** `RESOLVED` in `v2.9.2` (Build `39`) — Regression-verified in `AuditWave2And3BugTests.swift` & live platform targets
- **Severity:** `Medium`
- **Primary Subsystem:** `CSV Handling`
- **Affected Subsystems:** `CSV Handling`, `Importing`
- **Target Module:** `CurioCore`
- **File:** `Packages/CurioCore/Sources/CurioCore/Codecs/CSVAndJSONCodec.swift` (Lines `273-418`)
- **Symbol:** `private static func inferFieldKind(header: String, samples: [String]) -> FieldKind`

#### Root Cause

Five schema-inference bugs across `CSVAndJSONCodec.importCSVAsNewCollection` / `inferFieldKind` (lines 273-288, 368-418) and `SpreadsheetBridgeCodec.inferSimpleKind` (SpreadsheetBridgeCodec.swift:823-841):
1. Missing `.date` inference: Neither `inferFieldKind` nor `inferSimpleKind` ever returns `.date`! Even ISO-8601 date columns (`2026-05-01`) exported by Curio itself are imported as `.text` or (when dates repeat across >= 4 rows) `.select` picklist tags.
2. Unvalidated `.currency` inference in `SpreadsheetBridgeCodec.inferSimpleKind` (line 835): `if lower.contains("price") || lower.contains("cost") || lower.contains("amount") { return .currency }` ignores `samples`, so syncing a new column like `"Price Tier"` (`"Pro"`) or `"Cost Center"` (`"Design"`) creates a `.currency` field and wipes 100% of its values to `.empty`.
3. Leading-zero identifier destruction: `Int64("02138") != nil` infers ZIP codes (`02138`), barcodes (`012345678905`), SKUs (`0042`), and local phone numbers (`07700900123`) as `.integer`, permanently stripping leading zeros (`2138`) and attaching a `.sum` footer.
4. `0`/`1` count columns misclassified as `.checkbox` & 40-row sample truncation: Including `"0"` and `"1"` in `boolTokens` (line 398) before `.integer` turns integer columns (`Defects`, `Retries`) whose first 40 rows are `0`/`1` into `.checkbox` (turning `2` or `3` on row 41+ into `false`), while non-numeric values on row 41+ in a column sampled as `.integer` on rows 1-40 become `.empty`.
5. `.select` `inlineOptions` truncated to 40 rows (lines 273-286): `uniqueVals` only scans `sampleCells` (`bodyRows.prefix(40)`) without `stripFormulaEscapePrefix`, omitting every category/status option that first appears on row 41+.

#### Reproduction Scenario

1. Export a 60-row Curio collection containing a `.date` column (`Published`), a `ZIP` column (`02138`), and a `Category` `.select` column sorted alphabetically (rows 1-40 = `Books`, rows 41-60 = `Vinyl`), then re-import via Import CSV….
2. `Published` becomes a `.select` or `.text` field instead of `.date`; `02138` becomes integer `2,138` with a Sum footer; and `Vinyl` is missing from `Category`'s picklist options.

#### Concrete Fix

```swift
// 1. Scan all non-empty cells in `bodyRows` (not just prefix(40)) for type compatibility and `.select` `inlineOptions` (applying `FieldValue.stripFormulaEscapePrefix`).
// 2. Reject `.integer` / `.decimal` when any sample has a leading zero before another digit (`s.hasPrefix("0") && s.count > 1 && !s.hasPrefix("0.")`, or `s.hasPrefix("-0") && !s.hasPrefix("-0.")`).
// 3. Only infer `.checkbox` for `"0"`/`"1"` when header carries a boolean token (`is_`, `has_`, `done`, `active`, `paid`, `checked`, `enabled`).
// 4. Add `.date` inference before `.select` in both `inferFieldKind` and `inferSimpleKind`:
if !samples.isEmpty && samples.allSatisfy({ sample in
    guard sample.contains("-") || sample.contains("/") || sample.contains(",") else { return false }
    if case .date = FieldValue.parseCSVCell(sample, as: .date) { return true }
    return false
}) {
    return .date
}
// 5. In `SpreadsheetBridgeCodec.inferSimpleKind` (line 835), require `!samples.isEmpty && samples.allSatisfy({ !FieldValue.parseCSVCell($0, as: .currency).isEmpty })` before returning `.currency`.
```

### CURIO-072: Spreadsheet round-trip drops seconds on .timeInterval >= 1 hour, wipes Group-of-Rating ('★★★★☆') cells, fails to clamp .rating to 0...5, and fragments single-item Groups containing semicolons

- **Status:** `RESOLVED` in `v2.9.2` (Build `39`) — Regression-verified in `AuditWave2And3BugTests.swift` & live platform targets
- **Severity:** `Medium`
- **Primary Subsystem:** `CSV Handling`
- **Affected Subsystems:** `CSV Handling`, `Importing`, `Exporting`
- **Target Module:** `CurioCore`
- **File:** `Packages/CurioCore/Sources/CurioCore/Models/FieldValue.swift` (Lines `1144-1152`)
- **Symbol:** `public static func parseCSVCell(_ raw: String, as kind: FieldKind, groupItemKind: FieldKind = .text) -> FieldValue`

#### Root Cause

Three cell formatting/parsing round-trip asymmetries in `FieldValue.swift`:
1. `.timeInterval` precision loss >= 1 hour (lines 1149-1151): When `hrs > 0`, `stringValue` returns `String(format: "%dh %02dm", hrs, mins)` and drops `secs` completely, so `3,945` seconds (`1h 05m 45s`) exports to CSV/TSV as `"1h 05m"` and re-imports as `3,900` seconds.
2. `.rating` star-glyph rejection & missing bounds clamp (lines 1247-1256 vs 1468-1476): `.group` of `.rating` (and `moveDocument` cross-type conversion at CurioVaultSessionStore.swift:2236) exports items via `formatted(for:)` as `"★★★★☆"`, but `parseCSVCell(..., as: .rating)` only parses numeric digits—returning `.empty` for `"★★★★☆"` (wiping 100% of Group-of-Rating values on round-trip) while allowing out-of-bounds numbers like `99` or `-5` into `.rating` without clamping to `0...5`.
3. Single-item `.group` fragmentation on `;` (line 1274 & SpreadsheetBridgeCodec.swift:781): Multi-item groups export with `" • "`, but a 1-item group exports with no `"•"`. If that single item contains `;` (e.g. code `"let a = 1; let b = 2;"` or recipe step `"1 cup water; divided"`), re-import falls through to `components(separatedBy: ";")` and splits 1 item into multiple group slots.

#### Reproduction Scenario

1. Create a document with a Duration field = `1h 05m 45s` (`3945s`), a Group(Rating) field = `[4, 5]`, and a Group(Text) field with 1 item = `"1 cup water; divided"`.
2. Copy Table (Shift-Command-C) and immediately Paste Spreadsheet Rows (Option-Command-V).
3. Duration loses 45 seconds (`1h 05m 00s`), Group(Rating) is wiped to `.empty`, and Group(Text) splits into 2 items (`"1 cup water"` and `"divided"`).

#### Concrete Fix

```swift
// 1. In FieldValue.stringValue (.timeInterval, lines 1149-1152):
if hrs > 0 {
    return secs > 0 ? String(format: "%dh %02dm %02ds", hrs, mins, secs) : String(format: "%dh %02dm", hrs, mins)
}

// 2. In FieldValue.parseCSVCell (lines 1468-1476), separate `.rating` from `.integer`:
case .rating:
    guard unescaped.count <= 128 else { return .empty }
    let filledStars = unescaped.filter { $0 == "★" || $0 == "⭐" }.count
    if filledStars > 0 && unescaped.allSatisfy({ $0 == "★" || $0 == "☆" || $0 == "⭐" || $0.isWhitespace }) {
        return .integer(Int64(min(5, filledStars)))
    }
    if let normalized = parseFlexibleNumberString(unescaped), let d = Double(normalized), d.isFinite {
        return .integer(max(0, min(5, clampedInt64(d.rounded()))))
    }
    return .empty

// 3. In FieldValue.parseGroupCSVCell (line 1274) and SpreadsheetBridgeCodec.resolveIncomingFieldValue (line 781):
// Only split on `;` for non-prose item kinds (e.g. `effectiveKind != .text && effectiveKind != .multilineText && effectiveKind != .codeBlock`), using `•` as the canonical separator for text/code groups.
```

### CURIO-073: planSpreadsheetUpsert binds duplicate column headers to the same field (allowing blank duplicate columns to erase values) and re-creates >80-char headers on every sync

- **Status:** `RESOLVED` in `v2.9.2` (Build `39`) — Regression-verified in `AuditWave2And3BugTests.swift` & live platform targets
- **Severity:** `Medium`
- **Primary Subsystem:** `CSV Handling`
- **Affected Subsystems:** `CSV Handling`, `Importing`, `Apple Shortcuts`
- **Target Module:** `CurioCore`
- **File:** `Packages/CurioCore/Sources/CurioCore/Codecs/SpreadsheetBridgeCodec.swift` (Lines `504-560`)
- **Symbol:** `public static func planSpreadsheetUpsert(data: Data, into collection: CollectionSchema, existingFields: [FieldDefinition], existingDocuments: [DocumentRecord], context: FormulaEvaluationContext, addNewColumns: Bool = true) throws -> SpreadsheetUpsertPlan`

#### Root Cause

In `SpreadsheetBridgeCodec.planSpreadsheetUpsert` (lines 505-560):
1. Duplicate headers in the incoming CSV/TSV (e.g. Google Contacts / bank exports with `Phone,Phone` or `Notes,Notes`): When `addNewColumns == true`, the first `Phone` column creates a `FieldDefinition` named `"Phone"` and appends it to `workingFields`. The second `Phone` column then matches `workingFields.first(...)` (line 526) instead of deduplicating as `"Phone (2)"` (unlike `importCSVAsNewCollection` at CSVAndJSONCodec.swift:268-272). During row upsert (line 646), if the first `Phone` cell has `"+1-555-0100"` and the second `Phone` cell is blank `""`, the second binding overwrites `existing.values[field.id]` with `.empty`, erasing the first column's value!
2. 80-character header truncation mismatch: Line 526 compares `clean` (untruncated, e.g. 95 chars) against `workingFields`, while line 546 creates `newField` with `name: String(clean.prefix(80))`. On every subsequent sync of the exact same spreadsheet, the 95-char header fails `caseInsensitiveCompare` against the 80-char field name and creates another identical 80-char duplicate field!

#### Reproduction Scenario

1. Sync a CSV containing `Title,Phone,Phone\nAlice,+1-555-0100,` into an existing collection twice, or sync a CSV with a 90-character survey question header twice.
2. On the first CSV, Alice's `Phone` value is erased on update (or only 1 `Phone` field exists instead of `Phone` and `Phone (2)`); on the 90-character header CSV, a duplicate 80-character field is added to the schema on every sync.

#### Concrete Fix

```swift
var claimedFieldIDs = Set<UUID>()
for (colIdx, rawH) in rawHeaders.enumerated() {
    let unescapedH = FieldValue.stripFormulaEscapePrefix(
        rawH.replacingOccurrences(of: "\u{FEFF}", with: "").trimmingCharacters(in: .whitespacesAndNewlines)
    )
    let clean = String(unescapedH.prefix(80)).trimmingCharacters(in: .whitespacesAndNewlines)
    let normalized = clean.lowercased().replacingOccurrences(of: "_", with: " ")
    // ... shortID / uuid / pinned / empty checks ...
    if let match = workingFields.first(where: { !claimedFieldIDs.contains($0.id) && $0.name.caseInsensitiveCompare(clean) == .orderedSame }) {
        claimedFieldIDs.insert(match.id)
        if match.kind.isComputed || match.kind == .secret || (match.kind == .group && match.configuration.groupItemKind == .secret) {
            bindings.append(.ignored)
        } else {
            bindings.append(.field(match))
        }
    } else if addNewColumns {
        var candidateName = clean
        var dupIdx = 2
        while workingFields.contains(where: { $0.name.caseInsensitiveCompare(candidateName) == .orderedSame }) {
            let suffix = " (\(dupIdx))"
            candidateName = String(clean.prefix(max(1, 80 - suffix.count))) + suffix
            dupIdx += 1
        }
        // create newField with `name: candidateName`, insert `newField.id` into `claimedFieldIDs`
    }
}
```

### CURIO-074: Quick Recipes clipboard parser misclassifies RFC-4180 quoted-header CSVs and semicolon CSVs as plain lines, creating garbage documents

- **Status:** `RESOLVED` in `v2.9.2` (Build `39`) — Regression-verified in `AuditWave2And3BugTests.swift` & live platform targets
- **Severity:** `Medium`
- **Primary Subsystem:** `CSV Handling`
- **Affected Subsystems:** `CSV Handling`, `Importing`, `Apple Shortcuts`
- **Target Module:** `CurioCore`
- **File:** `Packages/CurioCore/Sources/CurioCore/Automation/CurioShortcutsBridge.swift` (Lines `805-839`)
- **Symbol:** `public static func parseKeyValueOrDelimitedClipboard(_ rawClipboard: String, targetFields: [FieldDefinition] = []) -> ParsedClipboardBatch`

#### Root Cause

In `QuickRecipeEngine.parseKeyValueOrDelimitedClipboard` (lines 809-818), `commaHeaders` splits `firstLine` naively on `,` (`firstLine.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }`) without stripping surrounding RFC-4180 quotes `"` and without recognizing `;`-delimited CSV headers. When `targetFields` is non-empty (importing into any existing collection), quoted headers like `"Title","Author","Pages"` produce `"\"Title\""`, which fails `caseInsensitiveCompare("Title")` against `targetFields`. Thus `matchesSchemaHeaders` is `false`, falling through to `.plainLines` (line 875) and creating garbage documents whose titles are literally the raw CSV lines `"\"Title\",\"Author\",\"Pages\""` and `"\"Dune\",\"Frank Herbert\",\"412\""`! Conversely, if a pasted TSV has unrecognized headers, `parseKeyValueOrDelimitedClipboard` returns `.tabularRows` (previewing N detected rows in the modal), after which `ParsedClipboardBatch.buildDocuments` (lines 749-760) drops every unrecognized column and inserts 0 documents.

#### Reproduction Scenario

1. Open a Books collection (`Title`, `Author`, `Pages`), open Quick Recipes -> 'Import Clipboard Key=Value / Table', and paste `"Title","Author","Pages"\n"Dune","Frank Herbert","412"`.
2. Run the recipe.
3. Instead of 1 structured `Dune` book, Curio creates 2 documents titled `"Title","Author","Pages"` and `"Dune","Frank Herbert","412"` with blank `Author` and `Pages`.

#### Concrete Fix

```swift
// In QuickRecipeEngine.parseKeyValueOrDelimitedClipboard (lines 806-839), parse header tokens via SpreadsheetBridgeCodec.parseDelimitedRows:
if nonEmptyLines.count >= 2,
   let parsedRows = try? SpreadsheetBridgeCodec.parseDelimitedRows(Data(trimmed.utf8)),
   parsedRows.count >= 2,
   parsedRows[0].count >= 2 {
    let headers = parsedRows[0].map {
        FieldValue.stripFormulaEscapePrefix($0.trimmingCharacters(in: .whitespacesAndNewlines))
    }
    let firstRaw = nonEmptyLines[0]
    let hasExplicitTabs = firstRaw.contains("\t")
    let schemaHits = headers.filter { h in
        !h.isEmpty && targetFields.contains { $0.name.caseInsensitiveCompare(h) == .orderedSame }
    }.count
    let looksTabular = hasExplicitTabs || (targetFields.isEmpty ? (!firstRaw.contains(": ") && !firstRaw.contains(" = ")) : schemaHits >= 1)
    if looksTabular && (targetFields.isEmpty || schemaHits >= 1) {
        // build rowDicts (deduplicating identical headers and mapping `Pinned`/`Favorite` in buildDocuments)
    }
}
```

### CURIO-075: escapeMarkdownCell leaves backslashes before pipes unescaped (\| -> \\|) and misses standalone CR / Unicode line breaks, corrupting Markdown table columns and rows

- **Status:** `RESOLVED` in `v2.9.2` (Build `39`) — Regression-verified in `AuditWave2And3BugTests.swift` & live platform targets
- **Severity:** `Medium`
- **Primary Subsystem:** `CSV Handling`
- **Affected Subsystems:** `CSV Handling`, `Exporting`, `Apple Shortcuts`
- **Target Module:** `CurioCore`
- **File:** `Packages/CurioCore/Sources/CurioCore/Codecs/SpreadsheetBridgeCodec.swift` (Lines `291-296`)
- **Symbol:** `private static func escapeMarkdownCell(_ raw: String) -> String`

#### Root Cause

`SpreadsheetBridgeCodec.escapeMarkdownCell` (lines 291-296) replaces `"|"` with `"\\|"` without first escaping `"\\"`, and only replaces `"\r\n"` and `"\n"` while omitting standalone `"\r"` and Unicode line/paragraph separators (`"\u{2028}"`, `"\u{2029}"`). When a cell (such as a `.codeBlock`, regex, or shell snippet) contains `foo\|bar`, `.replacingOccurrences(of: "|", with: "\\|")` produces `foo\\|bar`—an escaped literal backslash followed by an unescaped pipe `|`, which GFM/Obsidian/Notion Markdown parsers treat as a column boundary, splitting the row into extra misaligned columns! Similarly, a trailing `\r` splits the Markdown table row across lines.

#### Reproduction Scenario

1. Create a document with a Code Block or Text field containing `a\|b` or `line1\rline2`.
2. Export the collection as Markdown Table (via Export Collection -> Markdown, Collection Share button, or Apple Shortcuts 'Export Collection to Spreadsheet' with Markdown format).
3. Render the Markdown table in GitHub, Obsidian, or Notion: `a\\|b` splits the cell into two table columns and `\r` breaks the table row.

#### Concrete Fix

```swift
private static func escapeMarkdownCell(_ raw: String) -> String {
    raw
        .replacingOccurrences(of: "\\", with: "\\\\")
        .replacingOccurrences(of: "|", with: "\\|")
        .replacingOccurrences(of: "\r\n", with: " ")
        .replacingOccurrences(of: "\n", with: " ")
        .replacingOccurrences(of: "\r", with: " ")
        .replacingOccurrences(of: "\u{2028}", with: " ")
        .replacingOccurrences(of: "\u{2029}", with: " ")
}
```

### CURIO-076: macOS Spreadsheet actions and Settings subpage read/overwrite hidden background collection when viewing Pinned or fail against fallback collection

- **Status:** `RESOLVED` in `v2.9.2` (Build `39`) — Regression-verified in `AuditWave2And3BugTests.swift` & live platform targets
- **Severity:** `Medium`
- **Primary Subsystem:** `CSV Handling`
- **Affected Subsystems:** `CSV Handling`, `Importing`, `Exporting`
- **Target Module:** `Curio`
- **File:** `Curio/Views/Modals/SettingsModalSheet.swift` (Lines `836-885`)
- **Symbol:** `var spreadsheetsAndExportSubpage: some View`

#### Root Cause

Two target-collection mismatches on macOS:
1. In `WorkspaceStore.openPinnedPage` (WorkspaceStore.swift:1049-1070), `showingFavoritesOnly` is set to `true` without clearing `selectedCollectionID`, and `WorkspaceStore.activeCollection` (WorkspaceStore.swift:626-629) returns `collections.first { $0.id == selectedCollectionID }` without checking `!showingFavoritesOnly`. Consequently, while the user is viewing the **Pinned** page (`showingFavoritesOnly == true`), `File -> Export CSV…` (Shift-Command-E), `File -> Sync CSV into Collection…`, `Edit -> Copy Table` (Shift-Command-C), and `Edit -> Paste Spreadsheet Rows` (Option-Command-V) remain enabled and silently export or **overwrite/upsert into** whichever collection was selected before opening Pinned!
2. In `SettingsModalSheet.spreadsheetsAndExportSubpage` (line 837), `let activeCol = store.activeCollection ?? store.collections.first` falls back to `store.collections.first` (even if locked!) to label the section header and enable the `Copy`, `Paste`, `Sync…`, and `Export…` buttons, whereas `Copy` (`copyActiveCollectionAsTSVToClipboard`), `Paste` (`pasteSpreadsheetRowsFromClipboard`), and `Sync…` (`syncSpreadsheetFileIntoActiveCollection`) all check `store.activeCollection` (failing when `selectedCollectionID == nil`), and `Export…` silently no-ops if `collections.first` is locked.

#### Reproduction Scenario

1. Select Collection A ('Books') in the macOS sidebar, then click 'Pinned' in the sidebar so the workspace displays Pinned items.
2. Press Option-Command-V (Paste Spreadsheet Rows) or Shift-Command-C (Copy Table).
3. Instead of being disabled on Pinned (or operating on Pinned), Curio silently mutates or copies the hidden 'Books' collection in the background!

#### Concrete Fix

```swift
// 1. In WorkspaceStore.swift (lines 626-629), scope `activeCollection` to non-Pinned collection views (or add `activeSpreadsheetCollection`):
public var activeSpreadsheetCollection: CollectionSchema? {
    guard !showingFavoritesOnly, let col = activeCollection, isCollectionUnlocked(col) else { return nil }
    return col
}
// Use `store.activeSpreadsheetCollection` in `copyActiveCollectionAsTSVToClipboard`, `pasteSpreadsheetRowsFromClipboard`, `syncSpreadsheetFileIntoActiveCollection`, `exportActiveCollectionCSV`, `CurioApp.swift` menu `.disabled(...)` predicates, and `SettingsModalSheet.spreadsheetsAndExportSubpage` (`let activeCol = store.activeSpreadsheetCollection ?? store.userCollections.first(where: { store.isCollectionUnlocked($0) })`, passing `activeCol.id` explicitly to copy/paste/sync/export).
```

---

## 5.4 Low Severity Findings (5)

### CURIO-077: ASCII-Only Export Filename Sanitization Collapses Non-Latin / Unicode Names to Underscores ('__.csv') and documentJSONString Allows Fields Named 'id'/'shortID' to Overwrite Metadata

- **Status:** `RESOLVED` in `v2.9.2` (Build `39`) — Regression-verified in `AuditWave2And3BugTests.swift` & live platform targets
- **Severity:** `Low`
- **Primary Subsystem:** `Exporting`
- **Affected Subsystems:** `Exporting`, `CSV Handling`, `Apple Shortcuts`
- **Target Module:** `CurioCore`
- **File:** `Packages/CurioCore/Sources/CurioCore/Store/CurioVaultSessionStore.swift` (Lines `1015-1037`)
- **Symbol:** `public func exportCollectionTable(collectionID: UUID, format: SpreadsheetExportFormat, documentsOverride: [DocumentRecord]? = nil) -> (filename: String, mimeType: String, content: String)?`

#### Root Cause

In CurioVaultSessionStore.swift:1035 (`exportCollectionTable`) and Curio/Views/VaultMediaAndSearchPillViews.swift:70 (`exportSingleDocument`), filenames are sanitized with the ASCII-only regex `replacingOccurrences(of: "[^A-Za-z0-9_-]", with: "_", options: .regularExpression)` (and `MobileSearchTabView.sanitizedExportBaseName` at MobilePinnedAndNewCollectionViews.swift:1198 uses `[^A-Za-z0-9._ -]+`). Any Japanese, Chinese, Korean, Cyrillic, Arabic, or accented collection/document name (e.g. `"読書"`, `"Фильмы"`, `"订阅"`) collapses entirely to underscores (`"__.csv"`, `"______.json"`), and an empty collection name produces a hidden dotfile (`".csv"`). On iOS Search Tab exports (`MobilePinnedAndNewCollectionViews.swift:1211`), two different 2-character CJK collections both resolve to `tmp/CurioExports/__.csv` and overwrite each other on disk. Additionally, in `CurioVaultSessionStore.documentJSONString` (`lines 1572-1589`), document field values are written directly into the top-level `dict[field.name]` dictionary after setting `dict["id"]`, `dict["shortID"]`, and `dict["collection"]`, allowing any user/CSV column named `id`, `shortID`, or `collection` to clobber the document's canonical metadata keys.

#### Reproduction Scenario

1. Create two collections named `読書` and `映画` with distinct documents.
2. Export `読書` to CSV (via Settings, Apple Shortcuts 'Export Collection to Spreadsheet', or iOS Search tab Export Collection).
3. Observe that the exported filename is `__.csv` instead of `読書.csv`, and exporting `映画` on iOS writes to the identical `tmp/CurioExports/__.csv` path.

#### Concrete Fix

```swift
public static func sanitizedExportFilenameBase(_ raw: String, fallback: String = "Curio-Export") -> String {
    let precomposed = raw.precomposedStringWithCanonicalMapping
        .trimmingCharacters(in: .whitespacesAndNewlines)
    let stripped = precomposed.replacingOccurrences(
        of: #"[^\p{L}\p{N}\p{M}._ -]+"#,
        with: "_",
        options: .regularExpression
    )
    let collapsed = stripped
        .replacingOccurrences(of: #"_+"#, with: "_", options: .regularExpression)
        .trimmingCharacters(in: CharacterSet(charactersIn: " ._-"))
    guard !collapsed.isEmpty else { return fallback }
    return String(collapsed.prefix(80))
}
// In CurioVaultSessionStore.exportCollectionTable (line 1035):
let safeName = Self.sanitizedExportFilenameBase(col.name, fallback: "Collection-\(col.shortcutsAliasCode)")
return ("\(safeName).\(format.fileExtension)", format.mimeType, exported)

// And in `CurioVaultSessionStore.documentJSONString` (`lines 1572-1589`), nest user field values under `dict["fields"] = fieldsObj` (or write canonical `id`/`shortID`/`collection` keys after user fields / into reserved metadata keys) so user column names cannot overwrite document identifiers.
```

### CURIO-078: iOS SpreadsheetsImportExportSettingsPage .fileExporter hardcodes UTType.data instead of format-specific CSV/TSV/Markdown/JSON content types

- **Status:** `RESOLVED` in `v2.9.2` (Build `39`) — Regression-verified in `AuditWave2And3BugTests.swift` & live platform targets
- **Severity:** `Low`
- **Primary Subsystem:** `CSV Handling`
- **Affected Subsystems:** `CSV Handling`, `Exporting`
- **Target Module:** `CurioiOS`
- **File:** `CurioiOS/Views/MobileSyncAndSettingsViews.swift` (Lines `1005-1212`)
- **Symbol:** `struct SpreadsheetsImportExportSettingsPage: View`

#### Root Cause

In `CurioiOS/Views/MobileSyncAndSettingsViews.swift` (lines 1005-1016 and 1200-1205), `ExportBinaryFileDocument` declares `readableContentTypes: [UTType] { [.data, .plainText, .json] }` (omitting `.commaSeparatedText` and `.tabSeparatedText`), and `.fileExporter` hardcodes `contentType: .data` (`public.data`) for all exports—CSV, TSV, Markdown, JSON, and `.curioarchive`. On iOS/iPadOS `UIDocumentPickerViewController`, exporting under `UTType.data` tags the saved item as generic binary data rather than `public.comma-separated-values-text` or `public.tab-separated-values-text`, degrading Files/Share/Numbers type recognition and extension handling.

#### Reproduction Scenario

1. On iPhone or iPad, open Settings -> Spreadsheets, Import & Export.
2. Select Export Format = CSV (or TSV) and tap 'Export Collection…'.
3. `UIDocumentPickerViewController` is invoked with `UTType.data` instead of `.commaSeparatedText` (`.csv`) or `.tabSeparatedText` (`.tsv`).

#### Concrete Fix

```swift
struct ExportBinaryFileDocument: FileDocument {
    static var readableContentTypes: [UTType] {
        [.commaSeparatedText, .tabSeparatedText, .plainText, .json, .data]
    }
    static var writableContentTypes: [UTType] {
        [UTType("com.curiodb.archive"), .commaSeparatedText, .tabSeparatedText, .plainText, .json, .data].compactMap { $0 }
    }
    var data: Data
    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws {
        self.data = configuration.file.regularFileContents ?? Data()
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

// Track `@State private var exportedContentType: UTType = .commaSeparatedText` in `SpreadsheetsImportExportSettingsPage`, set it per `selectedExportFormat` (`.commaSeparatedText` for CSV, `.tabSeparatedText` for TSV, `.plainText` for Markdown, `.json` for JSON, `UTType("com.curiodb.archive") ?? .data` for encrypted backups), and pass `contentType: exportedContentType` to `.fileExporter`.
```

### CURIO-079: iOS Collection & Document Share Actions Ignore Active Search/Sort Filters and Concatenate Raw Internal JSON Payloads Alongside Human-Readable Summaries

- **Status:** `RESOLVED` in `v2.9.2` (Build `39`) — Regression-verified in `AuditWave2And3BugTests.swift` & live platform targets
- **Severity:** `Low`
- **Primary Subsystem:** `Exporting`
- **Affected Subsystems:** `Exporting`, `CSV Handling`
- **Target Module:** `CurioiOS`
- **File:** `CurioiOS/Views/CurioiOSRootView.swift` (Lines `1470-1474`)
- **Symbol:** `struct MobileCollectionDetailScreen: View`

#### Root Cause

Two export mismatches occur in iOS sharing flows inside `CurioiOSRootView.swift` and `MobilePinnedAndNewCollectionViews.swift`:
1. Unlike macOS `WorkspaceStore.exportCollectionTable(collectionID:format:useVisibleFilter: true)` (WorkspaceStore.swift:2018-2027), which forwards `visibleDocuments(in:)` as `documentsOverride`, `MobileWorkspaceStore.exportCollectionTable` (MobileWorkspaceStore.swift:1172-1177) accepts no `documentsOverride`, and `MobileCollectionDetailScreen`'s Share Collection action (`CurioiOSRootView.swift:1471, 1650`) exports the entire unfiltered, unsorted collection—ignoring the user's active `searchText`, `activeSortFieldID`, and `sortAscending` (exposing rows the user filtered out before tapping Share).
2. Document swipe/context-menu Share actions in `CurioiOSRootView.swift` (lines 549, 837, 911, 1161, 1181, 1854, 1872, 2043, 2108, 2144) and `MobilePinnedAndNewCollectionViews.swift` (lines 343, 403, 420) pass TWO raw `String` items `[store.formattedDocumentSummaryText(for: doc), store.documentJSONString(for: doc)]` to `UIActivityViewController` (unlike `MobileDocumentDetailView` lines 565/604 and `MobileSearchTabView` line 1104, which pass only `[store.formattedDocumentSummaryText(for: doc)]`), causing Messages, Mail, Notes, and Copy to paste a raw internal UUID/JSON dump directly beneath every shared summary.

#### Reproduction Scenario

1. On iPhone/iPad, open a collection of 20 documents, type a search query filtering down to 2 documents (or sort by Rating Descending), and tap the toolbar Share button: the shared Markdown table exports all 20 unfiltered documents in default creation order.
2. Swipe left on any document row in a collection or Pinned list and tap 'Share', then choose Copy or Messages: both the human-readable summary AND a raw `{"id": "...", "shortID": "..."}` JSON block are pasted together.

#### Concrete Fix

```swift
// 1. In MobileWorkspaceStore.swift:1172-1177, accept `documentsOverride: [DocumentRecord]? = nil`:
public func exportCollectionTable(
    collectionID: UUID,
    format: SpreadsheetExportFormat,
    documentsOverride: [DocumentRecord]? = nil
) -> (filename: String, mimeType: String, content: String)? {
    coreStore.exportCollectionTable(collectionID: collectionID, format: format, documentsOverride: documentsOverride)
}

// 2. Extract `visibleDocuments(for col: CollectionSchema) -> [DocumentRecord]` in `MobileCollectionDetailScreen` and pass `documentsOverride: visibleDocuments(for: col)` in `onShareCollection` (CurioiOSRootView.swift:1471, 1650).

// 3. Pass `[store.formattedDocumentSummaryText(for: target)]` to `MobileSharePayload` for 'Share Document…' (reserving JSON export for the dedicated 'Export Document -> JSON (.json)' and 'Copy JSON' actions).
```

### CURIO-080: ShareSheetDocumentBridge.buildMappedFieldValue Injects Untyped .text Values Into Numeric, Currency, and Computed Columns on Parse Failure

- **Status:** `RESOLVED` in `v2.9.2` (Build `39`) — Regression-verified in `AuditWave2And3BugTests.swift` & live platform targets
- **Severity:** `Low`
- **Primary Subsystem:** `Importing`
- **Affected Subsystems:** `Importing`
- **Target Module:** `CurioCore`
- **File:** `Packages/CurioCore/Sources/CurioCore/WebClips/ShareSheetDocumentBridge.swift` (Lines `1065-1138`)
- **Symbol:** `private func buildMappedFieldValue(for field: FieldDefinition, from slots: [ShareInputSlotKind], inputs: ShareIncomingInputBundle, draftID: UUID) -> FieldValue?`

#### Root Cause

`ShareTargetFieldDescriptor.accepts(_:)` (lines 204-208) allows mapping `.title`, `.selectedText`, and `.text` Share Sheet slots onto `.integer`, `.decimal`, `.currency`, and `.color` fields (and stale App Group `ShareTargetCollectionDescriptor` snapshots can also map slots to fields whose `FieldKind` was subsequently changed in the main app to `.date`, `.checkbox`, `.rating`, `.documentReference`, or computed `.formula`/`.summary`). In `CurioVaultSessionStore.buildMappedFieldValue` (lines 1134-1137), the `default:` branch runs `let parsed = FieldValue.parseCSVCell(combined, as: field.kind)` and returns `parsed.isEmpty ? .text(combined) : parsed`. Because `SQLiteDatabase.encodeValueRow` encodes `FieldValue` strictly by enum case rather than `FieldDefinition.kind`, any non-parseable shared text (such as `"$19.99 / mo"` or `"Free"` mapped to an `.integer` / `.currency` column) persists a `value_tag = 'text'` row inside a numeric/currency/computed column — violating field type invariants (unlike lines 1103-1106 in the same method, which properly discard `parsed.isEmpty` for `.group` items).

#### Reproduction Scenario

1. Create a collection with a `Price` (`.currency` or `.integer`) field.
2. Share selected text `"Contact sales for pricing"` via the Curio Share Sheet, map `Selected Text` to `Price`, and tap Save.
3. Return to Curio: `ingestShareDocumentDraft` calls `buildMappedFieldValue`, `parseCSVCell` returns `.empty`, and line 1136 persists `.text("Contact sales for pricing")` (`value_tag = 'text'`) directly into the `.currency`/`.integer` field in SQLite.

#### Concrete Fix

Skip computed/relationship fields (`!field.kind.isComputed`) in `ingestShareDocumentDraft` (line 923), and return `nil` instead of `.text(combined)` when `FieldValue.parseCSVCell(combined, as: field.kind)` returns `.empty` in `buildMappedFieldValue` (lines 1134-1137):

```swift
default:
    guard !field.kind.isComputed,
          field.kind != .documentReference,
          field.kind != .documents else {
        return nil
    }
    let parsed = FieldValue.parseCSVCell(combined, as: field.kind)
    return parsed.isEmpty ? nil : parsed
}
```

### CURIO-081: iOS onOpenURL Retains Uncleaned .curioarchive Copies in Documents/Inbox and Drops Incoming .json / .csv Files

- **Status:** `RESOLVED` in `v2.9.2` (Build `39`) — Regression-verified in `AuditWave2And3BugTests.swift` & live platform targets
- **Severity:** `Low`
- **Primary Subsystem:** `Importing`
- **Affected Subsystems:** `Importing`, `CSV Handling`
- **Target Module:** `CurioiOS`
- **File:** `CurioiOS/ViewModels/MobileWorkspaceStore.swift` (Lines `1435-1453`)
- **Symbol:** `public func handleIncomingURL(_ url: URL)`

#### Root Cause

`CurioiOS/Info.plist` sets `LSSupportsOpeningDocumentsInPlace` to `<false/>` (lines 57-58). On iOS/iPadOS, whenever a user opens a `.curioarchive` file from Mail, AirDrop, Safari, or the Files app, the system copies the full archive into `<AppSandbox>/Documents/Inbox/<filename>.curioarchive` before invoking `.onOpenURL` -> `MobileWorkspaceStore.handleIncomingURL(_:)` (lines 1435-1453). `handleIncomingURL` loads `Data(contentsOf: url)` into memory (line 1440) and returns without ever deleting the temporary copy when `url` resides inside `Documents/Inbox`, permanently leaking multi-megabyte backup files inside the app container's `Documents/Inbox/` directory on every external restore. Additionally, both `MobileWorkspaceStore.handleIncomingURL` (line 1436) and `WorkspaceStore.handleIncomingURL` (`Curio/ViewModels/WorkspaceStore.swift:1206`) check only `url.pathExtension.lowercased() == "curioarchive"`, silently dropping `.json` workspace archives and `.csv`/`.tsv` files delivered to `onOpenURL`.

#### Reproduction Scenario

1. AirDrop or tap "Open in Curio" on a 20 MB `.curioarchive` backup file on iPhone/iPad 3 times.
2. `LSSupportsOpeningDocumentsInPlace = false` creates `foo.curioarchive`, `foo-1.curioarchive`, and `foo-2.curioarchive` inside `<AppContainer>/Documents/Inbox/`.
3. `MobileWorkspaceStore.handleIncomingURL` reads each archive and never removes the `Documents/Inbox` file, permanently consuming 60 MB of app container storage.

#### Concrete Fix

Remove `Documents/Inbox/` copies in a `defer` block after reading `Data(contentsOf: url)` (when `url.standardizedFileURL.path` is inside the app's `Documents/Inbox` directory), and route `.json`, `.csv`, and `.tsv` file URLs in `handleIncomingURL` on both iOS and macOS:

```swift
if url.isFileURL {
    let ext = url.pathExtension.lowercased()
    let accessed = url.startAccessingSecurityScopedResource()
    defer {
        if accessed { url.stopAccessingSecurityScopedResource() }
        if let docsDir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first {
            let inboxPath = docsDir.appendingPathComponent("Inbox", isDirectory: true).standardizedFileURL.path
            let incomingPath = url.standardizedFileURL.path
            if incomingPath.hasPrefix(inboxPath + "/") {
                try? FileManager.default.removeItem(at: url)
            }
        }
    }
    if ext == "curioarchive" || ext == "json" {
        // decode & restore workspace archive...
        return
    } else if ext == "csv" || ext == "tsv" {
        _ = importCSVFile(from: url)
        return
    }
}
```

---

## 6. Subsystem Cross-Reference Index

### `API`
- **Primary Findings (18):** `CURIO-001`, `CURIO-012`, `CURIO-013`, `CURIO-014`, `CURIO-015`, `CURIO-022`, `CURIO-023`, `CURIO-024`, `CURIO-026`, `CURIO-027`, `CURIO-028`, `CURIO-053`, `CURIO-054`, `CURIO-055`, `CURIO-057`, `CURIO-058`, `CURIO-059`, `CURIO-060`
- **Cross-Boundary Findings Affecting `API` (20):** `CURIO-002`, `CURIO-007`, `CURIO-008`, `CURIO-010`, `CURIO-016`, `CURIO-017`, `CURIO-018`, `CURIO-020`, `CURIO-025`, `CURIO-029`, `CURIO-032`, `CURIO-033`, `CURIO-039`, `CURIO-044`, `CURIO-048`, `CURIO-049`, `CURIO-052`, `CURIO-056`, `CURIO-062`, `CURIO-064`

### `Importing`
- **Primary Findings (20):** `CURIO-004`, `CURIO-005`, `CURIO-006`, `CURIO-007`, `CURIO-008`, `CURIO-016`, `CURIO-017`, `CURIO-018`, `CURIO-019`, `CURIO-020`, `CURIO-021`, `CURIO-025`, `CURIO-042`, `CURIO-043`, `CURIO-044`, `CURIO-061`, `CURIO-062`, `CURIO-063`, `CURIO-080`, `CURIO-081`
- **Cross-Boundary Findings Affecting `Importing` (34):** `CURIO-001`, `CURIO-002`, `CURIO-003`, `CURIO-011`, `CURIO-014`, `CURIO-015`, `CURIO-026`, `CURIO-027`, `CURIO-028`, `CURIO-032`, `CURIO-033`, `CURIO-036`, `CURIO-039`, `CURIO-041`, `CURIO-045`, `CURIO-046`, `CURIO-047`, `CURIO-048`, `CURIO-049`, `CURIO-050`, `CURIO-051`, `CURIO-052`, `CURIO-053`, `CURIO-054`, `CURIO-056`, `CURIO-058`, `CURIO-059`, `CURIO-060`, `CURIO-065`, `CURIO-071`, `CURIO-072`, `CURIO-073`, `CURIO-074`, `CURIO-076`

### `Exporting`
- **Primary Findings (14):** `CURIO-002`, `CURIO-003`, `CURIO-030`, `CURIO-031`, `CURIO-032`, `CURIO-033`, `CURIO-037`, `CURIO-064`, `CURIO-065`, `CURIO-066`, `CURIO-067`, `CURIO-068`, `CURIO-077`, `CURIO-079`
- **Cross-Boundary Findings Affecting `Exporting` (23):** `CURIO-004`, `CURIO-005`, `CURIO-006`, `CURIO-009`, `CURIO-010`, `CURIO-020`, `CURIO-021`, `CURIO-025`, `CURIO-029`, `CURIO-034`, `CURIO-035`, `CURIO-036`, `CURIO-045`, `CURIO-046`, `CURIO-047`, `CURIO-049`, `CURIO-051`, `CURIO-052`, `CURIO-056`, `CURIO-072`, `CURIO-075`, `CURIO-076`, `CURIO-078`

### `Apple Shortcuts`
- **Primary Findings (13):** `CURIO-009`, `CURIO-010`, `CURIO-029`, `CURIO-034`, `CURIO-035`, `CURIO-036`, `CURIO-038`, `CURIO-039`, `CURIO-040`, `CURIO-041`, `CURIO-056`, `CURIO-069`, `CURIO-070`
- **Cross-Boundary Findings Affecting `Apple Shortcuts` (27):** `CURIO-001`, `CURIO-011`, `CURIO-017`, `CURIO-028`, `CURIO-033`, `CURIO-037`, `CURIO-042`, `CURIO-043`, `CURIO-044`, `CURIO-045`, `CURIO-046`, `CURIO-048`, `CURIO-049`, `CURIO-050`, `CURIO-051`, `CURIO-052`, `CURIO-053`, `CURIO-054`, `CURIO-055`, `CURIO-060`, `CURIO-061`, `CURIO-064`, `CURIO-065`, `CURIO-073`, `CURIO-074`, `CURIO-075`, `CURIO-077`

### `CSV Handling`
- **Primary Findings (16):** `CURIO-011`, `CURIO-045`, `CURIO-046`, `CURIO-047`, `CURIO-048`, `CURIO-049`, `CURIO-050`, `CURIO-051`, `CURIO-052`, `CURIO-071`, `CURIO-072`, `CURIO-073`, `CURIO-074`, `CURIO-075`, `CURIO-076`, `CURIO-078`
- **Cross-Boundary Findings Affecting `CSV Handling` (20):** `CURIO-001`, `CURIO-002`, `CURIO-007`, `CURIO-008`, `CURIO-014`, `CURIO-017`, `CURIO-031`, `CURIO-033`, `CURIO-036`, `CURIO-039`, `CURIO-041`, `CURIO-042`, `CURIO-043`, `CURIO-044`, `CURIO-061`, `CURIO-063`, `CURIO-064`, `CURIO-077`, `CURIO-079`, `CURIO-081`

---

## Newly Generated Critical & High Bug Test Suites (Phase 4)

The following isolated test files were generated in parallel (without modifying any existing production source files) to target and reproduce the `Critical` and `High` findings above:

- **`Packages/CurioCore/Tests/CurioCoreTests/AuditAPIBugTests.swift`** (*API*)
  - **Targeted Findings**: `CURIO-001`, `CURIO-012`, `CURIO-013`, `CURIO-014`, `CURIO-015`, `CURIO-022`, `CURIO-023`, `CURIO-024`, `CURIO-026`, `CURIO-027`, `CURIO-028`, `CURIO-002`, `CURIO-007`, `CURIO-008`, `CURIO-010`, `CURIO-017`, `CURIO-018`, `CURIO-020`, `CURIO-025`, `CURIO-032`, `CURIO-033`, `CURIO-039`, `CURIO-044`, `CURIO-048`, `CURIO-049`, `CURIO-052`
  - **Test Functions**: `curio001_secureFetchFailsFastOnOversizedContentLengthHeader`, `curio001_secureFetchCancelsChunkedStreamAt15MBBoundary`, `curio012_watchSyncDeferredCursorCommitAndPayloadCeiling`, `curio013_cloudKitPartialFailureZoneRecoveryRetryBackoffAndTokenSafety`, `curio014_ssrfBlocklistGapsAndFailClosedDNSResolution`, `curio015_blockedSSRFAndDowngradeRedirectsMustThrowInsteadOfReturning3xx`, `curio015_redirectDelegateStripsCrossPortHeadersAndCrossOriginQuerySecrets`, `curio022_localPeerSyncEnforcesBoundedConnectionAndReadTimeout`, `curio023_multiPeerLANSyncDoesNotSkipOfflineThirdPeerOrPrematurelyCommitCursor`, `curio024_offlineUnlinkDurablyPersistsEpochRotationsAcrossRelaunch`, `curio026_workerProxyAuthRateLimitAndClientBearerAndTMDBRoute`, `curio027_byokAndCustomProxyQueriesNeverLeakToDefaultWorkersOrCascadeOn429`, `curio028_artworkResolutionHonorsTaskCancellationWithoutCascadingFallbacks`, `curio028_brandLogoSearchGatedByExplicitProviderPolicy`, `curio002_archiveRestoreSyncHLCMergeAndDecompressed25MBBarrier`, `curio007_008_shareSpoolPreCommitWipeOnLockedVaultAndPixelBombGuard`, `curio017_failOpenVaultKeyResolutionWritesPlaintextMediaForLockedCollection`, `curio010_shortcutsBiometricsRAMOnlyOrderAndBackgroundUnlockRetention`, `curio018_020_syncedMediaIntegrityAndSharedSmallBlobDeletion`, `curio032_033_044_048_049_052_apiExportAndDataBridgeEdgeCases`, `curio024_workspaceStoreOfflineUnlinkLosesEpochRotations`, `curio025_workspaceStoreResolvesBlindMailboxBookmarkDataAcrossMovesAndRelaunch`, `curio039_coldLaunchCurioProStoreEntitlementRace`
  - **Verification**: Verified `swift test --package-path Packages/CurioCore --scratch-path /tmp/curio-audit-spm-api --filter AuditAPIBugTests` under Swift 6 strict concurrency: 20 tests in 1 suite passed in 5.975 seconds (exit code 0) with 63 deterministic known issues recorded at runtime via `withKnownIssue`. Verified `swiftc -parse CurioTests/AuditAPIAppBugTests.swift` (exit code 0), removed `/tmp/curio-audit-spm-api`, and confirmed `bash scripts/check_constraints.sh --fast` passed all floor-guard, secret, architecture, dependency, file-size, security, watch-privacy, and App Store compliance checks with zero modifications to existing source or test files.
- **`CurioTests/AuditAPIAppBugTests.swift`** (*API*)
  - **Targeted Findings**: `CURIO-001`, `CURIO-012`, `CURIO-013`, `CURIO-014`, `CURIO-015`, `CURIO-022`, `CURIO-023`, `CURIO-024`, `CURIO-026`, `CURIO-027`, `CURIO-028`, `CURIO-002`, `CURIO-007`, `CURIO-008`, `CURIO-010`, `CURIO-017`, `CURIO-018`, `CURIO-020`, `CURIO-025`, `CURIO-032`, `CURIO-033`, `CURIO-039`, `CURIO-044`, `CURIO-048`, `CURIO-049`, `CURIO-052`
  - **Test Functions**: `curio001_secureFetchFailsFastOnOversizedContentLengthHeader`, `curio001_secureFetchCancelsChunkedStreamAt15MBBoundary`, `curio012_watchSyncDeferredCursorCommitAndPayloadCeiling`, `curio013_cloudKitPartialFailureZoneRecoveryRetryBackoffAndTokenSafety`, `curio014_ssrfBlocklistGapsAndFailClosedDNSResolution`, `curio015_blockedSSRFAndDowngradeRedirectsMustThrowInsteadOfReturning3xx`, `curio015_redirectDelegateStripsCrossPortHeadersAndCrossOriginQuerySecrets`, `curio022_localPeerSyncEnforcesBoundedConnectionAndReadTimeout`, `curio023_multiPeerLANSyncDoesNotSkipOfflineThirdPeerOrPrematurelyCommitCursor`, `curio024_offlineUnlinkDurablyPersistsEpochRotationsAcrossRelaunch`, `curio026_workerProxyAuthRateLimitAndClientBearerAndTMDBRoute`, `curio027_byokAndCustomProxyQueriesNeverLeakToDefaultWorkersOrCascadeOn429`, `curio028_artworkResolutionHonorsTaskCancellationWithoutCascadingFallbacks`, `curio028_brandLogoSearchGatedByExplicitProviderPolicy`, `curio002_archiveRestoreSyncHLCMergeAndDecompressed25MBBarrier`, `curio007_008_shareSpoolPreCommitWipeOnLockedVaultAndPixelBombGuard`, `curio017_failOpenVaultKeyResolutionWritesPlaintextMediaForLockedCollection`, `curio010_shortcutsBiometricsRAMOnlyOrderAndBackgroundUnlockRetention`, `curio018_020_syncedMediaIntegrityAndSharedSmallBlobDeletion`, `curio032_033_044_048_049_052_apiExportAndDataBridgeEdgeCases`, `curio024_workspaceStoreOfflineUnlinkLosesEpochRotations`, `curio025_workspaceStoreResolvesBlindMailboxBookmarkDataAcrossMovesAndRelaunch`, `curio039_coldLaunchCurioProStoreEntitlementRace`
  - **Verification**: Verified `swift test --package-path Packages/CurioCore --scratch-path /tmp/curio-audit-spm-api --filter AuditAPIBugTests` under Swift 6 strict concurrency: 20 tests in 1 suite passed in 5.975 seconds (exit code 0) with 63 deterministic known issues recorded at runtime via `withKnownIssue`. Verified `swiftc -parse CurioTests/AuditAPIAppBugTests.swift` (exit code 0), removed `/tmp/curio-audit-spm-api`, and confirmed `bash scripts/check_constraints.sh --fast` passed all floor-guard, secret, architecture, dependency, file-size, security, watch-privacy, and App Store compliance checks with zero modifications to existing source or test files.
- **`Packages/CurioCore/Tests/CurioCoreTests/AuditImportingBugTests.swift`** (*Importing*)
  - **Targeted Findings**: `CURIO-004`, `CURIO-005`, `CURIO-006`, `CURIO-007`, `CURIO-008`, `CURIO-016`, `CURIO-017`, `CURIO-018`, `CURIO-019`, `CURIO-020`, `CURIO-021`, `CURIO-025`, `CURIO-042`, `CURIO-043`, `CURIO-044`, `CURIO-001`, `CURIO-002`, `CURIO-003`, `CURIO-011`, `CURIO-014`, `CURIO-015`, `CURIO-026`, `CURIO-027`, `CURIO-028`, `CURIO-032`, `CURIO-033`, `CURIO-036`, `CURIO-039`, `CURIO-041`, `CURIO-045`, `CURIO-046`, `CURIO-047`, `CURIO-048`, `CURIO-049`, `CURIO-050`, `CURIO-051`, `CURIO-052`
  - **Test Functions**: `curio004CrossDeviceArchiveRestoreRewrapsSecretsAndLockedMediaToLocalDEK`, `curio005BulkImportArchiveFreeTierCapDoesNotLeakTruncatedLockedMediaInPlaintext`, `curio006PlaintextArchiveCannotDowngradeLockedCollectionOrIndexCleartextFTS`, `curio007SpoolDrainPreservesPendingFilesOnVaultLockedFailureAndEnforcesShortcutsPolicy`, `curio008ShareExtensionDownsampleDimensionGuardAndCSVSpoolAmplification`, `curio016ShareExtensionImageFallbackEnforcesFileURLAndSecurityScope`, `curio017LockedCollectionImageImportFailsClosedWithoutWritingPlaintextMedia`, `curio018WriteIncomingSyncedMediaValidatesDigestExtensionAndImagePayload`, `curio019MultiFrameDimensionValidationAndMetadataStrippingFailClosed`, `curio020SharedContentAddressedMediaPreservedAndOrphanedPlaintextCleanedUp`, `curio021ArchiveRestoreHandlesSubCollectionSortOrderingAndOmittedLockedParent`, `curio025MacOSBlindMailboxPersistsAndResolvesSecurityScopedBookmark`, `curio042IntraBatchDuplicateRowDoesNotEmitDuplicateUUIDOrClobberWithStaleRow1`, `curio043UpsertSpreadsheetAtomicityForwardLinksAndDiffedHLCStamps`, `curio044CrossCollectionShortIDCollisionKeepsInMemoryAndSQLiteSynchronized`, `curio002EncryptedArchiveRestoreAbove25MBDecompressedAndPostRestoreHLCStamps`, `curio003RAMOnlyLockedBackupRestoreDoesNotWipeProtectedCollectionFields`, `curio011ImportSpreadsheetWithMidCellUnquotedQuotePreservesSubsequentRows`, `curio014And015NetworkBoundaryBlocklistAndRedirectSanitizationForImports`, `curio026To028WebImageImportAuthIsolationAndProviderGating`, `curio032And033And036ArchiveMediaPendingRemoteURLMoveAndReciprocalPolicy`, `curio041And051DateImportLocalizedDateTimeAndTwoDigitYearParsing`, `curio045To052SpreadsheetAndKeyValueImportRegressions`, `curio001And039StreamingImportBoundsAndColdLaunchCSVSpoolEntitlementRace`, `curio025WorkspaceStoreSynchronizeResolvesBlindMailboxBookmarkData`, `curio039ColdLaunchAppStoreProEntitlementCachePreventsCSVSpoolTruncation`
  - **Verification**: Ran `swift test --package-path Packages/CurioCore --scratch-path /tmp/curio-audit-spm-importing --filter AuditImportingBugTests`: compiled cleanly under Swift 6.0 and passed all 24 tests in `AuditImportingBugTests` in 0.80s (recording 71 `withKnownIssue` reproductions with 0 unexpected failures). Verified `CurioTests/AuditImportingAppBugTests.swift` via `xcrun swiftc -typecheck -swift-version 6 -strict-concurrency=complete` against the compiled macOS `Curio` target with 0 errors and 0 warnings. Verified `bash scripts/check_constraints.sh --fast` (`floor-guard` + all static/security/compliance gates) exited 0, and removed `/tmp/curio-audit-spm-importing`.
- **`CurioTests/AuditImportingAppBugTests.swift`** (*Importing*)
  - **Targeted Findings**: `CURIO-004`, `CURIO-005`, `CURIO-006`, `CURIO-007`, `CURIO-008`, `CURIO-016`, `CURIO-017`, `CURIO-018`, `CURIO-019`, `CURIO-020`, `CURIO-021`, `CURIO-025`, `CURIO-042`, `CURIO-043`, `CURIO-044`, `CURIO-001`, `CURIO-002`, `CURIO-003`, `CURIO-011`, `CURIO-014`, `CURIO-015`, `CURIO-026`, `CURIO-027`, `CURIO-028`, `CURIO-032`, `CURIO-033`, `CURIO-036`, `CURIO-039`, `CURIO-041`, `CURIO-045`, `CURIO-046`, `CURIO-047`, `CURIO-048`, `CURIO-049`, `CURIO-050`, `CURIO-051`, `CURIO-052`
  - **Test Functions**: `curio004CrossDeviceArchiveRestoreRewrapsSecretsAndLockedMediaToLocalDEK`, `curio005BulkImportArchiveFreeTierCapDoesNotLeakTruncatedLockedMediaInPlaintext`, `curio006PlaintextArchiveCannotDowngradeLockedCollectionOrIndexCleartextFTS`, `curio007SpoolDrainPreservesPendingFilesOnVaultLockedFailureAndEnforcesShortcutsPolicy`, `curio008ShareExtensionDownsampleDimensionGuardAndCSVSpoolAmplification`, `curio016ShareExtensionImageFallbackEnforcesFileURLAndSecurityScope`, `curio017LockedCollectionImageImportFailsClosedWithoutWritingPlaintextMedia`, `curio018WriteIncomingSyncedMediaValidatesDigestExtensionAndImagePayload`, `curio019MultiFrameDimensionValidationAndMetadataStrippingFailClosed`, `curio020SharedContentAddressedMediaPreservedAndOrphanedPlaintextCleanedUp`, `curio021ArchiveRestoreHandlesSubCollectionSortOrderingAndOmittedLockedParent`, `curio025MacOSBlindMailboxPersistsAndResolvesSecurityScopedBookmark`, `curio042IntraBatchDuplicateRowDoesNotEmitDuplicateUUIDOrClobberWithStaleRow1`, `curio043UpsertSpreadsheetAtomicityForwardLinksAndDiffedHLCStamps`, `curio044CrossCollectionShortIDCollisionKeepsInMemoryAndSQLiteSynchronized`, `curio002EncryptedArchiveRestoreAbove25MBDecompressedAndPostRestoreHLCStamps`, `curio003RAMOnlyLockedBackupRestoreDoesNotWipeProtectedCollectionFields`, `curio011ImportSpreadsheetWithMidCellUnquotedQuotePreservesSubsequentRows`, `curio014And015NetworkBoundaryBlocklistAndRedirectSanitizationForImports`, `curio026To028WebImageImportAuthIsolationAndProviderGating`, `curio032And033And036ArchiveMediaPendingRemoteURLMoveAndReciprocalPolicy`, `curio041And051DateImportLocalizedDateTimeAndTwoDigitYearParsing`, `curio045To052SpreadsheetAndKeyValueImportRegressions`, `curio001And039StreamingImportBoundsAndColdLaunchCSVSpoolEntitlementRace`, `curio025WorkspaceStoreSynchronizeResolvesBlindMailboxBookmarkData`, `curio039ColdLaunchAppStoreProEntitlementCachePreventsCSVSpoolTruncation`
  - **Verification**: Ran `swift test --package-path Packages/CurioCore --scratch-path /tmp/curio-audit-spm-importing --filter AuditImportingBugTests`: compiled cleanly under Swift 6.0 and passed all 24 tests in `AuditImportingBugTests` in 0.80s (recording 71 `withKnownIssue` reproductions with 0 unexpected failures). Verified `CurioTests/AuditImportingAppBugTests.swift` via `xcrun swiftc -typecheck -swift-version 6 -strict-concurrency=complete` against the compiled macOS `Curio` target with 0 errors and 0 warnings. Verified `bash scripts/check_constraints.sh --fast` (`floor-guard` + all static/security/compliance gates) exited 0, and removed `/tmp/curio-audit-spm-importing`.
- **`Packages/CurioCore/Tests/CurioCoreTests/AuditExportingBugTests.swift`** (*Exporting*)
  - **Targeted Findings**: `CURIO-002`, `CURIO-003`, `CURIO-030`, `CURIO-031`, `CURIO-032`, `CURIO-033`, `CURIO-037`, `CURIO-004`, `CURIO-005`, `CURIO-006`, `CURIO-009`, `CURIO-010`, `CURIO-020`, `CURIO-021`, `CURIO-034`, `CURIO-035`, `CURIO-036`, `CURIO-045`, `CURIO-046`, `CURIO-047`, `CURIO-049`, `CURIO-051`, `CURIO-052`
  - **Test Functions**: `curio002_encryptedArchiveAbove25MBDecompressedJSONFailsRestore`, `curio002_bulkImportArchiveOmitsFieldHLCStampsAndLosesPostRestorePeerSync`, `curio003_makeEncryptedArchiveSnapshotWhileRAMOnlyVaultLockedExportsEmptyShells`, `curio030_lockedVaultSessionStillDisplaysSecretFieldRowsAndPermitsCipherDecrypt`, `curio031_vaultLockMethodsNeverPurgeTemporaryCurioExports`, `curio032_exportPlaintextArchiveDataLeaksCustomRESTCredentialsAndEmitsDanglingMediaRefs`, `curio033_pendingRemoteImageURLsDroppedInJSONExportTableExportAndCrossCollectionMove`, `curio037_unscopedShortcutsEligibleSavedViewsBypassesRequireBiometricsPolicy`, `curio004_crossDeviceEncryptedArchiveRestoreCausesSplitKeySecretAndMediaCorruption`, `curio005_encryptedArchiveRestoreWithFreeTierCapLeaksTruncatedLockedMediaAsPlaintext`, `curio006_importingPlaintextArchiveWhileSiblingVaultUnlockedDowngradesLockedCollection`, `curio009_lockedRequireBiometricsCollectionExposesPlaintextDisplayTitleWhenBlindAliasesDisabled`, `curio010_headlessBiometricShortcutsAuthPromptsBeforeCheckingRAMOnlyMode`, `curio020_lockingCollectionAfterImageReplacementLeavesOrphanedPlaintextMediaOnDisk`, `curio021_exportAndRestoreSubCollectionsOrPartialPlaintextArchiveViolatesForeignKeyOrdering`, `curio034_preUnlockShellDocumentExportHelpersReturnEmptyAfterBiometricAuth`, `curio035_shortcutsUpsertAndDeleteFieldAllowSecretSchemaDowngradeAndDeletion`, `curio036_crossCollectionFormulaAndLinkSpreadsheetExportBypassesTargetShortcutsPolicy`, `curio045_spreadsheetExportUpsertRoundTripWipesUnchangedAddressMetadata`, `curio046_csvExportFormulaInjectionNeutralizationBypassesAndEscapePrefixRoundTripCorruption`, `curio047_csvAndTableExportTruncateHighPrecisionDecimals`, `curio049_multiDocumentRelationshipExportRoundTripSplitsCommaTitlesAndDeletesLinks`, `curio051_twoDigitYearDateParseAndCSVExportProducesYear0026AD`, `curio052_exportedDocumentJSONArrayEnvelopeAndNestedAddressObjectsFailDictionaryRoundTrip`
  - **Verification**: Compiled under Swift 6 strict concurrency with zero errors/warnings and executed via `swift test --package-path Packages/CurioCore --scratch-path /tmp/curio-audit-spm-exporting --filter AuditExportingBugTests`: 24 tests in 1 suite passed in 0.852 seconds with 48 runtime-reproduced known issues (exit code 0). Verified `bash scripts/check_constraints.sh --fast` (floor-guard clean, 0 violations) and deleted `/tmp/curio-audit-spm-exporting`. Zero existing production or test files were modified.
- **`Packages/CurioCore/Tests/CurioCoreTests/AuditAppleShortcutsBugTests.swift`** (*Apple Shortcuts*)
  - **Targeted Findings**: `CURIO-009`, `CURIO-010`, `CURIO-029`, `CURIO-034`, `CURIO-035`, `CURIO-036`, `CURIO-038`, `CURIO-039`, `CURIO-040`, `CURIO-041`, `CURIO-001`, `CURIO-011`, `CURIO-017`, `CURIO-028`, `CURIO-033`, `CURIO-037`, `CURIO-042`, `CURIO-043`, `CURIO-044`, `CURIO-045`, `CURIO-046`, `CURIO-048`, `CURIO-049`, `CURIO-050`, `CURIO-051`, `CURIO-052`
  - **Test Functions**: `AuditAppleShortcutsBugTests.curio009_lockedRequireBiometricsCollectionPreAuthTitleLeak`, `AuditAppleShortcutsBugTests.curio010_ramOnlyPassphraseModePromptsBiometricsBeforeShortCircuiting`, `AuditAppleShortcutsBugTests.curio010_headlessBiometricAuthPermanentlyUnlocksVaultAndSessionDEK`, `AuditAppleShortcutsBugTests.curio029_outOfProcessWidgetLockSnapshotDesynchronizesFromSuspendedVaultSession`, `AuditAppleShortcutsBugTests.curio034_preUnlockShellDocumentStructVsPostAuthorizeRehydration`, `AuditAppleShortcutsBugTests.curio035_secretSchemaTypeDowngradeAndDeletionViaShortcuts`, `AuditAppleShortcutsBugTests.curio036_crossCollectionPolicyBypassAndLockedShortIDLeak`, `AuditAppleShortcutsBugTests.curio038_sharedListsBypassVaultLockAndDisabledCollectionPolicy`, `AuditAppleShortcutsBugTests.curio039_coldLaunchEntitlementWindowCapsShortcutsAndSpreadsheetBatch`, `AuditAppleShortcutsBugTests.curio040_summaryAggregateCheckboxVsCurrencyAndCountEntries`, `AuditAppleShortcutsBugTests.curio041_showcaseWorkflowDateErasureMissingNotesTemplateAndAggrandizementBugs`, `AuditAppleShortcutsBugTests.curio001_shortcutsCatalogAndMediaPayloadBoundaryChecks`, `AuditAppleShortcutsBugTests.curio011_shortcutsUpsertSpreadsheetUnquotedMidCellQuoteSwallowsRows`, `AuditAppleShortcutsBugTests.curio017_lockedCollectionImageAttachFailsOpenToPlaintextDiskWrite`, `AuditAppleShortcutsBugTests.curio028_artworkResolutionIgnoresTaskCancellationAcrossFallbacks`, `AuditAppleShortcutsBugTests.curio033_pendingRemoteAndInlineImagesLostAcrossShortcutsExportAndDictionaryUpdate`, `AuditAppleShortcutsBugTests.curio037_unscopedShortcutsEligibleSavedViewsBypassesRequireBiometrics`, `AuditAppleShortcutsBugTests.curio042_intraBatchDuplicateCollisionClobbersLaterRowInShortcutsSpreadsheetSync`, `AuditAppleShortcutsBugTests.curio043_shortcutsUpsertSpreadsheetOverStampsUntouchedFieldHLCs`, `AuditAppleShortcutsBugTests.curio044_crossCollectionShortIDCollisionDesynchronizesMemoryFromSQLite`, `AuditAppleShortcutsBugTests.curio045_shortcutsSpreadsheetRoundTripWipesUnchangedAddressCoordinatesAndLabel`, `AuditAppleShortcutsBugTests.curio046_formulaNeutralizationBypassAndEscapePrefixRoundTripCorruption`, `AuditAppleShortcutsBugTests.curio048_flexibleNumberParserFlipsNegativeCurrencyParsesDatesAndAdmitsNaN`, `AuditAppleShortcutsBugTests.curio049_multiDocumentLinkRoundTripSplitsOnCommaInTargetTitle`, `AuditAppleShortcutsBugTests.curio050_utf16BomCp1252EuroAndSemicolonCsvDecodingBugs`, `AuditAppleShortcutsBugTests.curio051_twoDigitYearDateParsesAsYear0026CE`, `AuditAppleShortcutsBugTests.curio052_keyValueQueryEqualsJsonArrayEnvelopeAndNestedAddressPlistCorruption`, `AuditAppleShortcutsAppBugTests.curio009_preAuthNameProbingAndEntityRedactionBypass`, `AuditAppleShortcutsAppBugTests.curio029_controlIntentsBypassShortcutsPolicyAndDropColdLaunchActions`, `AuditAppleShortcutsAppBugTests.curio034_thirteenGetterIntentsCaptureStalePreUnlockShellDocument`, `AuditAppleShortcutsAppBugTests.curio035_secretFieldEnumerationAndAssignmentStrippingGaps`, `AuditAppleShortcutsAppBugTests.curio036_037_targetCollectionReciprocalBypassAndUnscopedBiometricQueryLeak`, `AuditAppleShortcutsAppBugTests.curio038_sharedListIntentsBypassPolicyAndOmitReadAuditLog`, `AuditAppleShortcutsAppBugTests.curio039_coldLaunchProStoreLacksCachedEntitlementAndBlocks101stShortcutInsert`, `AuditAppleShortcutsAppBugTests.curio040_calculateSummaryIntentSilentCountFallbackAndPercentTrueBug`, `AuditAppleShortcutsAppBugTests.curio041_shortcutTemplateChoiceOmitsNotesTemplate`
  - **Verification**: Ran `swift test --package-path Packages/CurioCore --scratch-path /tmp/curio-audit-spm-appleshortcuts --filter AuditAppleShortcutsBugTests`: 27 tests in 1 suite compiled cleanly under Swift 6 strict concurrency and passed in 0.289s (exit code 0, recording 58 verified known issues reproducing the unfixed bugs at runtime). Syntax-checked `CurioTests/AuditAppleShortcutsAppBugTests.swift` via `xcrun swiftc -parse` (9 app-layer `@Test` functions covering `AppIntents`, `EntityQueries`, `CurioProStore`, and Control Center intents), verified `bash scripts/check_constraints.sh --fast` (`floor-guard: clean`, all checks passed), left all existing source/config/test files untouched, and removed `/tmp/curio-audit-spm-appleshortcuts`.
- **`CurioTests/AuditAppleShortcutsAppBugTests.swift`** (*Apple Shortcuts*)
  - **Targeted Findings**: `CURIO-009`, `CURIO-010`, `CURIO-029`, `CURIO-034`, `CURIO-035`, `CURIO-036`, `CURIO-038`, `CURIO-039`, `CURIO-040`, `CURIO-041`, `CURIO-001`, `CURIO-011`, `CURIO-017`, `CURIO-028`, `CURIO-033`, `CURIO-037`, `CURIO-042`, `CURIO-043`, `CURIO-044`, `CURIO-045`, `CURIO-046`, `CURIO-048`, `CURIO-049`, `CURIO-050`, `CURIO-051`, `CURIO-052`
  - **Test Functions**: `AuditAppleShortcutsBugTests.curio009_lockedRequireBiometricsCollectionPreAuthTitleLeak`, `AuditAppleShortcutsBugTests.curio010_ramOnlyPassphraseModePromptsBiometricsBeforeShortCircuiting`, `AuditAppleShortcutsBugTests.curio010_headlessBiometricAuthPermanentlyUnlocksVaultAndSessionDEK`, `AuditAppleShortcutsBugTests.curio029_outOfProcessWidgetLockSnapshotDesynchronizesFromSuspendedVaultSession`, `AuditAppleShortcutsBugTests.curio034_preUnlockShellDocumentStructVsPostAuthorizeRehydration`, `AuditAppleShortcutsBugTests.curio035_secretSchemaTypeDowngradeAndDeletionViaShortcuts`, `AuditAppleShortcutsBugTests.curio036_crossCollectionPolicyBypassAndLockedShortIDLeak`, `AuditAppleShortcutsBugTests.curio038_sharedListsBypassVaultLockAndDisabledCollectionPolicy`, `AuditAppleShortcutsBugTests.curio039_coldLaunchEntitlementWindowCapsShortcutsAndSpreadsheetBatch`, `AuditAppleShortcutsBugTests.curio040_summaryAggregateCheckboxVsCurrencyAndCountEntries`, `AuditAppleShortcutsBugTests.curio041_showcaseWorkflowDateErasureMissingNotesTemplateAndAggrandizementBugs`, `AuditAppleShortcutsBugTests.curio001_shortcutsCatalogAndMediaPayloadBoundaryChecks`, `AuditAppleShortcutsBugTests.curio011_shortcutsUpsertSpreadsheetUnquotedMidCellQuoteSwallowsRows`, `AuditAppleShortcutsBugTests.curio017_lockedCollectionImageAttachFailsOpenToPlaintextDiskWrite`, `AuditAppleShortcutsBugTests.curio028_artworkResolutionIgnoresTaskCancellationAcrossFallbacks`, `AuditAppleShortcutsBugTests.curio033_pendingRemoteAndInlineImagesLostAcrossShortcutsExportAndDictionaryUpdate`, `AuditAppleShortcutsBugTests.curio037_unscopedShortcutsEligibleSavedViewsBypassesRequireBiometrics`, `AuditAppleShortcutsBugTests.curio042_intraBatchDuplicateCollisionClobbersLaterRowInShortcutsSpreadsheetSync`, `AuditAppleShortcutsBugTests.curio043_shortcutsUpsertSpreadsheetOverStampsUntouchedFieldHLCs`, `AuditAppleShortcutsBugTests.curio044_crossCollectionShortIDCollisionDesynchronizesMemoryFromSQLite`, `AuditAppleShortcutsBugTests.curio045_shortcutsSpreadsheetRoundTripWipesUnchangedAddressCoordinatesAndLabel`, `AuditAppleShortcutsBugTests.curio046_formulaNeutralizationBypassAndEscapePrefixRoundTripCorruption`, `AuditAppleShortcutsBugTests.curio048_flexibleNumberParserFlipsNegativeCurrencyParsesDatesAndAdmitsNaN`, `AuditAppleShortcutsBugTests.curio049_multiDocumentLinkRoundTripSplitsOnCommaInTargetTitle`, `AuditAppleShortcutsBugTests.curio050_utf16BomCp1252EuroAndSemicolonCsvDecodingBugs`, `AuditAppleShortcutsBugTests.curio051_twoDigitYearDateParsesAsYear0026CE`, `AuditAppleShortcutsBugTests.curio052_keyValueQueryEqualsJsonArrayEnvelopeAndNestedAddressPlistCorruption`, `AuditAppleShortcutsAppBugTests.curio009_preAuthNameProbingAndEntityRedactionBypass`, `AuditAppleShortcutsAppBugTests.curio029_controlIntentsBypassShortcutsPolicyAndDropColdLaunchActions`, `AuditAppleShortcutsAppBugTests.curio034_thirteenGetterIntentsCaptureStalePreUnlockShellDocument`, `AuditAppleShortcutsAppBugTests.curio035_secretFieldEnumerationAndAssignmentStrippingGaps`, `AuditAppleShortcutsAppBugTests.curio036_037_targetCollectionReciprocalBypassAndUnscopedBiometricQueryLeak`, `AuditAppleShortcutsAppBugTests.curio038_sharedListIntentsBypassPolicyAndOmitReadAuditLog`, `AuditAppleShortcutsAppBugTests.curio039_coldLaunchProStoreLacksCachedEntitlementAndBlocks101stShortcutInsert`, `AuditAppleShortcutsAppBugTests.curio040_calculateSummaryIntentSilentCountFallbackAndPercentTrueBug`, `AuditAppleShortcutsAppBugTests.curio041_shortcutTemplateChoiceOmitsNotesTemplate`
  - **Verification**: Ran `swift test --package-path Packages/CurioCore --scratch-path /tmp/curio-audit-spm-appleshortcuts --filter AuditAppleShortcutsBugTests`: 27 tests in 1 suite compiled cleanly under Swift 6 strict concurrency and passed in 0.289s (exit code 0, recording 58 verified known issues reproducing the unfixed bugs at runtime). Syntax-checked `CurioTests/AuditAppleShortcutsAppBugTests.swift` via `xcrun swiftc -parse` (9 app-layer `@Test` functions covering `AppIntents`, `EntityQueries`, `CurioProStore`, and Control Center intents), verified `bash scripts/check_constraints.sh --fast` (`floor-guard: clean`, all checks passed), left all existing source/config/test files untouched, and removed `/tmp/curio-audit-spm-appleshortcuts`.
- **`Packages/CurioCore/Tests/CurioCoreTests/AuditCSVHandlingBugTests.swift`** (*CSV Handling*)
  - **Targeted Findings**: `CURIO-011`, `CURIO-045`, `CURIO-046`, `CURIO-047`, `CURIO-048`, `CURIO-049`, `CURIO-050`, `CURIO-051`, `CURIO-052`, `CURIO-002`, `CURIO-007`, `CURIO-033`, `CURIO-036`, `CURIO-041`, `CURIO-042`, `CURIO-043`, `CURIO-044`
  - **Test Functions**: `curio011_parseDelimitedRowsMidCellInchQuoteDoesNotSwallowFollowingRows`, `curio011_parseCSVRowsAndDetectDelimiterIgnoreUnquotedMidCellQuotes`, `curio045_planSpreadsheetUpsertPreservesUnchangedAddressMetadataOnRoundTrip`, `curio045_addressParseSplitsMiddleDotLabelAndGroupAddressRoundTripPreservesCoordinates`, `curio046_neutralizeFormulaInjectionBlocksNonFiniteFloatsHexFloatsFullwidthAndCRLFBypasses`, `curio046_stripFormulaEscapePrefixRestoresEqualsCellsPrefixedHeadersAndLinkedTitlesOnRoundTrip`, `curio047_decimalAndCurrencyCSVExportPreservesPrecisionAndUsesLocaleIndependentPOSIXFormat`, `curio048_parseFlexibleNumberStringPreservesNegativeLeadingSymbolCurrency`, `curio048_parseFlexibleNumberStringAndSchemaInferenceRejectDatesIdentifiersAndNonFiniteFloats`, `curio049_multiDocumentRelationshipRoundTripPreservesTargetsContainingCommas`, `curio050_utf16BOMWindows1252BinaryRejectionAndEuropeanSemicolonCSVImport`, `curio051_twoDigitYearCSVDatesAndMidnightUTCISODatesPreserveCalendarDay`, `curio052_keyValueParsersPreserveURLQueryEqualsAndSemicolonPairs`, `curio052_jsonArrayEnvelopeUnwrappingAndNestedObjectStringificationPreventPlistCorruption`, `curio042_intraBatchDuplicateTitleInSpreadsheetUpsertDoesNotEmitDuplicateUUIDOrClobberFinalRow`, `curio043_upsertSpreadsheetDataPreservesForwardIntraBatchLinksAndUnchangedFieldHLCs`, `curio044_crossCollectionShortIDCollisionInSpreadsheetUpsertKeepsMemoryAndSQLiteSynchronized`, `curio033_offlineImportedCSVRemoteImageURLSurvivesJSONAndSpreadsheetExports`, `curio036_csvExportExcludesLockedTargetCollectionDocumentShortIDs`, `curio041_parseCSVCellAcceptsLocalizedDateWithTimeStringsWithoutErasingDateField`, `curio002_encryptedWorkspaceArchiveCodecRestoresDecompressedJSONAbove25MBCSVLimit`, `curio007_drainPendingShareCSVSpoolPropagatesIngestionErrorsAndPreservesFailedSpoolFiles`
  - **Verification**: Compiled cleanly under Swift 6 strict concurrency and verified via `swift test --package-path Packages/CurioCore --scratch-path /tmp/curio-audit-spm-csvhandling --filter AuditCSVHandlingBugTests` (exit code 0: 22 tests in 1 suite passed in 0.164s, deterministically recording all 76 known issues across all 9 primary CSV Handling findings and 8 cross-boundary CSV caller/integration findings). Verified 0 floor-guard/secrets/architecture violations and cleaned up `/tmp/curio-audit-spm-csvhandling`.
