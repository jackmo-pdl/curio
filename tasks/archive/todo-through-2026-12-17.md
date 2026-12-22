# Task Breakdown: Curio Production Hardening, Sync Convergence, Store Unification & UX Overhaul

> Generated in read-only planning mode (`/planning-and-task-breakdown`). Review and approve before implementation begins.

---

## Phase 0: Emergency Credential, Backend & App Store Blockers

### Task 1: Remove hardcoded Brave key & route `/brave/images` through rate-limited, edge-cached Cloudflare Worker

**Description:** Delete the XOR-obfuscated Brave Search API token (`bundledBraveMask` / `bundledBraveCipherBytes`) from `WebImageDiscoveryService.swift`. Route default `Web` scope discovery for both Free Tier and Pro through the Cloudflare Worker `/brave/images` proxy with tiered per-IP rate limiting (`20/min` Free, `60/min` verified Pro via `CURIO1.` or StoreKit JWS), Cloudflare edge caching (`caches.default`), third-party browser `Origin` blocking, and server-enforced `safesearch=strict` (falling back to Wikimedia/LOC only if the Worker is unreachable, while keeping optional Keychain BYOK).

**Acceptance criteria:**
- [x] `bundledBraveMask`, `bundledBraveCipherBytes`, and `bundledBraveSubscriptionToken` are completely removed from `WebImageDiscoveryService.swift`.
- [x] `GET /brave/images` in `stripe-license-worker.js` serves both Free Tier and Pro with tiered per-IP rate limiting (`429`), blocks third-party browser `Origin`s (`403`), caches `200` responses at the Cloudflare edge, and hardcodes `safesearch=strict`.
- [x] Default `Web` image searches route through `https://curiodb.app/brave/images` out of the box on Free Tier and Pro, falling back cleanly when offline/unreachable.

**Verification:**
- [x] Tests pass: `swift test --package-path Packages/CurioCore --filter WebImageDiscovery`
- [x] Build succeeds: `bash scripts/check_constraints.sh --fast`
- [x] Manual check: Verify `grep -rn "bundledBrave" Packages/CurioCore` returns 0 matches.

**Dependencies:** None

**Files likely touched:**
- `Packages/CurioCore/Sources/CurioCore/Catalog/WebImageDiscoveryService.swift`
- `website/workers/stripe-license-worker.js`
- `Packages/CurioCore/Tests/CurioCoreTests/CurioCoreTests.swift`

**Estimated scope:** Medium (3 files)

---

### Task 2: Harden Stripe license activation, add webhook minting & wire post-checkout frontend

**Description:** Harden `POST /api/licenses/activate` in `stripe-license-worker.js` to expand `line_items` and verify `livemode === true`, `status === "complete"`, `payment_status === "paid"`, `metadata.product_id === "io.curio.pro.lifetime"`, and `STRIPE_PRICE_ID` with idempotent `LICENSES_KV` storage by `session.id` and `try/catch` (`400`) around `request.json()`. Implement `POST /api/webhooks/stripe` (`STRIPE_WEBHOOK_SECRET` HMAC verification), wire `website/pricing.html` + `website/assets/app.js` to redeem `?session_id=` and strip it via `history.replaceState`, and gate `CurioProStore` online activation on `isOfflineModeEnabled` while storing direct licenses in Keychain.

**Acceptance criteria:**
- [x] `/api/licenses/activate` rejects mismatched price IDs, unpaid/incomplete sessions, test-mode sessions, and malformed JSON (`400`/`402`), and returns idempotent licenses per `session.id`.
- [x] `POST /api/webhooks/stripe` verifies `Stripe-Signature` with 300s replay window and persists minted licenses to `LICENSES_KV`.
- [x] `CurioProStore` stores `CURIO1.` tokens in `KeychainSecretStore` (migrating any existing `UserDefaults` entry) and respects `CurioPrivacyPolicy.shared.isOfflineModeEnabled`.

**Verification:**
- [x] Tests pass: `xcodebuild -project Curio.xcodeproj -scheme Curio -destination 'platform=macOS,arch=arm64' CODE_SIGNING_ALLOWED=NO test`
- [x] Build succeeds: `node --check website/workers/stripe-license-worker.js && node --check website/assets/app.js`
- [x] Manual check: Verify `pricing.html` includes `<meta name="referrer" content="no-referrer">` and post-checkout key display container.

**Dependencies:** Task 1

**Files likely touched:**
- `website/workers/stripe-license-worker.js`
- `website/pricing.html`
- `website/assets/app.js`
- `Curio/Store/CurioProStore.swift`
- `CurioTests/CurioAppTests.swift`

**Estimated scope:** Medium (5 files)

---

### Task 3: Lock down `curio-pair` & `curio://` deep links with URL token & draft preview

**Description:** Remove `curio-pair` from OS-wide `CFBundleURLSchemes` (`Curio/Info.plist`, `CurioiOS/Info.plist`) so pairing URIs are accepted strictly via in-app QR camera or Sync Pairing paste UI with mandatory 6-digit SAS user confirmation (and never silently overwrite an existing local Vault key). Remove `curio://seed-examples`, enforce `allowExternalURLScheme` at the top of macOS/iOS/watchOS URL handlers, and route `curio://add` to a pre-filled New Document Draft sheet unless a valid user-generated Keychain URL Automation Token (`?token=...`) is supplied.

**Acceptance criteria:**
- [x] `curio-pair` is removed from `CFBundleURLSchemes`, and `curio://seed-examples` is removed from external URL routing.
- [x] `curio://add` without a valid `?token=` opens a pre-filled Draft sheet requiring user confirmation instead of writing silently to SQLite; with a valid Keychain token (and `field.kind != .secret`), headless creation succeeds.
- [x] `CurioWatchApp.handleWatchDeepLink` checks `allowExternalURLScheme` and passes `captureLiveContextualSample()` on workflow runs.

**Verification:**
- [x] Tests pass: `xcodebuild -project Curio.xcodeproj -scheme Curio -destination 'platform=macOS,arch=arm64' CODE_SIGNING_ALLOWED=NO test`
- [x] Build succeeds: `xcodebuild -project Curio.xcodeproj -scheme CurioiOS -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO -quiet build`
- [x] Manual check: Verify `CurioWatch` also builds cleanly for `generic/platform=watchOS Simulator`.

**Dependencies:** None

**Files likely touched:**
- `Curio/Info.plist`
- `CurioiOS/Info.plist`
- `Curio/ViewModels/WorkspaceStore.swift`
- `CurioiOS/ViewModels/MobileWorkspaceStore.swift`
- `CurioWatch/CurioWatchApp.swift`

**Estimated scope:** Medium (5 files)

---

### Task 4: Fix iOS StoreKit cold-start listener, Privacy manifests (`ITMS-91053`) & Export Compliance

**Description:** Call `store.proStore.startLifecycleListeners()` and `CurioShortcutsProvider.updateAppShortcutParameters()` on `CurioiOSApp` startup (caching verified StoreKit Pro status across cold launches so paying iOS users never hit the 100-doc cap). Bundle `PrivacyInfo.xcprivacy` (declaring `CA92.1`, `1C8F.1` App Group defaults, and `C617.1` file timestamps) across `CurioCore`, `Curio`, `CurioiOS`, `CurioWatch`, and `CurioWatchWidgets`, and set `ITSAppUsesNonExemptEncryption = true` across all app `Info.plist` files.

**Acceptance criteria:**
- [x] `CurioiOSApp.init()` starts StoreKit transaction listeners and preserves verified Pro unlock state immediately on cold launch.
- [x] `PrivacyInfo.xcprivacy` (including `1C8F.1`) is bundled into `CurioCore` and all 4 Xcode app/extension targets in `project.yml` / `Curio.xcodeproj`.
- [x] `ITSAppUsesNonExemptEncryption` is `<true/>` in `Curio`, `CurioiOS`, and `CurioWatch` `Info.plist` files.

**Verification:**
- [x] Tests pass: `bash scripts/check_constraints.sh --task`
- [x] Build succeeds: `xcodegen generate && bash scripts/check_constraints.sh --builds`
- [x] Manual check: Inspect built `.app` / `.appex` bundles in DerivedData to confirm `PrivacyInfo.xcprivacy` is copied into each bundle.

**Dependencies:** Task 3

**Files likely touched:**
- `CurioiOS/CurioiOSApp.swift`
- `Curio/PrivacyInfo.xcprivacy`
- `Packages/CurioCore/Package.swift`
- `Packages/CurioCore/Sources/CurioCore/PrivacyInfo.xcprivacy`
- `project.yml`

**Estimated scope:** Medium (5 files)

---

## Checkpoint 1: After Tasks 1–4 (Release & Credential Blockers Cleared)
- [x] `bash scripts/check_constraints.sh --task` passes 100%
- [x] `Curio` (macOS), `CurioiOS` (iOS), `CurioWatch`, and `CurioWatchWidgets` compile without errors
- [x] Zero hardcoded API keys remain in source; Worker endpoints enforce auth & Stripe SKU checks
- [x] Review with human before proceeding to Phase 1

---

## Phase 1: Vault Session Isolation, `SecretFieldCipher` v2 & Loopback API Hardening

### Task 5: Enforce session-gated vault hydration, split Keychain items & atomic lock transitions

**Description:** Separate `curio.vault.recovery_key.v1` into its own Keychain item (distinct from `curio.sync.keyring.state.v1` so background sync never caches the vault key in RAM), remove Simulator biometric bypass (`#if targetEnvironment(simulator) return true`), and update `CurioDatabase.fetchAllDocuments(unlockedCollectionIDs:)` so locked collections (`is_locked == 1`) keep `values == [:]` (including `document_links`) until explicitly unlocked via `BiometricGate` / passphrase. Add a hard guard in `CurioDatabase` preventing redacted `[:]` records from ever overwriting encrypted rows, execute `isLocked` transitions atomically inside internal `*Locked` SQLite transactions (with biometric check on iOS too), rebuild FTS5 (`'rebuild'`) before `VACUUM`, and filter `FormulaEvaluationContext` + `inverseLinksIndex` + `undoDeletedStack` to unlocked collections.

**Acceptance criteria:**
- [x] Cold startup in Everyday Keychain mode leaves `unlockedSymmetricKey == nil` and locked-collection `DocumentRecord.values == [:]` until `unlockCollection` succeeds.
- [x] Cross-collection formulas/rollups (`{VaultLink.ClassifiedNote}` / `LINK_COUNT`) and global search return empty/zero for locked collections while locked.
- [x] Toggling `isLocked: true -> false` while locked throws `CurioSecurityError.vaultLocked` instead of wiping `document_values`, and `compactAndWipeFreeSpace()` runs FTS5 `'rebuild'` before `VACUUM`.

**Verification:**
- [x] Tests pass: `swift test --package-path Packages/CurioCore` (flip `coldBootLockedCollectionPlaintextHydrationInDefaultVaultMode` from `withKnownIssue` to strict `#expect`)
- [x] Tests pass: `xcodebuild -project Curio.xcodeproj -scheme Curio -destination 'platform=macOS,arch=arm64' CODE_SIGNING_ALLOWED=NO test` (flip formula leak & unprotect wipe in `vaultIsolationAndUnprotectDataLossRegressions` to strict `#expect`)
- [x] Manual check: Lock a collection (`⌃⌘L`), verify `undoDeletedStack` clears and cross-collection rollups redact immediately.

**Dependencies:** Task 4

**Files likely touched:**
- `Packages/CurioCore/Sources/CurioCore/Security/SecurityVault.swift`
- `Packages/CurioCore/Sources/CurioCore/Database/SQLiteDatabase.swift`
- `Curio/ViewModels/WorkspaceStore.swift`
- `CurioiOS/ViewModels/MobileWorkspaceStore.swift`
- `Packages/CurioCore/Tests/CurioCoreTests/CurioStressAndEdgeCaseTests.swift`

**Estimated scope:** Medium (5 files)

---

### Task 6: Upgrade `SecretFieldCipher` to vault-derived HKDF v2 & default `.curioarchive` backups

**Description:** Derive `"curio.vault.hkdf.v2"` `.secret` field keys via `HKDF<SHA256>` from `CurioVaultKeyManager`'s 256-bit vault DEK with AAD `"curio.secret.v2:\(collectionID):\(docID):\(fieldID)"`. Retain local read fallback + automatic upgrade for `"curio.master.aes256.v1"` (while keeping `"curio.demo.showcase"` scoped to showcase seed decoding), scrub/re-encrypt `.secret` envelopes on `duplicateDocument` and `moveDocument`, embed `wrappedVaultDEK` inside `CurioWorkspaceArchive` (and honor `vaultRawDEK` in `acceptEpochGrant`), replace silent `try? cipher.encrypt` with explicit error propagation, and make encrypted `.curioarchive` the default **Back Up Workspace…** format (gating secondary Plaintext JSON export behind biometric/passphrase unlock + warning).

**Acceptance criteria:**
- [x] `.secret` fields encrypted under `"curio.vault.hkdf.v2"` decrypt seamlessly across paired devices (including RAM-only mode) and fresh-device `.curioarchive` restores, while legacy `"curio.master.aes256.v1"` secrets migrate without loss.
- [x] Duplicating or moving a document across collections never leaves broken AAD `.secret` or `.group([.secret])` envelopes, and cipher failures never silently drop user-typed passwords.
- [x] **Back Up Workspace…** defaults to encrypted `.curioarchive`, and Plaintext JSON export requires biometric/passphrase authentication when locked collections exist.

**Verification:**
- [x] Tests pass: `swift test --package-path Packages/CurioCore`
- [x] Tests pass: `xcodebuild -project Curio.xcodeproj -scheme Curio -destination 'platform=macOS,arch=arm64' CODE_SIGNING_ALLOWED=NO test` (flip backup leak in `vaultIsolationAndUnprotectDataLossRegressions` to strict `#expect`)
- [x] Manual check: Export a `.curioarchive` containing locked collections + `.secret` fields, restore into a brand-new temp store, and verify secret reveal succeeds.

**Dependencies:** Task 5

**Files likely touched:**
- `Packages/CurioCore/Sources/CurioCore/Security/SecurityVault.swift`
- `Packages/CurioCore/Sources/CurioCore/Models/DomainModels.swift`
- `Packages/CurioCore/Sources/CurioCore/Codecs/CSVAndJSONCodec.swift`
- `Curio/App/CurioApp.swift`
- `CurioTests/CurioAppTests.swift`

**Estimated scope:** Medium (5 files)

---

### Task 7: Partition `MediaVault` encryption domains across Mac, iOS, Watch & `.group` image fields

**Description:** Move media encryption lifecycle management into `MediaVault` inside `CurioCore` using separate on-disk storage paths/extensions for locked (`<sha256>.cenc` / `<sha256>_thumb.cenc`) vs. unlocked (`<sha256>.<ext>` / `<sha256>_thumb.jpg`) references so shared SHA-256 images across locked and unlocked collections never leak plaintext or fail to render. Traverse both `.media` and `.group` (`.media` items), encrypt incoming locked sync media in memory before writing to disk, exclude SQLite `-wal`/`-shm` sidecars from backups, and apply `URLFileProtection.completeUntilFirstUserAuthentication` on iOS/watchOS.

**Acceptance criteria:**
- [x] Locking a collection on macOS or iOS encrypts 100% of referenced originals and thumbnails (including `.group` image fields and `moveDocument` transitions) with zero plaintext residue in `MediaVault/`.
- [x] Sharing the identical image SHA-256 in both an unlocked and a locked collection keeps the locked copy encrypted while rendering the unlocked copy even when the vault is locked.
- [x] Incoming locked-collection media during sync is encrypted in memory prior to disk write.

**Verification:**
- [x] Tests pass: `swift test --package-path Packages/CurioCore --filter MediaVault`
- [x] Build succeeds: `xcodebuild -project Curio.xcodeproj -scheme CurioiOS -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO -quiet build`
- [x] Manual check: Verify `MediaVault.deleteUnreferencedMedia` cleans up orphaned blobs when documents/collections are deleted.

**Dependencies:** Task 5, Task 6

**Files likely touched:**
- `Packages/CurioCore/Sources/CurioCore/Security/SecurityVault.swift`
- `Packages/CurioCore/Sources/CurioCore/Sync/SignalSyncEngine.swift`
- `Curio/ViewModels/WorkspaceStore.swift`
- `CurioiOS/ViewModels/MobileWorkspaceStore.swift`
- `Packages/CurioCore/Tests/CurioCoreTests/CurioCoreTests.swift`

**Estimated scope:** Medium (5 files)

---

### Task 8: Harden `LocalDataBridgeServer` against DNS rebinding, socket DoS & `.secret` writes

**Description:** Replace `hasPrefix("localhost")` / `hasPrefix("127.0.0.1")` in `DataBridgeRouter` with exact hostname allowlist validation (`127.0.0.1`, `localhost`, `[::1]` with optional `:port`) requiring `Host` to be present, and block `Sec-Fetch-*` browser headers. Validate `0 <= Content-Length <= maxRequestBytes` (rejecting negative/overflowing values and `Transfer-Encoding`), cap concurrent `NWConnection`s (`32`) with a 10s read timeout and clean teardown in `stopServer()`, scope `feed_token` per `(collectionID, format)` via HMAC, block `.secret` writes, propagate `402`/`422` upsert errors, and fix `/api/v1/collections` example URLs in `ModalsAndSheets.swift`.

**Acceptance criteria:**
- [x] `Host: localhost.attacker.example:51420`, `127.0.0.1.nip.io`, missing `Host`, and `Sec-Fetch-Mode` requests all return `403 Forbidden`.
- [x] Negative/overflowing `Content-Length` returns `400`/`413`, `feed_token` is scoped strictly to one `(collectionID, format)`, and `/upsert` blocks `.secret` writes and returns `402`/`422` on Free Tier cap or validation failure.
- [x] All cURL examples in Settings UI point to `/api/v1/collections`.

**Verification:**
- [x] Tests pass: `xcodebuild -project Curio.xcodeproj -scheme Curio -destination 'platform=macOS,arch=arm64' CODE_SIGNING_ALLOWED=NO test` (flip `dataBridgeSecurityFuzzAndDNSRebindingRegression` to strict `#expect`s)
- [x] Build succeeds: `bash scripts/check_constraints.sh --fast`
- [x] Manual check: Copy a cURL snippet from Settings → Local API and confirm path starts with `/api/v1/collections`.

**Dependencies:** None

**Files likely touched:**
- `Curio/Services/LocalDataBridgeServer.swift`
- `Curio/Views/ModalsAndSheets.swift`
- `CurioTests/CurioAppTests.swift`

**Estimated scope:** Small–Medium (3 files)

---

## Checkpoint 2: After Tasks 5–8 (Zero Vault Leaks & Hardened Local API)
- [x] Zero `withKnownIssue` blocks remain in `CurioTests/CurioAppTests.swift` (`27/27` strict passes)
- [x] `bash scripts/check_constraints.sh --task` passes cleanly
- [x] Review with human before proceeding to Phase 2

---

## Phase 2: Codecs, Numeric Safety, `Decimal` Currency & Multi-Peer Sync Convergence

### Task 9: Fix CRLF CSV parsing, locale comma decimals & `.timeInterval` / `+1` phone round-trips

**Description:** Fix `CSVAndJSONCodec.parseCSVRows` and `SpreadsheetBridgeCodec.parseDelimitedRows` / `detectDelimiter` to handle Swift `Character("\r\n")` grapheme clusters (or iterate Unicode scalars) and eliminate the `maxImportRows` duplicate trailing row bug. Strip leading formula-escape `'` on re-imported `+`/`-`/`@` text/phone cells, parse `"1h 5m"` / `"45m"` durations in `FieldValue.parseCSVCell`, export ISO-8601 `yyyy-MM-dd` dates in CSV/TSV (with fractional-second ISO-8601 in JSON archives), and implement locale-aware decimal/currency parsing (`"12,99 €"`, `"($45.00)"`).

**Acceptance criteria:**
- [x] Exporting a multi-row CSV via `CSVAndJSONCodec.exportCSV` (`\r\n`) and re-importing via `parseCSVRows` and `parseDelimitedRows` preserves exact row and column counts.
- [x] `+1 (415) 555-0199` phone numbers, `"1h 5m"` `.timeInterval` durations, and dates round-trip losslessly across CSV/TSV export and `planSpreadsheetUpsert`.
- [x] `FieldValue.parseCSVCell("12,99 €", as: .currency)` parses `12.99` and `"($45.00)"` parses `-45.0`.

**Verification:**
- [x] Tests pass: `swift test --package-path Packages/CurioCore --filter CurioStressAndEdgeCaseTests` (flip CRLF, phone, European currency, and `.timeInterval` tests from `withKnownIssue` to strict `#expect`)
- [x] Build succeeds: `bash scripts/check_constraints.sh --fast`
- [x] Manual check: Verify Excel BOM CSV and TSV clipboard paste round-trip cleanly.

**Dependencies:** None

**Files likely touched:**
- `Packages/CurioCore/Sources/CurioCore/Codecs/CSVAndJSONCodec.swift`
- `Packages/CurioCore/Sources/CurioCore/Codecs/SpreadsheetBridgeCodec.swift`
- `Packages/CurioCore/Sources/CurioCore/Models/FieldValue.swift`
- `Packages/CurioCore/Tests/CurioCoreTests/CurioStressAndEdgeCaseTests.swift`

**Estimated scope:** Medium (4 files)

---

### Task 10: Eliminate `Double -> Int64` traps, `Infinity` JSON crashes & Watch Crown clamping

**Description:** Introduce `FieldValue.clampedInt64(_:)` / `clampedInt(_:)` across all 18 unchecked `Int64(Double)` / `Int(Double)` sites in `FieldValue`, `FormulaAndSummaryEngine` (including overflow-safe `SLICE` index math), `CurioShortcutsBridge`, `CollectionChartsView`, `MobileDocumentViews`, and `WatchDocumentDetailView`. Sanitize non-finite `Double` (`NaN`, `±∞`) values before `JSONSerialization.data` in `SpreadsheetBridgeCodec` / `LocalDataBridgeServer`, fix iOS `MobileDocumentEditorSheet` saving `.timeInterval` as `.timeInterval(Double)` instead of `.text`, and make Watch Digital Crown numeric bounds adapt dynamically around existing values `> 1,000,000`.

**Acceptance criteria:**
- [x] Evaluating formulas, rendering charts, editing documents, or importing CSVs with `1e30`, `NaN`, or `±∞` never traps (`SIGTRAP`) or throws `NSInvalidArgumentException`.
- [x] Editing a `.timeInterval` field on iOS preserves `FieldValue.timeInterval`, and opening a `$1,450,000` record in `WatchFieldTrackerSheet` never clamps it to `$1,000,000`.

**Verification:**
- [x] Tests pass: `swift test --package-path Packages/CurioCore` (flip `infinityAggregateInvalidJSONObjectCheck` to strict `#expect` + add `1e30` formula/chart boundary assertions)
- [x] Build succeeds: `xcodebuild -project Curio.xcodeproj -scheme CurioWatch -destination 'generic/platform=watchOS Simulator' CODE_SIGNING_ALLOWED=NO -quiet build`
- [x] Manual check: Verify `CurioiOS` Simulator build succeeds cleanly.

**Dependencies:** Task 9

**Files likely touched:**
- `Packages/CurioCore/Sources/CurioCore/Models/FieldValue.swift`
- `Packages/CurioCore/Sources/CurioCore/Engine/FormulaAndSummaryEngine.swift`
- `Curio/Views/CollectionChartsView.swift`
- `CurioiOS/Views/MobileDocumentViews.swift`
- `CurioWatch/Views/WatchDocumentDetailView.swift`

**Estimated scope:** Medium (5 files)

---

### Task 11: Adopt `Foundation.Decimal` for `.currency` fields & fix formula/chart math + `SIGBUS`

**Description:** Add exact base-10 `Foundation.Decimal` support for `.currency` (`FieldValue.currency(Decimal)` migrated seamlessly from legacy `.decimal` rows, stored in SQLite `text_val` + `num_val`) and exact `Decimal` accumulators in `SUM`, `MONTHLY_COST`, and `ANNUAL_COST`. Delete dead `RuntimeVal.fieldRefResolved(FieldDefinition)` and enforce `maxASTDepth = 64` in `Parser` / `evalAST` (fixing the `512 KB` secondary-thread `SIGBUS` stack overflow), return `.empty` on `100 / 0`, propagate `#CYCLE` errors cleanly, fix `PERCENT(1.05)` (`"105%"`), `"One-Time"` billing cycles in `ANNUAL_COST`, `Calendar`-based DST-safe `DATE_DIFF`, and weighted `.average` / `cumulativeValue` in `CollectionChartsView`.

**Acceptance criteria:**
- [x] Summing `0.10 + 0.20` in `.currency` fields and `{Total} == 0.30` formulas evaluates to exact `0.30` with zero IEEE-754 drift, and existing `.currency` SQLite rows load losslessly.
- [x] 50-level nested `IF(...)` formulas evaluate or cap cleanly on 512 KB worker threads without `SIGBUS`, `100 / 0` returns `.empty`, and `PERCENT(1.05)` returns `"105%"` (or `"105.0%"`).
- [x] `CollectionChartsView` computes true count-weighted averages across category/timeline buckets and fixes the `AxisValueLabel` custom `UnitPoint` warning.

**Verification:**
- [x] Tests pass: `swift test --package-path Packages/CurioCore` (flip `100 / 0` `withKnownIssue` to strict `#expect` and test 50-level `IF` on async worker thread)
- [x] Tests pass: `xcodebuild -project Curio.xcodeproj -scheme Curio -destination 'platform=macOS,arch=arm64' CODE_SIGNING_ALLOWED=NO test`
- [x] Manual check: Verify zero Swift Charts runtime console warnings during `CollectionChartsView` test runs.

**Dependencies:** Task 10

**Files likely touched:**
- `Packages/CurioCore/Sources/CurioCore/Models/FieldValue.swift`
- `Packages/CurioCore/Sources/CurioCore/Database/SQLiteDatabase.swift`
- `Packages/CurioCore/Sources/CurioCore/Engine/FormulaAndSummaryEngine.swift`
- `Curio/Views/CollectionChartsView.swift`
- `Packages/CurioCore/Tests/CurioCoreTests/CurioStressAndEdgeCaseTests.swift`

**Estimated scope:** Medium (5 files)

---

### Task 12: Harden `CurioSyncKeyring` & `CurioSyncCoordinator` with split ratchets, roster gossip & HLC tombstones

**Description:** Remove `CurioSyncKeyring.makeFallbackEphemeralState` (`0x00 * 32` zero key + `try!`), protect keyring/coordinator state with lock synchronization, and verify KEM algorithm match + Ed25519 signature + `AES.GCM.open` *before* committing inbound ratchet steps inside `performRemoteSyncApply`. Separate the Watch `WCSession` point-to-point ratchet (`includeFullOriginals: false`, dedicated HKDF subkey for `WatchCompanionConfigPayload`) from the mesh ratchet, persist per-transport outbound cursors so failed sends retransmit without >64-step ratchet bricks, gossip host-signed `TrustedPeerDevice` rosters so spoke devices verify sibling spokes, add a persistent `deleted_entities` HLC tombstone table + full `fieldHLC` cleared-field merge, record `sync_change_log` on Shared Picklists, and keep `suppressChangeLog` scoped inside `queue.sync`.

**Acceptance criteria:**
- [x] Transient Keychain unavailability never generates an all-zero encryption key and never triggers `fatalError` on UI property reads.
- [x] Clearing a field to `.empty` or deleting documents prior to a peer's `startSeq == 0` snapshot converges deterministically across all peers without zombie resurrection.
- [x] Hub-and-spoke 3-peer meshes (`Mac <-> iPhone`, `Mac <-> iPad`) verify sibling envelopes and converge 100%, and >64 Watch config pushes never desynchronize Mac/CloudKit ratchets.

**Verification:**
- [x] Tests pass: `swift test --package-path Packages/CurioCore` (flip `clearedFieldResurrectsAsZombieOnSyncBug` and both `threePeerMeshHighFrequencyHLCConvergenceStress` `withKnownIssue` blocks to strict `#expect`s)
- [x] Build succeeds: `bash scripts/check_constraints.sh --fast`
- [x] Manual check: Verify `CONSTRAINTS.md` Watch sync full-original media count (`0`) remains clean.

**Dependencies:** Task 7, Task 11

**Files likely touched:**
- `Packages/CurioCore/Sources/CurioCore/Database/SQLiteDatabase.swift`
- `Packages/CurioCore/Sources/CurioCore/Sync/SignalSyncEngine.swift`
- `Packages/CurioCore/Sources/CurioCore/Sync/WatchSyncEnvelopeBridge.swift`
- `Packages/CurioCore/Tests/CurioCoreTests/CurioStressAndEdgeCaseTests.swift`

**Estimated scope:** Medium (4 files)

---

### Task 13: Migrate `ZeroKnowledgeiCloudRelay` to `CKRecordZone` change tokens & serialize `WCSession` bridges

**Description:** Replace the unpaginated `resultsLimit: 100` `CKQuery` and premature `if totalPeers <= 1` deletion in `ZeroKnowledgeiCloudRelay` (and `BlindMailboxSyncRelay`) with a custom `CKRecordZone("CurioZeroKnowledgeZone")` + cursor-paginated `CKFetchRecordZoneChangesOperation` (`CKServerChangeToken`) and epoch/snapshot compaction safe for 3+ peer clusters. Require one-time interactive iPhone approval + host-only guards in `IOSWatchSessionBridge`, hop `WCSessionDelegate` callbacks safely off concurrent mutation races, and start `LocalPeerSyncService` Bonjour `NWListener` only when LAN sync or pairing is enabled.

**Acceptance criteria:**
- [x] 3+ paired devices syncing >150 envelopes via `BlindMailboxSyncRelay` and `ZeroKnowledgeiCloudRelay` paginate cleanly with zero dropped envelopes and zero spoke starvation.
- [x] `IOSWatchSessionBridge` requires one-time user confirmation before granting vault keys to a new Watch `deviceID` and rejects `requestPairingOffer` on Watch endpoints.
- [x] `WCSessionDelegate` message handling has zero concurrent `CurioSyncKeyring` data races under Thread Sanitizer / Swift 6 concurrency checks.

**Verification:**
- [x] Tests pass: `swift test --package-path Packages/CurioCore`
- [x] Build succeeds: `xcodebuild -project Curio.xcodeproj -scheme CurioiOS -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO -quiet build`
- [x] Manual check: Verify `CurioWatch` builds cleanly and `0` `withKnownIssue` blocks remain anywhere in `CurioCoreTests`.

**Dependencies:** Task 12

**Files likely touched:**
- `Packages/CurioCore/Sources/CurioCore/Sync/ZeroKnowledgeiCloudRelay.swift`
- `Packages/CurioCore/Sources/CurioCore/Sync/SignalSyncEngine.swift`
- `CurioiOS/Services/IOSWatchSessionBridge.swift`
- `CurioWatch/Services/WatchSessionClient.swift`
- `Packages/CurioCore/Tests/CurioCoreTests/CurioStressAndEdgeCaseTests.swift`

**Estimated scope:** Medium (5 files)

---

## Checkpoint 3: After Tasks 9–13 (Zero Known Issues Remaining in Core & App Suites)
- [x] `bash scripts/check_constraints.sh --task` passes with **0 known issues and 0 failures** across all `39+` `CurioCoreTests` (`43/43` strict passes)
- [x] `xcodebuild test -scheme Curio` passes with **0 known issues and 0 failures** across all `25+` `CurioAppTests` (`27/27` strict passes)
- [x] Review with human before proceeding to Phase 3

---

## Phase 3: Core Store Unification, Incremental Performance & Monolith Decomposition

### Task 14: Add `CurioDatabase.close()`, batched bulk transactions & `CurioVaultSessionStore` in `CurioCore`

**Description:** Add deterministic `CurioDatabase.close()` (`sqlite3_close_v2`) to eliminate `libsqlite3` unlinked-vnode warnings and add a single-transaction `bulkUpsertArchive(_:)` API (`60s -> <0.8s` for 2,500 docs). Create `@MainActor @Observable public final class CurioVaultSessionStore` + `CurioPlatformHostDelegate` in `Packages/CurioCore/Sources/CurioCore/Store/CurioVaultSessionStore.swift` (0 UI imports) owning incremental single-document/field state updates (`<2ms`, replicating link deduplication and cascade cleanup without full-DB `reloadFromDatabase()`), memoized `FormulaEvaluationContext` + pre-parsed AST cache, per-collection scoped Shortcut biometric authorization, blind-alias-safe entity matching, and shared `undoDeletedStack`.

**Acceptance criteria:**
- [x] Single-field edits on a 2,500-document store complete in `<5ms` without calling `fetchAllDocuments()`, while keeping `documentsByID`, `orderedDocumentIDs`, and `inverseLinksIndex` bit-for-bit identical to SQLite.
- [x] Bulk importing 2,500 documents via `bulkUpsertArchive` completes in `<2s`, and closing a store before temp directory cleanup produces zero `libsqlite3` unlinked-vnode logs.
- [x] `CurioCore` retains `0` imports of `AppKit`, `UIKit`, or `WatchKit` (`check_constraints.sh --arch`).

**Verification:**
- [x] Tests pass: `bash scripts/check_constraints.sh --task`
- [x] Tests pass: Add & run `CurioVaultSessionStore` incremental-consistency & `<5ms` edit latency test in `CurioCoreTests`
- [x] Manual check: Confirm zero `vnode unlinked while in use` warnings in test stderr.

**Dependencies:** Task 13

**Files likely touched:**
- `Packages/CurioCore/Sources/CurioCore/Database/SQLiteDatabase.swift`
- `Packages/CurioCore/Sources/CurioCore/Store/CurioVaultSessionStore.swift`
- `Packages/CurioCore/Sources/CurioCore/Automation/CurioShortcutsBridge.swift`
- `Packages/CurioCore/Sources/CurioCore/Engine/FormulaAndSummaryEngine.swift`
- `Packages/CurioCore/Tests/CurioCoreTests/CurioCoreTests.swift`

**Estimated scope:** Medium (5 files)

---

### Task 15: Migrate `WorkspaceStore`, `MobileWorkspaceStore` & `WatchWorkspaceStore` onto `CurioVaultSessionStore`

**Description:** Refactor `WorkspaceStore` (macOS), `MobileWorkspaceStore` (iOS/iPadOS), and `WatchWorkspaceStore` (watchOS) to delegate shared domain state, CRUD, incremental cache updates, `MediaVault` encryption, undo/redo, `curio://` routing, and `CurioShortcutsHostStore` operations to `CurioVaultSessionStore`, replacing `try!` / `fatalError` store initialization with a recoverable safe-mode error state and cleaning up `NSWorkspace` notification observers in `deinit`.

**Acceptance criteria:**
- [x] Duplicated CRUD, `FormulaEvaluationContext`, and `CurioShortcutsHostStore` boilerplate is removed across `WorkspaceStore`, `MobileWorkspaceStore`, and `WatchWorkspaceStore`.
- [x] `WorkspaceStore.updateCollection` no longer rewrites all documents when renaming an unlocked collection, and `WatchWorkspaceStore.shortcutsDeleteDocument` enforces collection lock + sync tombstones.
- [x] Store initialization failure surfaces a recoverable diagnostic/restore state instead of crashing via `try!` / `fatalError`.

**Verification:**
- [x] Tests pass: `xcodebuild -project Curio.xcodeproj -scheme Curio -destination 'platform=macOS,arch=arm64' CODE_SIGNING_ALLOWED=NO test`
- [x] Build succeeds: `bash scripts/check_constraints.sh --builds`
- [x] Manual check: Verify line count across the 3 platform stores drops by >1,800 lines with zero behavioral regressions.

**Dependencies:** Task 14

**Files likely touched:**
- `Curio/ViewModels/WorkspaceStore.swift`
- `Curio/App/CurioAppEnvironment.swift`
- `CurioiOS/ViewModels/MobileWorkspaceStore.swift`
- `CurioWatch/ViewModels/WatchWorkspaceStore.swift`

**Estimated scope:** Medium (4 files)

---

### Task 16: Virtualize grids/tables (`LazyVGrid`/`LazyVStack`), cap chart textures & add async iOS image cache

**Description:** Replace non-lazy `CurioFluidCardGridLayout` inside scrollable galleries with `LazyVGrid` driven by `CurioFluidCardGridLayout.resolvedColumnCount` width hysteresis; convert Table/Kanban/CodeBlock views to `LazyVStack`; cap horizontal `BarMark` charts to Top-50 + `"Other"` (preventing Metal `16,384px` texture overflow) and isolate `.onContinuousHover` `@State` into child chart canvas structs; and introduce `MobileVaultThumbnailView` (async `.task(id:)` + bounded `NSCache` evicted on vault lock and memory warning) on iOS/iPadOS.

**Acceptance criteria:**
- [x] Opening Gallery, Table, or Charts on the `1,284`-item dataset mounts lazily in `<100ms` without instantiating offscreen cards/cells or exceeding `16,384px` Metal plot widths.
- [x] Pointer hover across `CollectionChartsView` updates tooltips at 60–120Hz without re-evaluating collection formulas or rebuilding breakdown tables.
- [x] iOS list/gallery cells never perform synchronous disk I/O or `AES.GCM.open` inside `body`, and `NSCache` evicts decrypted thumbnails on `lockAllProtectedCollections()`.

**Verification:**
- [x] Tests pass: `xcodebuild -project Curio.xcodeproj -scheme Curio -destination 'platform=macOS,arch=arm64' CODE_SIGNING_ALLOWED=NO test` (including `fluidWindowAndPaneResizeSmoothness` hysteresis checks)
- [x] Build succeeds: `xcodebuild -project Curio.xcodeproj -scheme CurioiOS -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO -quiet build`
- [x] Manual check: Switch **Tools → UI Dataset Fixture (Debug) → High-Volume (1,284 Items)** and verify smooth resize & scrolling across Gallery, Table, and Charts.

**Dependencies:** Task 15

**Files likely touched:**
- `Curio/DesignSystem/LiquidGlassDesignSystem.swift`
- `Curio/Views/MainWorkspaceView.swift`
- `Curio/Views/CollectionChartsView.swift`
- `CurioiOS/Views/CurioiOSRootView.swift`
- `CurioiOS/Views/MobileDocumentViews.swift`

**Estimated scope:** Medium (5 files)

---

### Task 17: Split `ModalsAndSheets.swift` & `MobileDocumentViews.swift` into feature files & delete dead code

**Description:** Decompose `Curio/Views/ModalsAndSheets.swift` (`12,165` lines) and `CurioiOS/Views/MobileDocumentViews.swift` (`6,818` lines) into focused feature files (`<= 2,000` lines each) under `Curio/Views/Modals/` and `CurioiOS/Views/Document/`, unify duplicated cross-platform SwiftUI components (`CodeBlockCardView`, `QRCodeImageView` with shared `CIContext`, `Color(hex:)`), debounce `ListsManagerSheet` keystrokes, delete all verified zero-caller dead code symbols/typealiases/unreachable iPad branches (preserving JSON decode fallbacks), and regenerate `Curio.xcodeproj` via `xcodegen generate`.

**Acceptance criteria:**
- [x] Every `.swift` source file across `Curio/` and `CurioiOS/` is `<2,500` lines, dramatically reducing incremental Debug compile time.
- [x] All verified dead symbols (`CurioWithinWindowEdgeBlur`, `CurioLiquidToolbarSpringReader`, `CurioToolbarCapsule*`, `CurioPillLabel`, `CurioSettingsView`, unreachable `.regular` branch in `MobileCollectionsRootView`, `imageSearchMenuButton`, `buildMonthlyTimeline`, `igdb*` keys, and 14 unused typealiases) are removed while legacy DB JSON decoding still passes tests.
- [x] `ListsManagerSheet` no longer triggers full store saves on every character keystroke.

**Verification:**
- [x] Build succeeds: `xcodegen generate && bash scripts/check_constraints.sh --builds`
- [x] Tests pass: `bash scripts/check_constraints.sh --task && xcodebuild -project Curio.xcodeproj -scheme Curio -destination 'platform=macOS,arch=arm64' CODE_SIGNING_ALLOWED=NO test`
- [x] Manual check: Verify `wc -l` across all production `.swift` files confirms max `<2,500` lines.

**Dependencies:** Task 15, Task 16

**Files likely touched:**
- `Curio/Views/ModalsAndSheets.swift` (decomposed into `Curio/Views/Modals/*.swift`)
- `CurioiOS/Views/MobileDocumentViews.swift` (decomposed into `CurioiOS/Views/Document/*.swift`)
- `Curio/DesignSystem/LiquidGlassDesignSystem.swift`
- `Curio/Intents/CurioAppIntents.swift`
- `project.yml`

**Estimated scope:** Medium (5 logical targets; mechanical file split)

---

## Checkpoint 4: After Tasks 14–17 (Unified Core Store, Virtualized Views & Modular Files)
- [x] `bash scripts/check_constraints.sh --task` and all platform builds/tests pass cleanly
- [x] Zero production `.swift` files exceed `2,500` lines; incremental single-field edits run in `<5ms`
- [x] Review with human before proceeding to Phase 4

---

## Phase 4: Inline Editing, Unified Workspace Views, Destructive Safeguards & Apple HIG Polish

### Task 18: Implement Apple Contacts–style in-place Detail editing (`⌘E`) & 1-tap iOS checkboxes/ratings

**Description:** Upgrade `DocumentDetailColumnView` (macOS) and `MobileDocumentDetailView` (iOS/iPadOS) to the Apple Contacts editing model: keep a calm read-only layout by default, enable 1-tap inline `.checkbox` and `.rating` toggles on iOS/iPadOS (matching macOS/watchOS), and make clicking `Edit` (`⌘E`) toggle in-place inline field editing directly inside the Detail Pane (with `Done` / `Cancel` controls, synchronized CodeBlock editor scrolling without line-number desync, clamped `CurioWrappingFlowLayout` tag chips, and middle-truncated URL/email links), reserving a modal sheet solely for `New Document` (`⌘N`).

**Acceptance criteria:**
- [x] Clicking `Edit` (`⌘E`) on macOS or iOS switches the selected document's Detail Pane into in-place editing without opening a modal sheet; `New Document` (`⌘N`) still presents a clean creation sheet.
- [x] `.checkbox` and `.rating` fields toggle in 1 tap directly inside `MobileDocumentDetailView` when unlocked.
- [x] Long hyphenated tags in `CurioWrappingFlowLayout`, 32-line `.codeBlock` editors, and 130-char URLs/emails render without overflow or line-number desync at `280pt`/`320pt` widths.

**Verification:**
- [x] Tests pass: `xcodebuild -project Curio.xcodeproj -scheme Curio -destination 'platform=macOS,arch=arm64' CODE_SIGNING_ALLOWED=NO test` (update/expand Detail inline-edit & `Break-UI` layout assertions)
- [x] Build succeeds: `xcodebuild -project Curio.xcodeproj -scheme CurioiOS -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO -quiet build`
- [x] Manual check: Test `Worst-Case Strings, Tags & URLs` debug fixture in both read and in-place `Edit` modes.

**Dependencies:** Task 17

**Files likely touched:**
- `Curio/Views/DocumentInspectorView.swift`
- `Curio/Views/MainWorkspaceView.swift`
- `CurioiOS/Views/Document/MobileDocumentDetailView.swift`
- `CurioTests/CurioAppTests.swift`

**Estimated scope:** Medium (4 files)

---

### Task 19: Promote `List`, `Gallery`, `Table`, `Kanban` & `Charts` to inline workspace modes & retire modal `Explorer`

**Description:** Promote `List`, `Gallery`, `Table`, `Kanban Board`, and `Charts` to first-class inline workspace layout modes directly inside `MainWorkspaceView` (macOS) and `CurioiOSRootView` (iPad/iPhone), retiring the duplicate `CollectionExplorerSheet` and `MobileCollectionExplorerSheet` modals while preserving keyboard shortcuts (`⇧⌘G`, view switcher menu) and smooth split-inspector support.

**Acceptance criteria:**
- [x] Users can switch any collection seamlessly between `List`, `Gallery`, `Table`, `Board`, and `Charts` directly inside the main window without opening a modal sheet.
- [x] Selecting a row/card in inline `Table` or `Board` opens/updates the right-hand Detail Inspector cleanly.
- [x] Duplicate `CollectionExplorerSheet` / iPad modal Explorer code is removed.

**Verification:**
- [x] Tests pass: `xcodebuild -project Curio.xcodeproj -scheme Curio -destination 'platform=macOS,arch=arm64' CODE_SIGNING_ALLOWED=NO test`
- [x] Build succeeds: `xcodebuild -project Curio.xcodeproj -scheme CurioiOS -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO -quiet build`
- [x] Manual check: Cycle all 5 inline workspace modes across `740pt` and `1480pt` window widths.

**Dependencies:** Task 16, Task 18

**Files likely touched:**
- `Curio/Views/MainWorkspaceView.swift`
- `Curio/App/CurioApp.swift`
- `CurioiOS/Views/CurioiOSRootView.swift`
- `CurioTests/CurioAppTests.swift`

**Estimated scope:** Medium (4 files)

---

### Task 20: Add destructive confirmation alerts, `⌘Z` / iOS toast Undo, `do/catch` error banners & menu de-cluttering

**Description:** Add confirmation alerts displaying exact affected item counts before irreversible actions (`Delete Collection`, `Delete Field`, `Delete Shared List`, `Add Example Collections` overwrite, `Unlink Peer Device`, and Watch `Discard Stopwatch`). Wire document deletion to standard `⌘Z` Undo on macOS + bottom `"Deleted • Undo"` toast on both macOS and iOS/iPadOS. Replace false-positive `try?` `"Saved..."`/`"Restored..."` toasts with real `do/catch` error alerts, wire `QuickRecipesSheet` initial state, fix iOS template `catalogCategory` + recursive sub-collection cycle guards, and remove duplicate sidebar `+`, iPhone top-bar clutter, orphaned `CommandAndCatalogSheet` `"Workspace"` tab, and duplicated iOS Settings rows.

**Acceptance criteria:**
- [x] Deleting a collection, field, shared list, peer link, or active Watch stopwatch prompts for confirmation with affected counts; deleting a document supports `⌘Z` (macOS) and `"Undo"` toast recovery (macOS & iOS).
- [x] Failed file exports, backup restores, image imports, and Keychain API key saves surface accurate error messages instead of false `"Saved..."` banners.
- [x] Duplicate UI entry points (orphaned `CommandAndCatalogSheet` Workspace tab, second sidebar `+`, duplicate iPhone Share button, and duplicate iOS Settings toggles) are consolidated, and iOS sub-collection parent pickers block `A -> B -> A` cycles.

**Verification:**
- [x] Tests pass: `xcodebuild -project Curio.xcodeproj -scheme Curio -destination 'platform=macOS,arch=arm64' CODE_SIGNING_ALLOWED=NO test`
- [x] Build succeeds: `bash scripts/check_constraints.sh --builds`
- [x] Manual check: Verify `QuickRecipesSheet` opens the exact recipe selected from a document context menu.

**Dependencies:** Task 18, Task 19

**Files likely touched:**
- `Curio/Views/MainWorkspaceView.swift`
- `Curio/App/CurioApp.swift`
- `CurioiOS/Views/CurioiOSRootView.swift`
- `CurioiOS/Views/MobileSyncAndSettingsViews.swift`
- `CurioWatch/Views/WatchStopwatchView.swift`

**Estimated scope:** Medium (5 files)

---

### Task 21: Restore keyboard focus rings, VoiceOver traits, WCAG AA contrast, Dynamic Type, RTL & Watch complications

**Description:** Remove the 55+ `.focusEffectDisabled()` calls blocking macOS Full Keyboard Access and allow `Tab` focus into `PassiveSearchNSTextField`; make Gallery card `⋯` actions accessible to keyboard/VoiceOver; group 5-star rating controls into single `.accessibilityAdjustableAction` elements and add human color names + `.isSelected` traits; darken `#FFCC00` foreground accents in Light Mode to meet WCAG AA (`>= 4.5:1`); adopt Dynamic Type (`@ScaledMetric` / `UIFontMetrics`), Automatic Grammar Agreement (`^[...](inflect: true)`), directional chevrons (`chevron.forward`/`backward`), RTL-aware traffic-light & swipe handling, and `accessibilityReduceMotion` crossfades. On watchOS, enforce `allowAppleShortcutsAccess` + unlocked collection guards in `WatchAppIntents`, wire `CMAltimeter` elevation in `WatchHealthAndSensorService`, remove nested Crown `ScrollView` / double haptics, and upgrade `CurioWatchWidgets` with `.privacySensitive()`, curved `.accessoryCorner`, `.widgetAccentable()`, and interactive `Button(intent:)`.

**Acceptance criteria:**
- [x] Every interactive control on macOS is reachable via `Tab` / Full Keyboard Access with a visible focus indicator, and Light Mode yellow/cyan badges achieve `>= 4.5:1` text contrast.
- [x] VoiceOver exposes single adjustable rating controls, human color names, accessible Gallery card menus, and zero `"1 items"` / `"1 buttons"` pluralization bugs.
- [x] Watch complications render `.accessoryCorner` properly with `.privacySensitive()` on stopwatch/workflow titles and interactive `Button(intent:)`, and `WatchAppIntents` respects `allowAppleShortcutsAccess`.

**Verification:**
- [x] Tests pass: `bash scripts/check_constraints.sh --task && xcodebuild -project Curio.xcodeproj -scheme Curio -destination 'platform=macOS,arch=arm64' CODE_SIGNING_ALLOWED=NO test`
- [x] Build succeeds: `bash scripts/check_constraints.sh --builds`
- [x] Manual check: Navigate main workspace via keyboard `Tab` + verify RTL layout (`-AppleTextDirection YES`) and Watch complication previews.

**Dependencies:** Task 20

**Files likely touched:**
- `Curio/DesignSystem/LiquidGlassDesignSystem.swift`
- `Curio/Views/DocumentInspectorView.swift`
- `CurioWatch/Intents/WatchAppIntents.swift`
- `CurioWatch/Services/WatchHealthAndSensorService.swift`
- `CurioWatchWidgets/CurioWatchWidgets.swift`

**Estimated scope:** Medium (5 files)

---

## Checkpoint 5: After Tasks 18–21 (Full UX, Accessibility & HIG Compliance)
- [x] All macOS, iOS, and watchOS targets build cleanly and pass unit + `Break-UI` viewport & accessibility tests
- [x] Zero unconfirmed destructive actions, zero false-positive `try?` toasts, and full keyboard focus visibility
- [x] Review with human before proceeding to Phase 5

---

## Phase 5: Xcode Enhanced Security, Constraint Ratchets & Notarization Pipeline

### Task 22: Apply Xcode Enhanced Security (`arm64e`, MTE soft-mode, `SWIFT_STRICT_CONCURRENCY=complete`) & sandbox alignment

**Description:** Execute the approved settings from `xcode-security-audit-plan.md`: set `ENABLE_ENHANCED_SECURITY: YES`, `SWIFT_STRICT_CONCURRENCY: complete`, `DEAD_CODE_STRIPPING: YES`, and Clang security warnings in `project.yml` (retaining Universal `arm64e/arm64 + x86_64` on macOS); create `Curio.xcodeproj/project.xcworkspace/xcshareddata/WorkspaceSettings.xcsettings` (`iOSPackagesShouldBuildARM64e` & `macOSPackagesShouldBuildARM64e` for `CurioCore`); wire `CurioiOSAppStore.entitlements` to all `CurioiOS` configurations (`Debug`, `Release`, `AppStoreRelease`); add Enhanced Security v2 entitlements to `Curio` and `CurioiOS` (plus soft-mode MTE on `CurioiOS`); and align `ENABLE_APP_SANDBOX: YES` + `website/privacy.html` sandbox storage documentation.

**Acceptance criteria:**
- [x] `xcodebuild -showBuildSettings` confirms `ENABLE_ENHANCED_SECURITY = YES`, `SWIFT_STRICT_CONCURRENCY = complete`, `DEAD_CODE_STRIPPING = YES`, and `CODE_SIGN_ENTITLEMENTS` set across all `Curio` and `CurioiOS` configurations.
- [x] `Curio`, `CurioiOS`, `CurioWatch`, and `CurioWatchWidgets` compile with **zero Swift 6 strict-concurrency errors or warnings**.
- [x] `website/privacy.html` accurately documents App Sandbox container storage for both Mac App Store and Direct `.dmg` builds.

**Verification:**
- [x] Build succeeds: `xcodegen generate && bash scripts/check_constraints.sh --builds`
- [x] Tests pass: `xcodebuild -project Curio.xcodeproj -scheme Curio -destination 'platform=macOS,arch=arm64' CODE_SIGNING_ALLOWED=NO test`
- [x] Manual check: Inspect `Curio.entitlements`, `CurioAppStore.entitlements`, and `CurioiOSAppStore.entitlements` via `plutil -lint`.

**Dependencies:** Task 21

**Files likely touched:**
- `project.yml`
- `Curio.xcodeproj/project.xcworkspace/xcshareddata/WorkspaceSettings.xcsettings`
- `Curio/Curio.entitlements`
- `Curio/CurioAppStore.entitlements`
- `CurioiOS/CurioiOSAppStore.entitlements`

**Estimated scope:** Medium (5 files)

---

### Task 23: Ratchet `CONSTRAINTS.md` / `check_constraints.sh`, write `xcode-security-settings.md` & add `.dmg` notarization gate

**Description:** Record all Xcode hardening decisions in `xcode-security-settings.md` (and clean up `xcode-security-audit-plan.md` if desired), update `website/privacy.html` sandbox copy, add a `scripts/verify_dmg_release.sh` helper enforcing `codesign --verify --deep --strict`, `xcrun stapler validate`, and `spctl -a -vvv -t exec` before publishing any `.dmg`, and ratchet `CONSTRAINTS.md` + `scripts/check_constraints.sh` to enforce: (1) zero obfuscated byte-array credentials, (2) `PrivacyInfo.xcprivacy` in every target, (3) `<2,500` lines per production `.swift` file, and (4) zero `.focusEffectDisabled()` regressions in `LiquidGlassDesignSystem.swift`.

**Acceptance criteria:**
- [x] `CONSTRAINTS.md` and `scripts/check_constraints.sh` enforce the new ratchets without weakening any existing floor metric.
- [x] `xcode-security-settings.md` documents every enabled/deferred Xcode security setting and rationale.
- [x] `scripts/verify_dmg_release.sh` fails fast (`exit 1`) on any unnotarized `.dmg` (verified against the uploaded unnotarized `Curio.dmg`).

**Verification:**
- [x] Tests pass: `bash scripts/check_constraints.sh --full`
- [x] Tests pass: `xcodebuild -project Curio.xcodeproj -scheme Curio -destination 'platform=macOS,arch=arm64' CODE_SIGNING_ALLOWED=NO test`
- [x] Manual check: Run `bash scripts/verify_dmg_release.sh` against an unnotarized bundle to confirm non-zero Gatekeeper rejection detection.

**Dependencies:** Task 22

**Files likely touched:**
- `CONSTRAINTS.md`
- `scripts/check_constraints.sh`
- `scripts/verify_dmg_release.sh`
- `xcode-security-settings.md`
- `website/privacy.html`

**Estimated scope:** Medium (5 files)

---

## Checkpoint 6: Final Production Release Candidate Sign-Off
- [x] `bash scripts/check_constraints.sh --full` passes 100% (`floor-guard`, `secrets`, `arch`, `deps`, `watch-privacy`, file-size & focus-ring ratchets, `CurioCoreTests`, and all platform builds)
- [x] `CurioTests` (`macOS`) passes 100% with zero `withKnownIssue` workarounds remaining
- [x] Ready to port verified diff to `/Users/jack/Projects/CollectionsApp` upon human sign-off
