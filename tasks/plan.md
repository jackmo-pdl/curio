# Curio Architecture, Production Hardening & Segmented Execution Plan

> **Workspace:** `/Users/jack/Projects/CollectionsReview` (`main` branch).  
> **Supported Platforms & Distribution:** Apple silicon macOS (`Curio`, `arm64` / `arm64e`, `macOS 15.0+`) and iPhone/iPad (`CurioiOS`, `iOS/iPadOS 18.0+`), plus Home Screen / Desktop Widgets (`CurioMacWidgets`, `CurioiOSWidgets`, `CurioWidgetsShared`), Share Extensions (`CurioShareExtension`, `CurioiOSShareExtension`), 53 Apple Shortcuts / App Intents, and `Packages/CurioCore`. Distributed exclusively through the Apple App Store (Mac App Store & iOS/iPadOS App Store) with StoreKit 2 (`CurioProStore`). *(Historical note: watchOS targets, Intel `x86_64` slices, and Direct `.dmg` / Stripe licensing are permanently retired.)*

---

## 1. Core Architectural Invariants (`v2.9.2` / Build `39` Baseline)

1. **Strict Layering & File Ceiling (`CurioCore` -> Platform Hosts):**
   - `Packages/CurioCore` compiles under Swift 6 strict concurrency (`SWIFT_STRICT_CONCURRENCY = complete`) with **`0` UI framework imports** (`AppKit`, `UIKit`, `SwiftUI`) and **`0` third-party SDKs**.
   - `@MainActor @Observable public final class CurioVaultSessionStore` + `CurioPlatformHostDelegate` power both `WorkspaceStore` (macOS) and `MobileWorkspaceStore` (iOS/iPadOS) with `< 2ms` incremental updates, shared undo, and `MediaVault` domain encryption.
   - Every `.swift` source file across the repository stays strictly **`< 2,500` lines** (enforced by `scripts/check_constraints.sh`).
2. **Fail-Closed Air-Gap Default & Network Boundary (`NetworkBoundaryGuard`):**
   - `CurioPrivacyPolicy.isOfflineModeEnabled` defaults to `true`, gating `CatalogService`, `WebImageDiscoveryService`, `CurioVaultRemoteImageImportSupport`, `ZeroKnowledgeiCloudRelay`, `LocalPeerSyncService`, StoreKit metadata refreshes, and `CurioAddressMapUI` `MKLocalSearch` geocoding (with immediate in-flight `MKLocalSearch.cancel()` when toggled ON).
   - Zero `WKWebView`, `LinkPresentation`, or `URLSession.shared` calls anywhere in the workspace. All outbound HTTP traffic flows through `NetworkBoundaryGuard.secureFetch` with incremental byte-stream caps, async DNS re-verification on every HTTP redirect (including same-host `307`), and SSRF private/loopback IP blocking.
   - Web Image Discovery talks to the authenticated Cloudflare Worker (`website/workers/web-image-worker.js`, verified via App Store signed StoreKit 2 JWS / rate-limited Free tier, `safesearch=strict`, optional Keychain BYOK, and Wikimedia fallback).
3. **Full-App Lock, Protected Vaults & Encrypted `.curioarchive` Backups:**
   - Full-App Lock (`isAppLockEnabled`) and Protected Collections (`collection.isLocked == true`) enforce trust boundaries across the UI (dedicated lock shield, modal dismissal & `@State` secret scrubbing, macOS `blurWhenInactive` & sheet `NSWindow.sharingType = .none`) **and** all headless surfaces (all 53 App Intents via `authorizeShortcutsAccess`, redacted `CurioWidgetSnapshot` cards, Share Extension target catalogs, and deferred `curio://` / file-open queues).
   - Encrypted `.curioarchive` (embedding `wrappedVaultDEK` for lossless cross-device `.secret` & `.cenc` media rebinding) is the default backup format; `importRecoveryKey` verifies existing vault verifiers and requires biometric/passphrase authentication; `upsertDocumentLocked` fails closed before `DELETE` whenever a vault is locked.
   - Sensitive credentials (`URLAutomationToken`, `curio-pair://` optical secrets, Vault recovery keys, and sensitive Barcode Studio / `.barcode` payloads such as `WIFI:` and `otpauth://`) copy exclusively via `ConcealedClipboard` (`localOnly: true`, 45-second auto-clear).
4. **Post-Quantum / Signal E2EE Sync & App Group Spool Integrity:**
   - Device pairing uses hybrid post-quantum `XWingMLKEM768X25519` + Ed25519 identity keys with v2 safety-number fingerprints (binding `kemAlgorithm` + `fallbackX25519PublicKey`) and requires an unlocked vault before exporting `vaultRecoveryKey`.
   - Bonjour LAN (`_curiosync._tcp`) requires Ed25519 challenge-response authentication on `.syncPull` / `.syncAck` frames, byte-safe big-endian `UInt32` framing, `<= 4 MB` paginated envelopes, per-peer cursors, and single-transaction `applyInboundEnvelope` commits with schema tombstones.
   - App Group Share Extensions share keys deterministically via `kSecUseDataProtectionKeychain` (with non-destructive `.quarantine/` fallback, per-entry `402` isolation, and pixel-dimension bomb guards).
5. **Exact Base-10 `Decimal` Currency, Lossless CSV/Spreadsheet Round-Trips & Apple HIG:**
   - `.currency` fields and financial rollups use exact base-10 `Foundation.Decimal`.
   - `Getting Started` (`5` visual guides, `1` pinned welcome item) + native Apple `TipKit` provide calm, progressive onboarding without multi-step modal lock-in.
   - `CurioiOS` and `CurioWidgetsShared` use `100%` Dynamic Type (`0` fixed point sizes), `0` `.focusEffectDisabled()`, `100%` `.curioFlexibleSheetFrame(...)` on macOS sheets, and `0` inline `"•"` / `"·"` / `"∙"` bullet separators.

---

## 2. Completed Production Hardening & Audit Phases (All Checkpoints Passed)

- [x] **Phase 0 — Credential, Worker, Deep-Link & App Store Compliance:** Removed client secrets, hardened Cloudflare Worker JWS/rate-limiting, gated `curio://` automation behind Keychain tokens & draft previews, and shipped StoreKit 2 cold-launch listeners + `PrivacyInfo.xcprivacy` manifests.
- [x] **Phase 1 — Vault Session Isolation, `SecretFieldCipher` v2 & `.curioarchive`:** Session-gated SQLite decryption, HKDF v2 `.secret` envelopes, encrypted `.curioarchive` default backups, and partitioned `MediaVault` `CURIOENC` AES-256-GCM storage with EXIF/GPS stripping.
- [x] **Phase 2 — Codecs, Numeric Safety, `Decimal` Currency & Sync Convergence:** RFC-4180 CSV/TSV round-trip fidelity, `Foundation.Decimal` currency math, split symmetric ratchets with `256`-step FIFO out-of-order key window, HLC tombstones, and `CKRecordZone` change-token sync.
- [x] **Phase 3 — `CurioVaultSessionStore` Unification & `< 2,500`-Line Modularity:** Unified macOS & iOS onto `CurioVaultSessionStore`, virtualized grids/charts/thumbnails, and decomposed monolithic view files below `2,500` lines.
- [x] **Phase 4 — Inline Workspace Modes, Onboarding Simplification & 10-Item Apple HIG Pass:** Promoted `List`, `Gallery`, `Table`, `Kanban`, and `Charts` to inline workspace modes, adopted Apple Contacts–style in-place detail editing (`⌘E`), streamlined onboarding to `Getting Started` + `TipKit`, and completed the 10-item HIG & Accessibility overhaul.
- [x] **Phase 5 — Full Audit Remediations & Xcode Enhanced Security (`v2.9.2` / Build `39`):** Enabled `ENABLE_ENHANCED_SECURITY = YES` (`arm64e` + MTE soft-mode + strict Swift 6 concurrency), resolved **`81 / 81`** findings in [`CURIO_AUDIT.md`](../CURIO_AUDIT.md), and resolved **`25 / 25`** findings in [`SECURITY_PRIVACY_AUDIT.md`](../SECURITY_PRIVACY_AUDIT.md).

---

## 3. Modular Execution Strategy for `Build 40+` (Category × Platform Segments)

To prevent regression risk and review fatigue across Curio's multi-target codebase, all future audits, UI refinements, and feature passes must scope to **one Category × Platform segment per PR/checkpoint**:

1. **Platforms (`4` columns):**
   - `Shared / CurioCore` (Database, Security, Codecs, Sync, Store, Intents core)
   - `macOS` (`Curio` desktop workspace, inspector, charts, menus, modals)
   - `iPhone & iPad` (`CurioiOS` mobile workspace, camera scanner, split-view, sheets)
   - `Widgets & Extensions` (`CurioWidgetsShared`, `CurioMacWidgets`, `CurioiOSWidgets`, `CurioShareExtension`, `CurioiOSShareExtension`, Starter `.shortcut` workflows)
2. **Categories (`5` rows):**
   - **Security, Vault & Privacy**
   - **Onboarding, Guides & Help**
   - **UI, HIG & Accessibility** *(Next queued `Build 40` pass: 4-part screen-by-screen migration of `#if os(macOS)` `.system(size:)` calls to `CurioTypography`, tracked in [`tasks/todo.md`](todo.md) Segments `3A`–`3D`)*
   - **Collections, Notes, Barcodes & Media**
   - **Sync, Import/Export & Automation**
3. **Verification Contract per Segment:**
   - Run `XcodeRefreshCodeIssuesInFile` on every touched Swift file (`0` errors / `0` warnings).
   - Run `bash scripts/check_constraints.sh --task` after each sub-segment and `bash scripts/check_constraints.sh` (full suite + ratchet check) before cutting a build tag.
