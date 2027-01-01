# Curio Architecture, Production Hardening & Segmented Execution Plan

> **Workspace:** `/Users/jack/Projects/CollectionsReview` (`main` branch).  
> **Supported Platforms & Distribution:** Apple silicon macOS (`Curio`, `arm64` / `arm64e`, `macOS 15.0+`) and iPhone/iPad (`CurioiOS`, `iOS/iPadOS 18.0+`), plus Home Screen / Desktop Widgets (`CurioMacWidgets`, `CurioiOSWidgets`, `CurioWidgetsShared`), Share Extensions (`CurioShareExtension`, `CurioiOSShareExtension`), 53 Apple Shortcuts / App Intents, and `Packages/CurioCore`. Distributed exclusively through the Apple App Store (Mac App Store & iOS/iPadOS App Store) with StoreKit 2 (`CurioProStore`). *(Historical note: watchOS targets, Intel `x86_64` slices, and Direct `.dmg` / Stripe licensing are permanently retired.)*

---

## 1. Core Architectural Invariants (`v2.9.2` / Build `39` Baseline)

1. **Strict Layering, Reactivity & File Ceiling (`CurioCore` -> Platform Hosts):**
   - `Packages/CurioCore` compiles under Swift 6 strict concurrency (`SWIFT_STRICT_CONCURRENCY = complete`) with **`0` UI framework imports** (`AppKit`, `UIKit`, `SwiftUI`) and **`0` third-party SDKs**.
   - `@MainActor @Observable public final class CurioVaultSessionStore` + `CurioPlatformHostDelegate` power both `WorkspaceStore` (macOS) and `MobileWorkspaceStore` (iOS/iPadOS) with incremental per-collection (`orderedDocumentIDsByCollection`, `documentsCacheByCollection`), pinned (`orderedPinnedDocumentIDs`), and `O(1)` `collectionsByID` indexes, shared undo, and `MediaVault` domain encryption.
   - High-frequency transient UI state (toasts, banners, sync progress ticks) stays isolated in `WorkspaceTransientFeedbackState` (macOS) and `MobileTransientFeedbackState` (iOS) so ephemeral updates never invalidate `MainWorkspaceView.body` or `CurioiOSRootView.body`.
   - Every `.swift` source file across the repository stays strictly **`< 2,500` lines** (enforced by `scripts/check_constraints.sh`).
2. **Fail-Closed Air-Gap Default, First-Run Choice & Network Boundaries (`NetworkBoundaryGuard` + Local MCP):**
   - `CurioPrivacyPolicy.isOfflineModeEnabled` defaults to `true` on boot (zero pre-consent outbound packets), gating `CatalogService`, `WebImageDiscoveryService`, `CurioVaultRemoteImageImportSupport`, `ZeroKnowledgeiCloudRelay`, `LocalPeerSyncService`, StoreKit metadata refreshes, and `CurioAddressMapUI` `MKLocalSearch` geocoding (with immediate in-flight `MKLocalSearch.cancel()` when toggled ON).
   - Saved Web Clips remain 100% readable and searchable offline on Mac, iPhone, and iPad, while the first-run Welcome sheet (`CurioOnboardingSpotlightUI.swift`) gives an explicit 1-tap choice between **Encrypted Sync & Clips** (waking Zero-QR Same-Apple-ID iCloud Sync immediately) and **Strict Offline Air-Gap**.
   - Zero `WKWebView`, `LinkPresentation`, or `URLSession.shared` calls anywhere in the workspace. All outbound HTTP traffic flows through `NetworkBoundaryGuard.secureFetch` with incremental byte-stream caps, async DNS re-verification on every HTTP redirect (including same-host `307`), and SSRF private/loopback IP blocking.
   - Web Image Discovery talks to the authenticated Cloudflare Worker (`website/workers/web-image-worker.js`, verified via App Store signed StoreKit 2 JWS / rate-limited Free tier, `safesearch=strict`, optional Keychain BYOK, and Wikimedia fallback).
   - **Local macOS MCP Server (`CurioLocalMCPServerEngine.swift`):** Strictly opt-in (`OFF` and read-only by default), bound exclusively to `127.0.0.1` (`CurioLocalMCPLoopbackServer`), requiring constant-time 256-bit Keychain Bearer auth, DNS-rebinding `Host`/`Origin` validation, `SEC-01` App Lock (`-32001`) blocking, `CollectionShortcutsPolicy` enforcement (`.disabled` invisibility and `.requireBiometrics` Touch ID session grants), and `SEC-20` locked-collection / `.secret` field redaction.
3. **Full-App Lock, Protected Vaults & Encrypted `.curioarchive` Backups:**
   - Full-App Lock (`isAppLockEnabled`) and Protected Collections (`collection.isLocked == true`) enforce trust boundaries across the UI (dedicated lock shield, modal dismissal & `@State` secret scrubbing, macOS `blurWhenInactive` & sheet `NSWindow.sharingType = .none`) **and** all headless surfaces (all 53 App Intents via `authorizeShortcutsAccess`, Local MCP Server, redacted `CurioWidgetSnapshot` cards, Share Extension target catalogs, local Date notifications, and deferred `curio://` / file-open queues).
   - Encrypted `.curioarchive` (embedding `wrappedVaultDEK` for lossless cross-device `.secret` & `.cenc` media rebinding) is the default backup format; `importRecoveryKey` verifies existing vault verifiers and requires biometric/passphrase authentication; `upsertDocumentLocked` fails closed before `DELETE` whenever a vault is locked.
   - Sensitive credentials (`URLAutomationToken`, `curio-pair://` optical secrets, Vault recovery keys, Local MCP Bearer tokens, and sensitive Barcode Studio / `.barcode` payloads such as `WIFI:` and `otpauth://`) copy exclusively via `ConcealedClipboard` (`localOnly: true`, 45-second auto-clear).
4. **Zero-QR Same-Apple-ID Sync, Post-Quantum / Signal E2EE & App Group Spool Integrity:**
   - **Zero-QR Same-Apple-ID Encrypted iCloud Sync (`SameAppleIDKeychainBootstrap.swift`, `ZeroKnowledgeiCloudRelay.swift`, `SignalSyncEngine.swift`):** Automatic cross-device sync across Mac, iPhone, and iPad using E2EE Synchronizable iCloud Keychain + dual-signed `CurioPeerAnnouncement` cards, epoch revocation + reconnect, and strict `SEC-04` RAM-only passphrase scrubbing.
   - Cross-Apple-ID & Bonjour LAN (`_curiosync._tcp`) pairing uses hybrid post-quantum `XWingMLKEM768X25519` + Ed25519 identity keys with v2 safety-number fingerprints (binding `kemAlgorithm` + `fallbackX25519PublicKey`), requires an unlocked vault before exporting `vaultRecoveryKey`, enforces Ed25519 challenge-response authentication on `.syncPull` / `.syncAck` frames, and uses byte-safe big-endian `UInt32` framing.
   - Sync outbound packaging uses `O(changed)` targeted delta fetches (`fetchDocuments(ids:)`, `fetchFieldHLCMaps(for:)`) and streaming `PendingMediaAssetDescriptor` / `PendingOutboundPage` hydration so peak RAM stays `O(1 page <= 4 MB)` with per-peer cursors and single-transaction `applyInboundEnvelope` commits with schema tombstones.
   - App Group Share Extensions share keys deterministically via `kSecUseDataProtectionKeychain` (with non-destructive `.quarantine/` fallback, per-entry `402` isolation, and pixel-dimension bomb guards).
5. **Exact `Decimal` Currency, Lossless Markdown Notes/Fields & Apple HIG:**
   - `.currency` fields and financial rollups use exact base-10 `Foundation.Decimal`; `FieldKind` spans **`27` specialized field types** (including `Short Text`, automatic rich-text `Long Text`, `Barcode / QR Code`, and `File / PDF` `FieldKind.attachment` with offline PDFKit/Vision OCR indexed into FTS5 and stripped when locked).
   - **Lossless Markdown Round-Trip:** Rich `Long Text` (`CurioRichTextEngine`), unified bottom-of-item **Linked Notes** (`CurioLinkedNotesEngine`), the Notes-to-Database bridge (`[[Document]]`, `[[card:...]]`, `[[view:...]]`), and the 13-block Craft/Notion-style standalone Notes editor (`CurioCraftBlockEditorEngine`) all persist 100% losslessly to Markdown so sync, FTS5 search, backlinks, and inline previews remain unified.
   - `Getting Started` (`5` visual guides, `1` pinned welcome item) + sequenced native Apple `TipKit` (`TipGroup(.ordered)`) provide calm, progressive onboarding without multi-step modal lock-in.
   - `CurioiOS` and `CurioWidgetsShared` use `100%` Dynamic Type (`0` fixed point sizes), macOS uses `100%` `CurioTypography` integer tokens (`>= 11pt`, `0` ad-hoc `.system(size:)` calls outside `CurioTypography`), `0` `.focusEffectDisabled()`, `100%` `.curioFlexibleSheetFrame(...)` on macOS sheets, and `0` inline bullet/middle-dot separators.
6. **Performance & Off-Main Pipeline Invariants:**
   - Non-security WidgetKit snapshot generation (`CurioWidgetSnapshotBuildInput`), thumbnail/attachment decodes (`VaultThumbnailImage.decodeAndCacheOffMain`), bounded byte-cost-capped caches (`CurioImageMemoryCache`, `BarcodeEngine.renderCGImage` `NSCache` evicted on lock/wipe), and cold-launch housekeeping stay off `@MainActor` (while synchronous `refreshWidgetSnapshotNow()` remains atomic for lock redaction and Shortcuts).
   - SQLite Migration V14 `documents_fts_map` (`O(log N)` FTS5 upserts/deletes), NaN-safe Schwartzian formula sorting, memoized SwiftUI collection/chart/calendar/filter views, and `CurioPerformanceBenchmarkTests` guard against algorithmic regressions.

---

## 2. Completed Production Hardening, Feature & Performance Phases (All Checkpoints Passed)

- [x] **Phase 0 — Credential, Worker, Deep-Link & App Store Compliance:** Removed client secrets, hardened Cloudflare Worker JWS/rate-limiting, gated `curio://` automation behind Keychain tokens & draft previews, and shipped StoreKit 2 cold-launch listeners + `PrivacyInfo.xcprivacy` manifests.
- [x] **Phase 1 — Vault Session Isolation, `SecretFieldCipher` v2 & `.curioarchive`:** Session-gated SQLite decryption, HKDF v2 `.secret` envelopes, encrypted `.curioarchive` default backups, and partitioned `MediaVault` `CURIOENC` AES-256-GCM storage with EXIF/GPS stripping.
- [x] **Phase 2 — Codecs, Numeric Safety, `Decimal` Currency & Sync Convergence:** RFC-4180 CSV/TSV round-trip fidelity, `Foundation.Decimal` currency math, split symmetric ratchets with `256`-step FIFO out-of-order key window, HLC tombstones, and `CKRecordZone` change-token sync.
- [x] **Phase 3 — `CurioVaultSessionStore` Unification & `< 2,500`-Line Modularity:** Unified macOS & iOS onto `CurioVaultSessionStore`, virtualized grids/charts/thumbnails, and decomposed monolithic view files below `2,500` lines.
- [x] **Phase 4 — Inline Workspace Modes, Onboarding Simplification & 10-Item Apple HIG Pass:** Promoted `List`, `Gallery`, `Table`, `Kanban`, `Charts`, and `Calendar` to inline workspace modes, adopted Apple Contacts–style in-place detail editing (`⌘E`), streamlined onboarding to `Getting Started` + `TipKit`, and completed the 10-item HIG & Accessibility overhaul.
- [x] **Phase 5 — Full Audit Remediations & Xcode Enhanced Security (`v2.9.2` / Build `39`):** Enabled `ENABLE_ENHANCED_SECURITY = YES` (`arm64e` + MTE soft-mode + strict Swift 6 concurrency), resolved **`81 / 81`** findings in [`CURIO_AUDIT.md`](../CURIO_AUDIT.md), and resolved **`25 / 25`** findings in [`SECURITY_PRIVACY_AUDIT.md`](../SECURITY_PRIVACY_AUDIT.md).
- [x] **Phase 6 — Product Critique, Feature Moats & `CurioTypography` Migration (`12 / 12` Scorecard Items + Segments `3A`–`3D`):** Shipped `#2.1`–`#2.6` (trimmed enterprise barcode overreach, first-run sync/air-gap choice, 5-slot iPhone navigation, Zero-QR Same-Apple-ID sync, Notes-to-Database bridge, unlimited pins), `#3.1`–`#3.6` (`File / PDF` OCR attachment field, unified Linked Notes, Calendar & Date Alerts + Reminders, On-Device Apple Intelligence `FoundationModels` + Vision, Spatial Storage `Room -> Shelf -> Box` + Lending + Avery QR PDFs, Opt-In Local macOS MCP Server), and `100%` `CurioTypography` migration (`Segments 3A`–`3D`, `0` ad-hoc `.system(size:)` calls repo-wide).
- [x] **Phase 7 — Rich `Long Text`, Unified Linked Notes & Block-Based Notes (`Steps 1–3`):** Shipped `Short Text` / automatic rich-text `Long Text` (`CurioRichTextEngine`), unified bottom-of-item Linked Notes (`CurioLinkedNotesEngine`), and the 13-block Craft/Notion-style standalone Notes editor (`CurioCraftBlockEditorEngine`) across Mac, iPhone, and iPad.
- [x] **Phase 8 — Performance Optimization Roadmap (`Phases 0–4`):** Added `CurioPerformanceBenchmarkTests`, off-main WidgetKit/media/barcode pipelines with lock-evicted caches, incremental `CurioVaultSessionStore` indexes, SQLite V14 `documents_fts_map`, split transient feedback stores, `O(changed)` incremental delta sync, streaming `<= 4 MB` media pages, and hoisted hot-loop regex/date formatters (`285 / 285` `CurioCore` tests passing).

---

## 3. Modular Execution Strategy for `Build 40+` (Category × Platform Segments)

To prevent regression risk and review fatigue across Curio's multi-target codebase, all future audits, UI refinements, and feature passes must scope to **one Category × Platform segment per PR/checkpoint**:

1. **Platforms (`4` columns):**
   - `Shared / CurioCore` (Database, Security, Codecs, Sync, Store, Intelligence, MCP, Intents core)
   - `macOS` (`Curio` desktop workspace, inspector, charts, calendar, menus, modals)
   - `iPhone & iPad` (`CurioiOS` mobile workspace, camera/document scanner, split-view, sheets)
   - `Widgets & Extensions` (`CurioWidgetsShared`, `CurioMacWidgets`, `CurioiOSWidgets`, `CurioShareExtension`, `CurioiOSShareExtension`, Starter `.shortcut` workflows)
2. **Categories (`5` rows):**
   - **Security, Vault & Privacy**
   - **Onboarding, Guides & Help**
   - **UI, HIG & Accessibility** *(Baseline clean: `100%` Dynamic Type on iOS/Widgets and `100%` `CurioTypography` on macOS)*
   - **Collections, Notes, Barcodes & Media**
   - **Sync, Import/Export & Automation**
3. **Immediate Next Milestone & Verification Contract per Segment:**
   - **Release Cut (`v2.9.2` Build `39`):** Follow Section 3 of [`tasks/todo.md`](todo.md) (`CHANGELOG.md` promotion, marketing changelogs, `bash scripts/check_constraints.sh --full`, and `bash scripts/cut_build.sh 2.9.2 39`) while keeping `website/download.html` gated until App Store approval lands.
   - Run `XcodeRefreshCodeIssuesInFile` on every touched Swift file (`0` errors / `0` warnings).
   - Run `bash scripts/check_constraints.sh --task` (including `>= 285` `CurioCore` tests + `CurioPerformanceBenchmarkTests`) after each sub-segment and `bash scripts/check_constraints.sh --full` (multi-platform builds + full ratchet check) before cutting a build tag.
