# Curio Comprehensive Security & Privacy Audit Report (`SECURITY_PRIVACY_AUDIT.md`)

**Audit Date:** 2026-12-25  
**Scope:** End-to-End Security, Cryptography, Privacy, App Lock, Vault Storage, E2EE Sync, Network Boundary, Offline Mode, App Extensions (Share & Widgets), Apple Shortcuts / App Intents, `curio://` URL Automation, Notes, Barcodes, Backups, and Code-Signing Entitlements  
**Targets Covered:** `CurioCore` — `Curio` (macOS) — `CurioiOS` (iOS/iPadOS) — `CurioShareExtension` / `CurioiOSShareExtension` — `CurioMacWidgets` / `CurioiOSWidgets` / `CurioWidgetsShared`  
**Total Verified Findings:** **25** (**3 Critical**, **9 High**, **10 Medium**, **3 Low**)  
**Remediation Status:** **ALL 25 FINDINGS RESOLVED (`25 / 25`)** — Verified in `v2.9.2` (Build `39`) via `Packages/CurioCore/Tests/CurioCoreTests/SecurityPrivacyAuditWave1Tests.swift`, `SecurityPrivacyAuditWave2Tests.swift`, `SecurityPrivacyAuditWave3Tests.swift`, and live macOS/iOS UI & Extension checks.

---

## 1. Executive Summary

A full-codebase security and privacy audit was conducted across `CurioCore`, `Curio` (macOS), `CurioiOS` (iOS/iPadOS), Home Screen & Desktop Widgets, Share Extensions, 53 Apple Shortcuts / App Intents, `curio://` URL schemes, Notes & Notebooks, Barcode Studio, SQLite & `MediaVault` encryption, Post-Quantum / Signal E2EE device sync, and `.curioarchive` / `.json` backups.

Curio's foundational security posture is unusually strong—featuring a fail-closed default Offline Mode (`isOfflineModeEnabled == true`), zero third-party SDKs, zero `WKWebView` / `LinkPresentation` / `URLSession.shared` usage, AES-256-GCM field/document/media encryption (`CURIOENC`), EXIF/GPS stripping on media ingestion, hybrid post-quantum `XWingMLKEM768X25519` pairing with Ed25519 identity keys, and Xcode Enhanced Security (`ENABLE_ENHANCED_SECURITY = YES`).

Across all trust boundaries, **25 verified vulnerabilities and privacy gaps** (**3 Critical, 9 High, 10 Medium, 3 Low**) were identified, grouped into four primary risk clusters:

1. **Full-App Lock (`isAppLockEnabled`) & UI Lock-Boundary Bypasses (`SEC-01`, `SEC-03`, `SEC-07`, `SEC-13`):** Full-App Biometric/Passcode Lock is enforced purely as a SwiftUI `ZStack` overlay in the main window while `CurioVaultSessionStore`, all 53 Apple Shortcuts, Home Screen / Desktop Widgets, the App Group Share Extension target catalog, `curio://` deep links, and `.curioarchive`/`.json`/`.csv` file-open handlers remain completely unguarded. On iOS, active `.sheet` / `.fullScreenCover` modals render *above* the App Lock and privacy-blur overlays.
2. **Share Extension Keychain Split-Brain Data Loss & Drain Deadlocks (`SEC-21`, `SEC-22`, `SEC-23`, `SEC-24`):** Omitting `kSecUseDataProtectionKeychain` on macOS (combined with Direct vs. App Store `.entitlements` divergence and silent file-key fallback on transient Keychain errors) creates a split-brain key (`Key A` vs. `Key B`) that causes `Curio.app` to fail `AES.GCM.open` and **permanently zero-wipe** user-shared Notes, Web Clips, Documents, and CSVs on drain.
3. **E2EE LAN Sync Protocol, Pairing & Ratchet State Integrity (`SEC-14`, `SEC-15`, `SEC-16`, `SEC-17`, `SEC-18`, `SEC-19`, `SEC-20`):** Any unauthenticated host on the same LAN can send a TCP `{"kind":"syncAck"}` frame to `_curiosync._tcp`, advancing the victim's outbound ratchet and permanently marking the real trusted peer's sync cursor and epoch rotations as delivered. Additionally, QR pairing exports the master Keychain `recoveryKey` even while Protected Collections are locked; out-of-order `skippedMessageKeys` uses randomized `Dictionary.keys.first` eviction; and `receiveFramedMessage` performs an unaligned `UInt32` pointer load that traps on unaligned `DispatchData` slices.
4. **Plaintext Persistence Leaks, Destructive Vault Overwrites & Redirect SSRF (`SEC-02`, `SEC-04`, `SEC-05`, `SEC-06`, `SEC-08`–`SEC-12`, `SEC-25`):** `syncDocumentBarcodesToSavedStudio` mirrors document titles and raw barcode payloads (`WIFI:`, `otpauth://`, AAMVA IDs, Matter codes) to plaintext `saved_barcodes_v1.json` and never scrubs them when collections are locked or deleted; macOS `VaultDecryptionKeySheet` permits unauthenticated destructive recovery-key overwrite; `.json` archive upserts delete locked `document_values` rows prior to checking vault unlock state; and `RedirectValidatingDelegate` skips DNS re-resolution on same-host HTTP redirects (`307` + `Connection: close`) while preserving `Authorization` / `X-API-Key` headers.

---

## 2. Verified Positive Security & Privacy Controls

- **Fail-Closed Air-Gap Default:** `CurioPrivacyPolicy.isOfflineModeEnabled` defaults to `true` (`Packages/CurioCore/Sources/CurioCore/Security/SecurityVault.swift:41-47`), gating `CatalogService`, `WebImageDiscoveryService`, `CurioVaultRemoteImageImportSupport`, `ZeroKnowledgeiCloudRelay`, `LocalPeerSyncService`, StoreKit refreshes, and `CurioAddressMapUI` `Map` views.
- **Zero WebView / Zero Implicit Network Engines:** Zero occurrences of `WKWebView`, `WebKit`, `LPMetadataProvider`, `AsyncImage`, `CLGeocoder`, or `URLSession.shared` exist anywhere in the codebase. Outbound HTTP requests send zero device/user identifiers, cookies, or telemetry headers.
- **Authenticated Field, Record & Media Encryption:** Protected collections (`isLocked == true`) seal entire `document_values` records (`"curio.vault.rec.v1"`, AAD bound to `collectionID|docID|fieldID`) and `.secret` values (`"curio.secret.v1"`) via AES-256-GCM, strip FTS5 tokens when locked, and encrypt media blobs on disk in `CURIOENC` AES-256-GCM format after stripping EXIF/GPS/TIFF/IPTC metadata via `CGImageDestination`.
- **600,000-Round PBKDF2-HMAC-SHA256 & Constant-Time Auth:** `PBKDF2KeyDerivator` uses OWASP-compliant 600,000 iterations with 32-byte CSPRNG salts; `URLAutomationGate` compares tokens in constant time; and `BiometricGate` cleanly falls back to `.deviceOwnerAuthentication` when biometrics are unavailable.

---

## 2.5 Category × Platform Audit Segment Matrix (`Build 39` Baseline -> `Build 40+` Bite-Size Segments)

Use this matrix to scope future security, privacy, and regression passes to a single **Category × Platform** cell rather than a monolithic full-codebase sweep:

| Category | Shared / `CurioCore` | `macOS` (`Curio`) | `iPhone & iPad` (`CurioiOS`) | `Widgets & Extensions` |
| :--- | :--- | :--- | :--- | :--- |
| **1. Security, Vault & Privacy** | `SEC-04`, `SEC-05`, `SEC-09`, `SEC-10`, `SEC-11`, `SEC-12`, `SEC-20` (`RESOLVED`) | `SEC-03`, `SEC-04`, `SEC-07`, `SEC-13` (`RESOLVED`) | `SEC-03` (`RESOLVED`) | `SEC-01`, `SEC-21`, `SEC-24` (`RESOLVED`) |
| **2. Onboarding, Guides & Help** | `SEC-11` (`Getting Started` showcase secret rebinding — `RESOLVED`) | `Getting Started` + `TipKit` contextual discovery (zero external network calls) | `Getting Started` + `TipKit` contextual discovery (zero external network calls) | Share Sheet / Widget empty-state guidance respects App Lock (`SEC-01` — `RESOLVED`) |
| **3. UI, HIG & Accessibility** | `CurioPrivacyPolicy` App Lock & Offline Mode state notifications | `SEC-07` (`blurWhenInactive`), `SEC-13` (sheet `NSWindow.sharingType = .none`), `SEC-25` (`CurioAddressMapUI`) (`RESOLVED`) | `SEC-03` (sheet dismissal & `@State` secret scrubbing on lock/background), `SEC-25` (`RESOLVED`) | Redacted App Lock widget snapshots & Dynamic Type cards (`SEC-01` — `RESOLVED`) |
| **4. Collections, Notes, Barcodes & Media** | `SEC-02`, `SEC-06`, `SEC-19` (`RESOLVED`) | `SEC-08` (`ConcealedClipboard` across tokens, pairing URIs, Barcode Studio & `.barcode` inspector rows — `RESOLVED`) | `SEC-08` (`ConcealedClipboard` across tokens, pairing URIs, Barcode Studio & `.barcode` detail rows — `RESOLVED`) | `SEC-23` (Share Extension `NSImageRep` & `UIImage` pixel-bomb bounds — `RESOLVED`) |
| **5. Sync, Import/Export & Automation** | `SEC-01`, `SEC-14`, `SEC-15`, `SEC-16`, `SEC-17`, `SEC-18`, `SEC-20`, `SEC-22` (`RESOLVED`) | `SEC-01` (`curio://` & file-import deferral while locked), `SEC-21`, `SEC-22` (`RESOLVED`) | `SEC-01` (`curio://` & `onOpenURL` deferral while locked), `SEC-21`, `SEC-22` (`RESOLVED`) | `SEC-01` (53 App Intents + Share Target Catalog + Widget Snapshot lock gates), `SEC-21`–`SEC-24` (`RESOLVED`) |

---

## 3. Master Prioritized Findings Index (`SEC-01` – `SEC-25`)

| ID | Severity | Status | Subsystem | Primary File(s) & Lines | Summary |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **SEC-01** | **Critical** | `RESOLVED` (`v2.9.2`) | App Lock / IPC / Intents / Widgets / URLs | `CurioVaultSessionStore.swift:1750-1832`, `CurioWidgetSnapshot.swift:127-245`, `ShareSheetNoteBridge.swift:287-335`, `WorkspaceStore.swift:713-779`, `CurioiOSApp.swift:76-89` | Full-App Lock (`isAppLockEnabled` / `isAppLocked`) is UI-only; bypassed by all 53 Shortcuts, Widgets, Share Catalog, `curio://` URLs, and file imports |
| **SEC-14** | **Critical** | `RESOLVED` (`v2.9.2`) | E2EE LAN Sync (`_curiosync._tcp`) | `CurioSyncCoordinatorAndTransports.swift:1260-1384` | Unauthenticated LAN `.syncAck` TCP frame advances outbound ratchet and permanently skips real peer's sync cursor & epoch rotations |
| **SEC-21** | **Critical** | `RESOLVED` (`v2.9.2`) | Share Extension Keychain & Spool | `WebClipService.swift:914-992`, `ShareSheetNoteBridge.swift:175-181`, `ShareSheetDocumentBridge.swift:813-825`, `Curio.entitlements` | Missing `kSecUseDataProtectionKeychain` on macOS + split-brain file-key fallback causes `Curio.app` to zero-wipe user-shared Notes, Clips, Docs & CSVs |
| **SEC-02** | **High** | `RESOLVED` (`v2.9.2`) | Barcode Studio / Vault Storage | `CurioNotesService.swift:1765-1948` | `syncDocumentBarcodesToSavedStudio` leaks raw barcode secrets & titles into plaintext `saved_barcodes_v1.json` and retains them after lock/delete |
| **SEC-03** | **High** | `RESOLVED` (`v2.9.2`) | iOS & macOS Lock Screen / Modals | `CurioiOSRootView.swift:48-95`, `MobileSettingsDetailViews.swift:417-505`, `WorkspaceStore.swift:2110-2132` | Presented iOS `.sheet`/`.fullScreenCover` modals render *above* `MobileAppLockOverlayView` & blur shield; revealed vault recovery key & macOS editors remain open |
| **SEC-04** | **High** | `RESOLVED` (`v2.9.2`) | Vault Key Management | `SecurityVault.swift:906-918`, `ProSecurityAndSyncModals.swift:718-750` | `importRecoveryKey` overwrites existing Vault Key & deletes RAM-only wrapped DEK without compatibility check or biometric gate on macOS |
| **SEC-05** | **High** | `RESOLVED` (`v2.9.2`) | Archive Import / SQLite Persistence | `SQLiteDatabase.swift:1473-1474, 1653-1735`, `WorkspaceStoreOperationsAndSync.swift:950-1015` | Unauthenticated archive import + `upsertDocumentLocked` executes `DELETE FROM document_values` before vault cipher check, wiping locked records |
| **SEC-10** | **High** | `RESOLVED` (`v2.9.2`) | `NetworkBoundaryGuard` Redirect SSRF | `SecurityVault.swift:1805-1865, 2002-2099` | Same-host HTTP redirects (`307` + `Connection: close`) skip DNS re-verification (`shouldResolveRedirectDNS == false`) while preserving `Authorization` / `X-API-Key` headers |
| **SEC-15** | **High** | `RESOLVED` (`v2.9.2`) | Device Pairing (`approveJoinRequest`) | `SignalSyncEngine.swift:1174-1179`, `CurioSyncCoordinatorAndTransports.swift:1318-1335` | QR pairing exports master Keychain `vaultRecoveryKey` even while Protected Collections are locked (`vaultLockedCannotExportSecrets` unused) |
| **SEC-16** | **High** | `RESOLVED` (`v2.9.2`) | Signal Symmetric Ratchet | `SignalSyncEngine.swift:1580-1635` | `1024` vs `128` step window mismatch + randomized `Dictionary.keys.first` eviction permanently drops out-of-order sync envelopes |
| **SEC-17** | **High** | `RESOLVED` (`v2.9.2`) | LAN Wire Framing & Transport | `CurioSyncCoordinatorAndTransports.swift:1326, 1352, 1464-1505` | Unaligned `UnsafeRawBufferPointer.load(as: UInt32.self)` crashes on `NWConnection` slices; unchunked `>16 MB` batches deadlock LAN sync |
| **SEC-22** | **High** | `RESOLVED` (`v2.9.2`) | Share Spool Drain & Free-Tier Cap | `ShareSheetNoteBridge.swift:549-555`, `ShareSheetDocumentBridge.swift:1265-1315`, `WebClipsWorkspaceSupport.swift:37-85`, `MobileWebClipsViews.swift:58-106` | Head-of-line blocking on `code: 402` stalls unrelated spooled shares, pops Pro Paywall on every app activation forever, and swallows non-402 errors |
| **SEC-06** | **Medium** | `RESOLVED` (`v2.9.2`) | Notes / Cross-Collection Leakage | `CurioNotesService.swift:2183-2244` | `createLinkedNote` / `appendDocumentLinkToNote` writes Protected Collection document titles & `shortID`s into unencrypted `Quick Notes` |
| **SEC-07** | **Medium** | `RESOLVED` (`v2.9.2`) | macOS Privacy Blur Shield | `MainWorkspaceView.swift:312-316` | `blurWhenInactive` on macOS only blurs when viewing an unlocked Protected Collection—missing Global Search, Notes, Pinned, `.secret` fields & App Lock |
| **SEC-08** | **Medium** | `RESOLVED` (`v2.9.2`) | Clipboard Secret Hygiene | `MobileSyncAndSettingsViews.swift:338, 2108, 2116`, `ProSecurityAndSyncModals.swift:1175`, `SettingsAutomationAndGuideTabs.swift` | URL automation tokens and `curio-pair://` optical secrets copied via plain `UIPasteboard`/`NSPasteboard` without `ConcealedClipboard` or 45s auto-clear |
| **SEC-09** | **Medium** | `RESOLVED` (`v2.9.2`) | Keychain Presence Tracking | `SecurityVault.swift:646-656` | `KeychainSecretStore.deleteData` leaves deleted accounts in `presentAccountsDefaultsKey`, causing stale `hasAccount` positives (`isRAMOnlyPassphraseMode` skew) |
| **SEC-18** | **Medium** | `RESOLVED` (`v2.9.2`) | Sync Apply Atomicity & Tombstones | `CurioSyncCoordinatorAndTransports.swift:388-460` | `applyInboundEnvelope` runs across non-atomic transactions and ignores `deleted_entities` tombstones for collections, fields, picklists & saved views |
| **SEC-19** | **Medium** | `RESOLVED` (`v2.9.2`) | SQLite HLC & `SQLBind.blob` | `SQLiteDatabase.swift:1627-1646`, `SQLiteDatabaseSyncAndCodecSupport.swift` | Cleared-field `field_hlc` upsert writes `device_id = ''` and double-increments `physical_ms` + `counter`; `SQLBind.blob(Data())` binds SQL `NULL` |
| **SEC-20** | **Medium** | `RESOLVED` (`v2.9.2`) | Crypto & SQLite Metadata Hardening | `SignalSyncEngine.swift:320-355`, `SQLiteDatabase.swift:1460-1505` | Peer fingerprint omits `fallbackX25519PublicKey` & `kemAlgorithm`; `documents` stores plaintext `card_style`/`cover_display_size` on locked rows; unbounded `sync_change_log` |
| **SEC-23** | **Medium** | `RESOLVED` (`v2.9.2`) | Share Extension Memory / Jetsam | `WebClipShareSheetUI.swift:1142-1149`, `WebClipService.swift:302`, `SecurityVault.swift:1447` | macOS `nsImage.tiffRepresentation` lacks pixel-dimension bomb validation; `secureFetch` buffers 15 MB before 384 KB HTML metadata slice |
| **SEC-24** | **Medium** | `RESOLVED` (`v2.9.2`) | Share Extension Audit Log & Defaults | `WebClipShareSheetUI.swift:278-293, 367, 430, 455`, `WebClipService.swift:861-866` | Fast Save/Cancel drops outbound audit entries; host drain overwrites timestamps with `Date()`; shared App Group `UserDefaults` mutated with `isOfflineModeEnabled = false` |
| **SEC-25** | **Medium** | `RESOLVED` (`v2.9.2`) | Offline Mode / MapKit Geocoding | `CurioAddressMapUI.swift:128-245` | Toggling Offline Mode ON does not cancel active `MKLocalSearch` calls or discard late responses in `CurioAddressGeocoderCache` |
| **SEC-11** | **Low** | `RESOLVED` (`v2.9.2`) | Demo Secret Rebinding | `SecurityVault.swift:1220-1248` | `SecretFieldCipher.rebindSecretValue` preserves unencrypted base64 `"curio.demo.showcase"` envelopes on same-collection duplicate |
| **SEC-12** | **Low** | `RESOLVED` (`v2.9.2`) | CSPRNG & Token Persistence Check | `SecurityVault.swift:1360-1378` | `URLAutomationGate.rotateURLAutomationToken` ignores `SecRandomCopyBytes` return status and swallows `store.writeData` failures via `try?` |
| **SEC-13** | **Low** | `RESOLVED` (`v2.9.2`) | macOS Window Capture & Instant Lock | `WorkspaceStore.swift:2080-2135` | `applyWindowScreenCaptureProtection` misses newly presented sheet `NSWindow`s; `autoLockTimeoutSeconds == 0` does not immediately lock App Lock on `didResignActive` |

---

## 4. Executed Remediation Waves (`v2.9.2` / Build `39` — All Waves Complete)

- **Wave 1 — Critical Data-Loss & Trust-Boundary Fixes (`SEC-01`, `SEC-14`, `SEC-21`):**
  1. Fix App Group spool Keychain sharing (`kSecUseDataProtectionKeychain` gated by entitlement check, deterministic file key on unentitled Direct macOS builds, non-destructive `.quarantine/` fallback instead of `securelyRemoveFile` zero-wiping) (`SEC-21`).
  2. Enforce `CurioPrivacyPolicy.isAppLockEnabled` across `authorizeShortcutsAccess`, `CurioWidgetSnapshot.build` (redacted locked card state), `syncShareTargetCatalogToSpool`, `handleIncomingURL`, and file-import queues (`SEC-01`).
  3. Require Ed25519 challenge-response authentication on LAN `.syncAck` / `.syncEnvelope` frames before producing outbound ratchet steps or committing transport cursors/epoch rotations (`SEC-14`).
- **Wave 2 — High-Severity Security, Vault & Sync Integrity (`SEC-02`–`SEC-05`, `SEC-10`, `SEC-15`–`SEC-17`, `SEC-22`):**
  1. Dismiss/suppress active modals and scrub `@State revealedKey` on lock; restrict `SavedBarcode` persistence for locked collections; require authentication + verifier compatibility in `importRecoveryKey`; and guard `upsertDocumentLocked` against wiping locked `document_values` (`SEC-02`–`SEC-05`).
  2. Always re-resolve DNS asynchronously on every HTTP redirect (`resolveDNS: true` even on same-host `307`) with bounded hop count and pre-request TLS peer-IP validation (`SEC-10`).
  3. Enforce `unlockedSymmetricKey != nil` in `approveJoinRequest`; align `skippedMessageKeys` window (`256`) with deterministic lowest-step FIFO eviction; replace `.load(as: UInt32.self)` with byte-safe big-endian decoding and bound outbound LAN batch sizes; and isolate per-entry errors in all four `drainPending*Spool` loops (`SEC-15`–`SEC-17`, `SEC-22`).
- **Wave 3 — Medium & Low Defense-in-Depth Polish (`SEC-06`–`SEC-09`, `SEC-11`–`SEC-13`, `SEC-18`–`SEC-20`, `SEC-23`–`SEC-25`):**
  1. Redact locked titles in cross-collection Note backlinks; expand macOS `blurWhenInactive`; route tokens/pairing URIs through `ConcealedClipboard`; fix `KeychainSecretStore.deleteData` account removal (`SEC-06`–`SEC-09`).
  2. Wrap `applyInboundEnvelope` in a single atomic SQLite transaction with schema tombstone checks; fix `field_hlc` clear SQL & `SQLBind.blob(Data())`; bind `fallbackX25519PublicKey` + `kemAlgorithm` into peer fingerprints; add `maxBytes` to `secureFetch` & macOS `NSImageRep` pixel guards; flush Share Extension audit logs via `defer`; cancel `MKLocalSearch` on Offline Mode toggle; and close `SEC-11`–`SEC-13` (`SEC-11`–`SEC-13`, `SEC-18`–`SEC-20`, `SEC-23`–`SEC-25`).

---

## 5. Detailed Technical Findings & Remediation Specifications

### SEC-01 — [CRITICAL] Full-App Lock (`isAppLockEnabled`) Enforced Only as a SwiftUI Overlay; Bypassed Across Shortcuts, Widgets, Share Catalog, URLs & File Imports
- **Status:** `RESOLVED` in `v2.9.2` (Build `39`) — Verified by `SecurityPrivacyAuditWave1Tests.swift` + app lock/widget/share boundaries
- **Files:**
  - `Packages/CurioCore/Sources/CurioCore/Store/CurioVaultSessionStore.swift:1750-1832` (`authorizeShortcutsAccess`)
  - `Packages/CurioCore/Sources/CurioCore/Store/CurioWidgetSnapshot.swift:127-245` (`CurioWidgetSnapshot.build`)
  - `Packages/CurioCore/Sources/CurioCore/WebClips/ShareSheetNoteBridge.swift:287-335` (`buildShareTargetNoteCatalogEntries`)
  - `Packages/CurioCore/Sources/CurioCore/WebClips/ShareSheetDocumentBridge.swift:1010-1085` (`syncShareTargetCatalogToSpool`)
  - `Curio/ViewModels/WorkspaceStore.swift:713-779`, `Curio/App/CurioApp.swift:225-247`
  - `CurioiOS/CurioiOSApp.swift:76-89`, `CurioiOS/ViewModels/MobileWorkspaceStore.swift:410-475`
- **Root Cause:** `CurioPrivacyPolicy.shared.isAppLockEnabled` and `WorkspaceStore.isAppLocked` / `MobileWorkspaceStore.isAppLocked` only mount a visual `ZStack` overlay inside the main app window. Standard collections (`collection.isLocked == false`), Quick Notes, and Saved Barcodes remain plaintext in SQLite/JSON, and none of the external/headless entry points check `isAppLockEnabled`:
  1. **Apple Shortcuts (all 53 intents):** `authorizeShortcutsAccess` checks `collection.isLocked` and `shortcutsLockedVaultPolicy`, never `privacyPolicy.isAppLockEnabled`. Every non-vault collection, document, note, CSV export, and mutation intent runs without authentication while the app is locked.
  2. **Home Screen & Desktop Widgets:** `CurioWidgetSnapshot.build` writes pinned documents, metrics, recent items, and notes into `curio_widget_snapshot_v1.json` even when `isAppLockEnabled == true`.
  3. **Share Extension Target Catalog:** `syncShareTargetCatalogToSpool` and `buildShareTargetNoteCatalogEntries` mirror unlocked collection names, field schemas, notebook names, and up to `maxMirroredShareNotes` note titles + 90-character body previews into `curio_share_catalog_v1.sealed` regardless of `isAppLockEnabled`.
  4. **`curio://` Deep Links & File-Open Imports:** `onOpenURL` / `application(_:open:)` invoke `handleIncomingURL` while `isAppLocked == true`, mutating active navigation state underneath the lock screen or immediately importing `.curioarchive` / `.json` / `.csv` / `.tsv` files without unlocking first.
- **Remediation:**
  - Persist `isAppLockEnabled` inside `curio_privacy_state_v1.json` / App Group container so out-of-process intents, widgets, and extensions can read it deterministically.
  - In `authorizeShortcutsAccess` (and unscoped global intents such as Find Collections, Notes, Export, and Summaries), when `privacyPolicy.isAppLockEnabled` is `true`, enforce `shortcutsLockedVaultPolicy` (`.denyAccess` throws locked error; `.requireBiometrics` triggers `BiometricGate` and ephemerally scopes access).
  - When `isAppLockEnabled` is `true` (or add a user toggle defaulting to redacted when App Lock is active), emit a redacted `"Curio Locked"` `CurioWidgetSnapshot` and omit note body previews / sensitive catalog metadata from the Share Extension catalog.
  - Queue incoming `curio://` URLs and `.onOpenURL` file imports in `pendingLockedURLs: [URL]` whenever `isAppLocked == true`, executing them only after `unlockApp()` succeeds.

---

### SEC-14 — [CRITICAL] Unauthenticated LAN `.syncAck` Frame Hijacks Outbound Ratchet & Permanently Skips Real Peer's Sync Cursor and Epoch Rotations
- **Status:** `RESOLVED` in `v2.9.2` (Build `39`) — Verified by `SecurityPrivacyAuditWave1Tests.swift` + app lock/widget/share boundaries
- **Files:** `Packages/CurioCore/Sources/CurioCore/Sync/CurioSyncCoordinatorAndTransports.swift:1260-1384`
- **Root Cause:** `LocalPeerSyncService` accepts raw length-prefixed JSON `LocalPeerWireFrame` messages over Bonjour TCP (`_curiosync._tcp`). In `processInboundFrame` (`line 1364`), `case .syncAck:` verifies **no Ed25519 signature or session proof**. If `frame.senderDeviceID` is `nil` (or a spoofed trusted peer UUID), `resolveLANTransportID` (`line 1288`) selects the trusted peer (`lan:<peerUUID>`), calls `produceOutboundEnvelopeIfNeeded(..., deferCursorCommit: true)` (immediately advancing `senderNextStep` in Keychain), returns the sealed envelope + `pendingEpochRotations`, and inside `handleInboundConnection` (`lines 1268-1279`) **commits `confirmOutboundDelivery(forTransport:)` and `confirmEpochRotationsDelivered` as soon as `conn.send` finishes**. Any unauthenticated host on local Wi-Fi can silently blackhole deltas and revocation epoch rotations meant for legitimate peers and desynchronize the symmetric ratchet past its 1,024-step window.
- **Remediation:**
  - Never advance `senderNextStep` or commit `confirmOutboundDelivery` / `confirmEpochRotationsDelivered` in response to an unauthenticated `.syncAck`.
  - Require every LAN sync request (`syncPull` / `syncAck`) to carry `senderDeviceID`, a fresh random/monotonic challenge nonce (or timestamp within a replay-checked window + connection-bound ephemeral nonce), and an Ed25519 signature verified against `keyring.trustedPeers`.
  - Only commit `confirmOutboundDelivery(forTransport:)` when the peer returns a **signed receipt** authenticating the exact `blindedEnvelopeID` / `endSeq` / `epochNumber` after applying the envelope.

---

### SEC-21 — [CRITICAL] Split-Brain App Group Spool Key & Legacy macOS Keychain ACL Cause Silent Zero-Wipe of Shared User Data
- **Status:** `RESOLVED` in `v2.9.2` (Build `39`) — Verified by `SecurityPrivacyAuditWave1Tests.swift` + app lock/widget/share boundaries
- **Files:**
  - `Packages/CurioCore/Sources/CurioCore/WebClips/WebClipService.swift:829-838, 914-992`
  - `Packages/CurioCore/Sources/CurioCore/WebClips/ShareSheetNoteBridge.swift:175-181`
  - `Packages/CurioCore/Sources/CurioCore/WebClips/ShareSheetDocumentBridge.swift:813-825, 897-909`
  - `Curio/Curio.entitlements`, `CurioShareExtension/CurioShareExtension.entitlements`, `Curio/CurioAppStore.entitlements`, `CurioShareExtension/CurioShareExtensionAppStore.entitlements`
- **Root Cause:**
  1. On macOS, `WebClipSpoolQueue.resolveOrCreateSpoolKey` passes `kSecAttrAccessGroup` without `kSecUseDataProtectionKeychain: true`. macOS routes the item into legacy `login.keychain-db` with a per-executable `SecACL` trusting only `Curio.app`, triggering a `SecurityAgent` password prompt when `CurioShareExtension` runs (while Direct/Developer-ID `Curio.entitlements` omit `keychain-access-groups` altogether).
  2. When the user cancels the prompt—or on iOS/macOS when `SecItemCopyMatching` returns transient `errSecInteractionNotAllowed` (`-25308`)—`resolveOrCreateSpoolKey` does not throw; it silently falls through to `<AppGroup>/.keys/spool_key_v1.bin` (`Key B`).
  3. Items saved in the Share Extension under `Key B` fail `AES.GCM.open` when `Curio.app` drains using `Key A`, and all four `peek*Drafts` methods immediately execute `securelyRemoveFile(at:)`—overwriting user files with zeros and deleting them permanently.
- **Remediation:**
  - Pass `kSecUseDataProtectionKeychain as String: true` on iOS and on macOS builds whose runtime `SecTaskCopyValueForEntitlement` includes `52ZFU5Q53N.com.curiodb.app.shared` in `keychain-access-groups`; on unentitled Direct macOS builds, bypass legacy `login.keychain-db` so both host and extension deterministically share `<AppGroup>/.keys/spool_key_v1.bin` (`0600`).
  - Throw on transient/auth Keychain errors (`errSecInteractionNotAllowed`, `errSecAuthFailed`, `errSecUserCanceled`) instead of minting a divergent fallback key.
  - On `AES.GCM.open` failure during host drain, try `.keys/spool_key_v1.bin` as a secondary recovery key before failing, and move unreadable envelopes into `<AppGroup>/.quarantine/` (bounded cap) instead of calling `securelyRemoveFile`.

---

### SEC-02 — [HIGH] `syncDocumentBarcodesToSavedStudio` Leaks Protected Barcode Secrets to Plaintext JSON & Retains Orphans After Lock/Delete
- **Status:** `RESOLVED` in `v2.9.2` (Build `39`) — Verified by `SecurityPrivacyAuditWave2Tests.swift` + modal/keychain/sync boundaries
- **File:** `Packages/CurioCore/Sources/CurioCore/Store/CurioNotesService.swift:1765-1948`
- **Root Cause:** Whenever a document containing `.barcode` values is saved or unlocked, `syncDocumentBarcodesToSavedStudio` copies the document title, full barcode payload (`WIFI:S:...;P:...`, `otpauth://totp/...`, AAMVA driver's license data, Matter setup payloads), notes, and `linkedDocumentID` into plaintext `saved_barcodes_v1.json`. Locking the collection (`setCollectionLocked(..., true)`), locking the vault session, or deleting the document/collection never removes or encrypts those entries—leaving them readable in plaintext on disk and visible inside Barcode Studio while locked.
- **Remediation:**
  - Never mirror `.barcode` fields belonging to `collection.isLocked == true` collections into plaintext `saved_barcodes_v1.json` (or seal locked-collection `SavedBarcode` payloads with `CurioVaultKeyManager` and hide them in UI while locked).
  - When a collection transitions `isLocked = false -> true`, or when a document/collection is deleted, immediately purge/encrypt matching `linkedDocumentID` entries from `savedBarcodes` and rewrite `saved_barcodes_v1.json` atomically.

---

### SEC-03 — [HIGH] Modal Sheets Render Above iOS App Lock & Blur Overlays; Revealed Vault Key & macOS Editors Persist Across Lock
- **Status:** `RESOLVED` in `v2.9.2` (Build `39`) — Verified by `SecurityPrivacyAuditWave2Tests.swift` + modal/keychain/sync boundaries
- **Files:** `CurioiOS/Views/CurioiOSRootView.swift:48-95`, `CurioiOS/Views/MobileSettingsDetailViews.swift:417-505`, `Curio/ViewModels/WorkspaceStore.swift:2110-2132`
- **Root Cause:**
  1. On iOS, `MobileAppLockOverlayView` and the `blurWhenInactive` privacy overlay sit inside `CurioiOSRootView`'s SwiftUI `ZStack`. Any presented UIKit-backed `.sheet` or `.fullScreenCover` (Document Editor, Settings, `VaultDecryptionKeyPage`, Barcode Studio, Notes, QR Pairing) renders in a separate UIKit presentation controller **on top of** `MobileAppLockOverlayView` and the App Switcher blur shield, remaining completely visible and interactive while `isAppLocked == true`.
  2. `VaultDecryptionKeyPage` stores `@State private var revealedKey: String?` (`MobileSettingsDetailViews.swift:417`) and never clears it on `scenePhase != .active` or vault lock.
  3. On macOS, `WorkspaceStore.lockAppNow()` (`WorkspaceStore.swift:2110-2132`) clears `isShowingSettings` but leaves `documentEditorSession` and other workspace modals open with unsaved plaintext field buffers in RAM.
- **Remediation:**
  - Host the iOS App Lock & inactive-blur shield inside a dedicated top-level `UIWindow` (`windowLevel = .alert + 1`)—or explicitly dismiss/stash active sheets when `lockAppNow()` / `lockAllProtectedCollections()` fires—and clear `revealedKey = nil` on `.inactive`/`.background` and `.curioVaultDidLock`.
  - On macOS, close or suspend active modals (`documentEditorSession`, Barcode Studio, Pairing, Vault Key sheet) inside `lockAppNow()` and `lockAllProtectedCollections()`.

---

### SEC-04 — [HIGH] Unauthenticated Destructive Vault Recovery Key Overwrite (`importRecoveryKey`)
- **Status:** `RESOLVED` in `v2.9.2` (Build `39`) — Verified by `SecurityPrivacyAuditWave2Tests.swift` + modal/keychain/sync boundaries
- **Files:** `Packages/CurioCore/Sources/CurioCore/Security/SecurityVault.swift:906-918`, `Curio/Views/Modals/ProSecurityAndSyncModals.swift:718-750`
- **Root Cause:** Unlike `restoreKeychainMode(withRecoveryKey:)` (`SecurityVault.swift:847-875`), which verifies a candidate key against `verifierAccount` before writing, `importRecoveryKey(_:)` unconditionally deletes `wrappedDEKAccount` (destroying RAM-Only Passphrase Mode) and overwrites both `recoveryKeyAccount` and `verifierAccount`. On macOS, `VaultDecryptionKeySheet` exposes **"Import Key onto This Mac"** without requiring `BiometricGate` or current passphrase verification first, permanently orphaning all existing encrypted collections and `.cenc` media on mismatch.
- **Remediation:**
  - Require biometric / device-owner or current passphrase verification before allowing recovery key import when a local vault already exists.
  - Validate the imported key against `verifierAccount` whenever encrypted rows/verifier exist; if mismatched, block by default (or require an explicit typed destructive-reset confirmation warning that existing local encrypted collections will become permanently unreadable).

---

### SEC-05 — [HIGH] Unauthenticated Archive Import & `upsertDocumentLocked` Wipe Encrypted `document_values` While Vault Is Locked
- **Status:** `RESOLVED` in `v2.9.2` (Build `39`) — Verified by `SecurityPrivacyAuditWave2Tests.swift` + modal/keychain/sync boundaries
- **Files:** `Packages/CurioCore/Sources/CurioCore/Database/SQLiteDatabase.swift:1473-1474, 1653-1735`, `Curio/ViewModels/WorkspaceStoreOperationsAndSync.swift:950-1015`
- **Root Cause:** `SQLiteDatabase.upsertDocumentLocked` executes `DELETE FROM document_values WHERE doc_id = ?;` and `DELETE FROM document_links WHERE source_doc_id = ?;` (`lines 1473-1474`) *before* iterating `document.values` and checking `vaultCipher.encryptRecordValue`. If a `.json` archive contains a document belonging to a locked collection (`is_locked == 1` in SQLite) with `values: [:]` while the vault is locked (`isVaultKeyAvailable == false`), the `for` loop executes zero iterations—never throwing `CurioSecurityError.vaultLocked`—and commits the deletion of all encrypted `document_values` and `document_links` for that document.
- **Remediation:**
  - At the very top of `upsertDocumentLocked` (and `bulkUpsertArchive`), before any `DELETE` or `INSERT`, check `if collectionIsLocked && !vaultCipher.isUnlocked { throw CurioSecurityError.vaultLocked }`.
  - Gate workspace archive imports that touch any existing `isLocked` collection behind vault unlock + App Lock unlock.

---

### SEC-10 — [HIGH] Same-Host HTTP Redirects Skip DNS Re-Verification While Preserving Credentials (`NetworkBoundaryGuard`)
- **Status:** `RESOLVED` in `v2.9.2` (Build `39`) — Verified by `SecurityPrivacyAuditWave2Tests.swift` + modal/keychain/sync boundaries
- **File:** `Packages/CurioCore/Sources/CurioCore/Security/SecurityVault.swift:1805-1865, 2002-2099`
- **Root Cause:**
  1. In `RedirectValidatingDelegate.urlSession(_:task:willPerformHTTPRedirection:newRequest:completionHandler:)` (`line 2004`), Curio sets `let shouldResolveRedirectDNS = (origHost == nil) || (origHost != nextHost)`. An attacker server (`TTL=1`) can wait 1.1s for DNS cache expiry and return `307 Temporary Redirect` (`Connection: close`) to `https://same-host.attacker.example/internal`. Because `origHost == nextHost`, **`shouldResolveRedirectDNS` is `false`** (zero pre-flight DNS validation on the redirect!), while `isSameOrigin == true` (`line 2040`) preserves `Authorization`, `X-API-Key`, and `api_key` query parameters when `URLSession` opens a fresh socket to rebound `127.0.0.1` / RFC1918.
  2. `didFinishCollecting` (`line 2067`) checks `remoteAddress` *after* the HTTP request and headers have already been transmitted over the socket, and cross-host redirects block `URLSession`'s serial `delegateQueue` synchronously via `DispatchSemaphore.wait`.
- **Remediation:**
  - Always re-resolve DNS (`resolveDNS: true`) asynchronously inside `Task { ... completionHandler(...) }` on **every** redirect (including `origHost == nextHost`), and enforce `maxRedirectHops = 5`.
  - Pin outbound connections or verify the connected socket peer IP prior to HTTP request transmission so headers/bodies are never sent to private/loopback addresses on `TTL=0` DNS rebinding.

---

### SEC-15 — [HIGH] Device Pairing (`approveJoinRequest`) Exports Master Keychain Recovery Key While Protected Collections Are Locked
- **Status:** `RESOLVED` in `v2.9.2` (Build `39`) — Verified by `SecurityPrivacyAuditWave2Tests.swift` + modal/keychain/sync boundaries
- **Files:** `Packages/CurioCore/Sources/CurioCore/Sync/SignalSyncEngine.swift:1174-1179`, `Packages/CurioCore/Sources/CurioCore/Sync/CurioSyncCoordinatorAndTransports.swift:1318-1335`
- **Root Cause:** Although `CurioSyncError.vaultLockedCannotExportSecrets` is defined (`SignalSyncEngine.swift:18`), `approveJoinRequest` never checks whether the user currently has the vault unlocked (`vaultKeyManager.unlockedSymmetricKey != nil`), unconditionally calling `try? vaultKeyManager.ensureProvisionedAndReadRecoveryKey()` and sealing `vaultRecoveryKey` into `SyncEpochGrantPayload`.
- **Remediation:**
  - Require explicit biometric/passphrase authentication when opening a QR Pairing Host session (and inside `approveJoinRequest` require `vaultKeyManager.unlockedSymmetricKey != nil` whenever a vault verifier exists, otherwise throwing `CurioSyncError.vaultLockedCannotExportSecrets`).

---

### SEC-16 — [HIGH] Random `Dictionary.keys.first` Eviction & `1024` vs. `128` Window Mismatch in `skippedMessageKeys`
- **Status:** `RESOLVED` in `v2.9.2` (Build `39`) — Verified by `SecurityPrivacyAuditWave2Tests.swift` + modal/keychain/sync boundaries
- **File:** `Packages/CurioCore/Sources/CurioCore/Sync/SignalSyncEngine.swift:1580-1635`
- **Root Cause:** `peekInboundMessageKey` permits `step - expectedStep <= 1024`, staging up to 1,024 skipped message keys and advancing `receiverNextStepByPeer` past them. Immediately afterward, `commitInboundMessageKey` prunes `while s.skippedMessageKeys.count > 128` using `s.skippedMessageKeys.keys.first`—which in Swift uses per-process randomized SipHash bucket order—evicting newly staged skipped keys at random and permanently preventing delayed envelopes from ever decrypting (`replayOrDuplicateStep`).
- **Remediation:**
  - Unify the maximum skip window and cache capacity (e.g., `maxSkippedStepsPerPeer = 256`, `maxTotalSkippedKeys = 512`) and store creation timestamps or `(epoch, step)` metadata so pruning deterministically evicts the oldest lowest-step keys FIFO.

---

### SEC-17 — [HIGH] Remote Unaligned Pointer Trap (`load(as: UInt32.self)`) & `16 MB` Unchunked LAN Sync Deadlock
- **Status:** `RESOLVED` in `v2.9.2` (Build `39`) — Verified by `SecurityPrivacyAuditWave2Tests.swift` + modal/keychain/sync boundaries
- **File:** `Packages/CurioCore/Sources/CurioCore/Sync/CurioSyncCoordinatorAndTransports.swift:1326, 1352, 1464-1505`
- **Root Cause:**
  1. `receiveFramedMessage` (`line 1489`) executes `data.withUnsafeBytes { $0.load(as: UInt32.self).bigEndian }`. `NWConnection.receive` frequently returns `Data` backed by unaligned `DispatchData` sub-slices; `UnsafeRawBufferPointer.load(as: UInt32.self)` triggers a fatal runtime alignment trap (`Fatal error: load from misaligned raw pointer`) when `baseAddress` is not 4-byte aligned. (Audit all `.load(as:)` sites including `PaddedSealedEnvelope` unpadding.)
  2. `processInboundFrame` hardcodes `includeFullOriginals: true`; once an outbound delta batch exceeds `maxWireFrameBytes` (`16 MB`), `sendFramedMessage` transmits it unchecked and caches it in `stagedOutboundByTransport`, while `receiveFramedMessage` permanently rejects `length > 16 MB`, wedging LAN sync forever.
- **Remediation:**
  - Replace every `.load(as: UInt32.self)` on network/file buffers with byte-wise big-endian assembly (`(UInt32(b0) << 24) | (UInt32(b1) << 16) | (UInt32(b2) << 8) | UInt32(b3)`).
  - Paginate `produceOutboundEnvelopeIfNeeded` by total serialized byte budget (e.g., `<= 4 MB` per envelope) so frames always fit comfortably inside `PaddedSealedEnvelope` buckets and `maxWireFrameBytes`.

---

### SEC-22 — [HIGH] Share Spool Head-of-Line Deadlock, Infinite Pro Paywall Loop & Swallowed Drain Errors
- **Status:** `RESOLVED` in `v2.9.2` (Build `39`) — Verified by `SecurityPrivacyAuditWave2Tests.swift` + modal/keychain/sync boundaries
- **Files:**
  - `Packages/CurioCore/Sources/CurioCore/WebClips/ShareSheetNoteBridge.swift:549-555`
  - `Packages/CurioCore/Sources/CurioCore/WebClips/ShareSheetDocumentBridge.swift:1265-1315`
  - `Packages/CurioCore/Sources/CurioCore/WebClips/WebClipService.swift:1147-1153`
  - `Curio/Views/WebClipsWorkspaceSupport.swift:37-85`, `CurioiOS/Views/MobileWebClipsViews.swift:58-106`
- **Root Cause:** All four `drainPending*Spool` methods run `try ingest*(entry.payload)` unguarded inside `for entry in entries`, while callers wrap `drainPending*` in `try?`. If `entries[0]` throws `code: 402` (Free-tier 100-item cap), all subsequent valid shares (Existing Note appends or shares into non-full collections/notebooks) are permanently blocked behind `entries[0]`, and `entries[0]` remains on disk—firing `vaultSessionDidHitFreeTierLimit()` and popping the Pro Paywall modal on **every single app activation** indefinitely.
- **Remediation:**
  - Catch errors per-entry inside all four `drainPending*Spool` loops so valid subsequent entries still commit and acknowledge.
  - Record already-notified blocked spool entry IDs so the Pro Paywall prompts at most once per blocked share, provide a UI banner/action to retry or clear blocked spooled shares, and include `isAtFreeTierCap: Bool` in `ShareTargetCatalog`.

---

### SEC-06 — [MEDIUM] Cross-Collection Note Linking Leaks Protected Document Titles into Plaintext `Quick Notes`
- **Status:** `RESOLVED` in `v2.9.2` (Build `39`) — Verified by `SecurityPrivacyAuditWave3Tests.swift` + clipboard/blur/window/offline guards
- **File:** `Packages/CurioCore/Sources/CurioCore/Store/CurioNotesService.swift:2183-2244`
- **Root Cause:** `createLinkedNote(forDocumentID:...)` and `appendDocumentLinkToNote` default to the unencrypted `Quick Notes` notebook (`isLocked == false`) and embed `[[doc:<shortID>|<plaintextTitle>]]` + `# <plaintextTitle>` into `notes_workspace_v1.json`, leaking protected document titles even after the source collection locks.
- **Remediation:** When linking a document from a Protected Collection (`col.isLocked == true`), either route the note into a locked Notebook matching that collection or write a redacted markdown token (`[[doc:<shortID>]]`) without storing the plaintext title inside an unlocked notebook.

---

### SEC-07 — [MEDIUM] macOS `blurWhenInactive` Shield Covers Only Unlocked Protected Collections
- **Status:** `RESOLVED` in `v2.9.2` (Build `39`) — Verified by `SecurityPrivacyAuditWave3Tests.swift` + clipboard/blur/window/offline guards
- **File:** `Curio/Views/MainWorkspaceView.swift:312-316`
- **Root Cause:** Unlike iOS (`CurioiOSRootView.swift:81`), macOS computes `shouldShowPrivacyBlur` as `blurWhenInactive && !isAppActive && (activeCollection?.isLocked == true && isCollectionUnlocked)`, leaving `All Pinned`, Global Search results, Notes, Barcode Studio, revealed `.secret` fields in standard collections, and `isAppLockEnabled` workspaces unblurred in Mission Control / screen sharing when Curio loses focus.
- **Remediation:** Align macOS `shouldShowPrivacyBlur` with iOS: blur whenever `CurioPrivacyPolicy.shared.blurWhenInactive && !isAppActive` (especially whenever `isAppLockEnabled`, any protected collection/notebook is unlocked, or any `.secret` field is revealed).

---

### SEC-08 — [MEDIUM] Automation Tokens & Optical Pairing URIs Copied Without `ConcealedClipboard` / Auto-Clear
- **Status:** `RESOLVED` in `v2.9.2` (Build `39`) — Verified by `SecurityPrivacyAuditWave3Tests.swift` + clipboard/blur/window/offline guards
- **Files:** `CurioiOS/Views/MobileSyncAndSettingsViews.swift:338, 2108, 2116`, `Curio/Views/Modals/ProSecurityAndSyncModals.swift:1175`, `Curio/Views/Modals/SettingsAutomationAndGuideTabs.swift`
- **Root Cause:** `URLAutomationToken` and `curio-pair://v1?...` pairing offers (containing the 256-bit `opticalSecret`) are written directly to `UIPasteboard.general.string` / `NSPasteboard.general` instead of `ConcealedClipboard` (`org.nspasteboard.ConcealedType`, `localOnly: true`, 45-second expiration), exposing them to Universal Clipboard sync and third-party clipboard managers.
- **Remediation:** Route all token, recovery-key, and pairing-offer copy actions through `ConcealedClipboard` with `localOnly` and automatic expiration.

---

### SEC-09 — [MEDIUM] `KeychainSecretStore.deleteData` Fails to Purge Deleted Accounts from `presentAccountsDefaultsKey`
- **Status:** `RESOLVED` in `v2.9.2` (Build `39`) — Verified by `SecurityPrivacyAuditWave3Tests.swift` + clipboard/blur/window/offline guards
- **File:** `Packages/CurioCore/Sources/CurioCore/Security/SecurityVault.swift:646-656`
- **Root Cause:** `KeychainSecretStore.writeData` records account names in `UserDefaults` (`curio.security.keychainPresentAccounts.v2`) so `hasAccount(_:)` avoids Keychain prompts, but `deleteData(account:)` never removes the deleted account from that set. After switching from Keychain Mode to RAM-Only Passphrase Mode (which deletes `recoveryKeyAccount`), `hasAccount(recoveryKeyAccount)` still returns `true`, skewing `isRAMOnlyPassphraseMode` checks.
- **Remediation:** Remove `account` from `presentAccountsDefaultsKey` inside `deleteData(account:)` whenever `SecItemDelete` returns `errSecSuccess` or `errSecItemNotFound`.

---

### SEC-18 — [MEDIUM] Non-Atomic `applyInboundEnvelope` & Missing Schema Entity Tombstone Checks
- **Status:** `RESOLVED` in `v2.9.2` (Build `39`) — Verified by `SecurityPrivacyAuditWave3Tests.swift` + clipboard/blur/window/offline guards
- **File:** `Packages/CurioCore/Sources/CurioCore/Sync/CurioSyncCoordinatorAndTransports.swift:388-460`
- **Root Cause:** `applyInboundEnvelope` commits dozens of individual SQLite transactions across collections, picklists, fields, saved views, documents, and deletions (leaving partial workspace state if mid-batch validation throws before `commitInboundMessageKey`), and checks `fetchDeletedEntityTombstones` only for `"document"` (`line 456`)—allowing `startSeq == 0` snapshots from newly linked or lagging peers to resurrect deleted collections, fields, picklists, and saved views.
- **Remediation:** Execute all SQLite mutations in `applyInboundEnvelope` inside a single `BEGIN IMMEDIATE` transaction, and filter `upsertedCollections`, `upsertedPicklists`, `upsertedFields`, and `upsertedSavedViews` against `deleted_entities` tombstones.

---

### SEC-19 — [MEDIUM] Broken `field_hlc` Upsert SQL on Cleared Fields & `SQLBind.blob(Data())` Binding `NULL`
- **Status:** `RESOLVED` in `v2.9.2` (Build `39`) — Verified by `SecurityPrivacyAuditWave3Tests.swift` + clipboard/blur/window/offline guards
- **Files:** `Packages/CurioCore/Sources/CurioCore/Database/SQLiteDatabase.swift:1627-1646`, `Packages/CurioCore/Sources/CurioCore/Database/SQLiteDatabaseSyncAndCodecSupport.swift`
- **Root Cause:**
  1. When fields are cleared on document update, `upsertDocumentLocked` inserts `device_id = ''` into `field_hlc` and on conflict updates `physical_ms = MAX(field_hlc.physical_ms + 1, excluded.physical_ms)` while *also* incrementing `counter = field_hlc.counter + 1` whenever `excluded.physical_ms <= field_hlc.physical_ms` (corrupting HLC tie-breaking and inflating physical timestamps ahead of wall-clock time).
  2. `SQLBind.blob(Data())` calls `data.withUnsafeBytes` where `baseAddress` can be `nil` for empty `Data()`, causing `sqlite3_bind_blob(..., nil, 0, ...)` to bind SQL `NULL` rather than an empty `X''` blob (violating `NOT NULL` blob columns or misrepresenting zero-byte values).
- **Remediation:** Advance `HybridLogicalClock` properly with the local `syncDeviceID` when stamping cleared fields in `field_hlc`, and pass a non-null static dummy pointer when binding 0-byte `Data` to `sqlite3_bind_blob`.

---

### SEC-20 — [MEDIUM] Safety Number Omits `fallbackX25519PublicKey`; Locked `documents` Rows Leak Card Layout Columns; Unbounded `sync_change_log`
- **Status:** `RESOLVED` in `v2.9.2` (Build `39`) — Verified by `SecurityPrivacyAuditWave3Tests.swift` + clipboard/blur/window/offline guards
- **Files:** `Packages/CurioCore/Sources/CurioCore/Sync/SignalSyncEngine.swift:320-355`, `Packages/CurioCore/Sources/CurioCore/Database/SQLiteDatabase.swift:1460-1505`
- **Root Cause:**
  1. `TrustedPeerDevice.publicKeyFingerprint` hashes `ed25519PublicKey` + `kemPublicKey` (`X-Wing`) without hashing `kemAlgorithm` or `fallbackX25519PublicKey`, leaving the classical fallback key unauthenticated by the QR optical commitment during cross-OS downgrade pairing.
  2. `SQLiteDatabase.upsertDocumentLocked` blanks `summary_title`/`summary_subtitle` when `collectionIsLocked == true`, but still writes `card_style`, `cover_display_size`, and `card_preview_field_id` in plaintext columns on `documents`.
  3. `sync_change_log` and `deleted_entities` grow monotonically with no compaction horizon across `exportedChangeSeq` watermarks.
- **Remediation:** Include length-prefixed `kemAlgorithm` and `fallbackX25519PublicKey` in a v2 fingerprint/transcript (with clean v1 migration); zero out plaintext presentation columns on locked `documents` rows (storing them inside the encrypted record envelope); and prune `sync_change_log` entries below the minimum acknowledged peer sequence watermark.

---

### SEC-23 — [MEDIUM] Share Extension Memory Bounds: Unchecked macOS `NSImage.tiffRepresentation` & 15 MB `secureFetch` Buffering
- **Status:** `RESOLVED` in `v2.9.2` (Build `39`) — Verified by `SecurityPrivacyAuditWave3Tests.swift` + clipboard/blur/window/offline guards
- **Files:** `Curio/ShareExtensionShared/WebClipShareSheetUI.swift:1129-1149`, `Packages/CurioCore/Sources/CurioCore/WebClips/WebClipService.swift:302`, `Packages/CurioCore/Sources/CurioCore/Security/SecurityVault.swift:1447`
- **Root Cause:** On AppKit (`WebClipShareSheetUI.swift:1142-1149`), `loadSanitizedImagePayload` calls `nsImage.tiffRepresentation` without first checking `NSImageRep.pixelsWide` / `pixelsHigh` against `MediaVault.maxDimensionPixels` / `maxSingleFramePixels` (unlike the `#if canImport(UIKit)` branch above it). In addition, `NetworkBoundaryGuard.secureFetch` always allows up to 15 MB in memory even when `WebClipMetadataParser.fetchMetadata` only inspects `maxHTMLScanBytes` (`384 KB`).
- **Remediation:** Validate `nsImage.representations` pixel dimensions prior to bitmap encoding on macOS, and add an explicit `maxBytes: Int = NetworkBoundaryGuard.maxPayloadBytes` parameter (with early stream cutoff for `<head>` metadata scans) to `NetworkBoundaryGuard.secureFetch`.

---

### SEC-24 — [MEDIUM] Share Extension Outbound Audit Log Drops Early-Exit Entries, Overwrites Timestamps & Mutates Shared App Group Defaults
- **Status:** `RESOLVED` in `v2.9.2` (Build `39`) — Verified by `SecurityPrivacyAuditWave3Tests.swift` + clipboard/blur/window/offline guards
- **Files:** `Curio/ShareExtensionShared/WebClipShareSheetUI.swift:278-293, 367, 430, 455`, `Packages/CurioCore/Sources/CurioCore/WebClips/WebClipService.swift:846-873`
- **Root Cause:**
  1. `spool.recordShareExtensionAuditEntries(onlinePolicy.recentOutboundRequests)` runs only after `runBoundedMetadataEnrichment` finishes without a `defer` block; tapping **Save** or **Cancel** mid-enrichment cancels `loadTask` and drops completed outbound attempts from the Privacy & Security Outbound Request Log.
  2. `drainShareExtensionAuditEntries` ignores `rec.timestamp`, calling `policy.recordOutboundAttempt(...)` with `Date()` at drain time.
  3. `CurioPrivacyPolicy(defaults: sharedDefaults)` in `loadExtensionItems` sets `onlinePolicy.isOfflineModeEnabled = false`, writing `curio.privacy.offlineModeEnabled = false` into the shared App Group `UserDefaults` plist.
- **Remediation:** Use an isolated in-memory `CurioPrivacyPolicy` inside the Share Extension that re-queries `spool.isOfflineModeEnabledInSharedContainer()` before each network step, flush `recentOutboundRequests` inside a `defer` block, and pass `timestamp: rec.timestamp` into `recordOutboundAttempt`.

---

### SEC-25 — [MEDIUM] Enabling Offline Mode Does Not Cancel Active `MKLocalSearch` Requests in `CurioAddressGeocoderCache`
- **Status:** `RESOLVED` in `v2.9.2` (Build `39`) — Verified by `SecurityPrivacyAuditWave3Tests.swift` + clipboard/blur/window/offline guards
- **File:** `Curio/DesignSystem/CurioAddressMapUI.swift:128-245`
- **Root Cause:** `CurioAddressGeocoderCache.geocode` spawns an unstructured `Task` (`inFlightTasks[key]`) executing `MKLocalSearch.start()` without retaining the `MKLocalSearch` handle or observing `.curioOfflineModeDidChange`. Toggling **Offline Mode ON** unmounts SwiftUI `Map` views, but in-flight `MKLocalSearch` requests finish over the network and write coordinates to disk cache while Offline Mode is active.
- **Remediation:** Track active `MKLocalSearch` instances in `CurioAddressGeocoderCache`, observe `.curioOfflineModeDidChange` to call `search.cancel()` and cancel `inFlightTasks` immediately when Offline Mode turns ON, and guard `saveDiskCache()` behind `!CurioPrivacyPolicy.shared.isOfflineModeEnabled`.

---

### SEC-11, SEC-12 & SEC-13 — [LOW] Defense-in-Depth Hardening
- **Status:** `RESOLVED` in `v2.9.2` (Build `39`) — Verified by `SecurityPrivacyAuditWave3Tests.swift` + macOS `WorkspaceStore` window/auto-lock guards
- **SEC-11 (`SecurityVault.swift:1220-1248`):** `SecretFieldCipher.rebindSecretValue` short-circuits when `fromCollectionID == toCollectionID && fromFieldID == toFieldID`, preserving unencrypted `"curio.demo.showcase"` base64 envelopes when duplicating a starter showcase document in place when a real Vault key is already provisioned. Always upgrade `"curio.demo.showcase"` values to `"curio.secret.v1"` AES-256-GCM whenever `keyManager` is unlocked/provisioned.
- **SEC-12 (`SecurityVault.swift:1360-1378`):** `URLAutomationGate.rotateURLAutomationToken` ignores the `OSStatus` return value of `SecRandomCopyBytes` and swallows Keychain persistence failures via `try? store.writeData(...)`, returning an ephemeral token that vanishes on relaunch if Keychain write fails. Check `status == errSecSuccess` and propagate or fall back cleanly on `writeData` errors.
- **SEC-13 (`WorkspaceStore.swift:2080-2135`):** `applyWindowScreenCaptureProtection()` only iterates `NSApp.windows` when the toggle changes—missing newly created modal/sheet `NSWindow` instances—and `NSApplication.didResignActiveNotification` checks `autoLockTimeoutSeconds == 0` for Protected Collections (`lockAllProtectedCollections()`) without also calling `lockAppNow()` when `isAppLockEnabled` is ON with `"Immediately"` (`0s`) auto-lock selected. Observe `NSWindow.didBecomeKeyNotification` to apply `sharingType = .none` to all windows, and trigger `lockAppNow()` on `0s` immediate resign-active.

---

## 6. Executed Verification & Regression Test Matrix (`v2.9.2` / Build `39`)

All 25 findings are regression-covered under `Packages/CurioCore/Tests/CurioCoreTests/` (`SecurityPrivacyAuditWave1Tests.swift`, `SecurityPrivacyAuditWave2Tests.swift`, `SecurityPrivacyAuditWave3Tests.swift`) and verified with `bash scripts/check_constraints.sh`:

1. **`AppLockBoundaryTests` (`SEC-01`, `SEC-03`, `SEC-07`, `SEC-13`):** Verify `authorizeShortcutsAccess`, `CurioWidgetSnapshot.build`, `syncShareTargetCatalogToSpool`, `buildShareTargetNoteCatalogEntries`, and `handleIncomingURL` fail closed / redact / queue whenever `isAppLockEnabled && isAppLocked`.
2. **`SpoolKeychainAndDrainResilienceTests` (`SEC-21`, `SEC-22`, `SEC-23`, `SEC-24`):** Verify split-key recovery & `.quarantine/` non-destructive preservation on `AES.GCM.open` mismatch, per-entry `402` isolation so subsequent valid shares still drain, single-shot paywall notification tracking, and timestamp-preserving Share Extension audit drains.
3. **`SyncProtocolSecurityTests` (`SEC-14`, `SEC-15`, `SEC-16`, `SEC-17`, `SEC-18`, `SEC-19`, `SEC-20`):** Verify unsigned LAN `.syncAck` frames never advance `senderNextStep` or transport cursors; `approveJoinRequest` throws `vaultLockedCannotExportSecrets` while locked; out-of-order steps up to window capacity decrypt deterministically with FIFO eviction; unaligned 4-byte frame slices decode without trapping; and `applyInboundEnvelope` atomically rolls back on error while honoring schema tombstones.
4. **`VaultStorageAndNetworkGuardTests` (`SEC-02`, `SEC-04`, `SEC-05`, `SEC-06`, `SEC-08`–`SEC-12`, `SEC-25`):** Verify `saved_barcodes_v1.json` purges/Withholds locked-collection barcodes on lock/delete; `importRecoveryKey` rejects mismatched keys; locked-collection archive upsert throws `vaultLocked` *before* deleting `document_values`; same-host `307` redirects force fresh async DNS resolution; and `KeychainSecretStore.deleteData` clears `presentAccountsDefaultsKey`.
