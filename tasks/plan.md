# Implementation Plan: Curio Production Hardening, Sync Convergence, Store Unification & UX Overhaul

> Generated in read-only planning mode (`/grill-me` + `/planning-and-task-breakdown`). All architectural branches resolved interactively with the user. Review and approve before Task 1 execution begins.

## Overview

Harden, simplify, and polish **Curio** across macOS (`Curio`), iOS/iPadOS (`CurioiOS`), `Packages/CurioCore`, and the Cloudflare Worker (`website/workers/web-image-worker.js`) inside `/Users/jack/Projects/CollectionsReview` (keeping `/Users/jack/Projects/CollectionsApp` untouched until verified; `CurioWatch` / `CurioWatchWidgets` retired by product decision on 2026-12-17). This plan resolves all release-blocking security vulnerabilities, codec/numeric crashes, multi-device sync split-brain bugs, `3.65s` full-DB reload stalls, god-file monoliths, dead code, modality friction, Apple HIG / accessibility gaps, and Xcode Enhanced Security settings through 23 small, vertically sliced tasks grouped into 6 checkpointed phases.

---

## Architecture Decisions (Confirmed via `/grill-me`)

1. **Workspace & Verification Isolation**: All planning (`tasks/plan.md`, `tasks/todo.md`) and execution happen strictly in `/Users/jack/Projects/CollectionsReview` first; `/Users/jack/Projects/CollectionsApp` remains untouched as a clean reference until all phases pass verification.
2. **Migration Contract (Pre-Launch / Developer Data)**: Preserve lossless local migrations for `CurioLibrary.sqlite` (`schema_migrations`) and local Keychain secrets (`curio.master.aes256.v1` → `"curio.vault.hkdf.v2"`, keeping `"curio.demo.showcase"` scoped for showcase/tests), while clean-breaking CloudKit (`CKRecordZone` + `CKServerChangeToken`) and sync wire envelopes without legacy v1 shims.
3. **Web Image Search Credential Model**: Delete the hardcoded XOR Brave token from `WebImageDiscoveryService.swift`. Serve `GET /brave/images` on the Cloudflare Worker to both Free Tier (`20 req/min/IP`) and verified Pro (`60 req/min/IP` via Ed25519 `CURIO1.` licenses or App Store signed JWS) with Cloudflare edge caching, third-party `Origin` blocking, and server-enforced `safesearch=strict` (retaining optional Keychain BYOK and offline Wikimedia fallback).
4. **Encrypted `.curioarchive` Default Backups & Session-Gated Vaults**:
   - Make encrypted `.curioarchive` (embedding `wrappedVaultDEK` so `"curio.vault.hkdf.v2"` `.secret` fields decrypt after a fresh-device restore) the default **Back Up Workspace…** format across Mac and iOS; gate secondary Plaintext JSON export behind biometric/passphrase unlock + warning.
   - Separate `curio.vault.recovery_key.v1` from `curio.sync.keyring.state.v1` in Keychain and gate SQLite `is_locked == 1` decryption strictly on active `unlockedCollectionIDs`, guarding `upsertDocument` against ever overwriting encrypted rows with redacted `[:]` records.
5. **External URL Automation (`curio://`)**: Remove `curio-pair` from OS `CFBundleURLSchemes` (in-app QR camera / paste sheet only + mandatory 6-digit SAS confirmation) and remove `curio://seed-examples`. Route `curio://add` to a pre-filled Draft sheet by default unless a user-generated Keychain URL Token (`?token=...`) is supplied.
6. **Exact Base-10 `Foundation.Decimal` Currency**: Back `.currency` values (`FieldValue.currency(Decimal)`) and financial rollups/formulas (`SUM`, `MONTHLY_COST`, `ANNUAL_COST`) with `Foundation.Decimal`, persisted in SQLite `text_val` (exact base-10) alongside `num_val` (`Double` for indexed SQL sorting), keeping general `.decimal` fields on `Double`.
7. **Unified Core Store & Modular View Files**: Extract `@MainActor @Observable public final class CurioVaultSessionStore` + `CurioPlatformHostDelegate` into `Packages/CurioCore` (`0` UI framework imports) with `<2ms` incremental document updates, shared undo stack, shared `MediaVault` domain encryption, and shared `CurioShortcutsHostStore`. Decompose `ModalsAndSheets.swift` (`12,165` lines) and `MobileDocumentViews.swift` (`6,818` lines) into focused feature files (`<= 2,500` lines ceiling).
8. **Apple Contacts Editing Model & First-Class Inline Workspace Modes**:
   - Keep `DocumentDetailColumnView` (macOS) and `MobileDocumentDetailView` (iOS/iPadOS) calm and read-only by default (with 1-tap inline checkboxes & star ratings on iOS too); clicking `Edit` (`⌘E`) switches the Detail Pane into in-place inline editing, reserving a modal sheet solely for `New Document`.
   - Promote `List`, `Gallery`, `Table`, `Kanban Board`, and `Charts` to first-class inline workspace modes in the main window, retiring the duplicate `CollectionExplorerSheet` / iPad Explorer modals.
9. **Clean-Sweep Hygiene & Destructive Safeguards**: Delete all verified zero-caller dead code (keeping legacy JSON enum decode fallbacks), consolidate duplicate toolbar/sidebar/Settings controls, and add confirmation alerts (with exact affected item counts) + `⌘Z` / iOS `"Deleted • Undo"` toast for destructive actions.
10. **Xcode Enhanced Security, App Sandbox & Universal macOS**: Enable `ENABLE_ENHANCED_SECURITY = YES`, `WorkspaceSettings.xcsettings` (`arm64e` for `CurioCore`), Enhanced Security v2 + soft-mode MTE entitlements, `SWIFT_STRICT_CONCURRENCY = complete`, and `DEAD_CODE_STRIPPING = YES`; keep App Sandbox ON for both Direct `.dmg` and App Store (updating `website/privacy.html`); and retain Universal macOS slices (`arm64e/arm64 + x86_64`).

---

## Dependency Graph

```
Phase 0 (Credentials, Worker Auth, Deep Links, App Store Manifests)
   │
   ▼
Phase 1 (SQLite/Keychain Vault Isolation -> SecretFieldCipher v2 + .curioarchive -> MediaVault -> DataBridge)
   │
   ▼
Phase 2 (CRLF/Locale Codecs -> Int64/Infinity Guards -> Decimal Currency -> Sync Tombstones/Split Ratchets/CKRecordZone)
   │
   ▼
Phase 3 (CurioDatabase.close + Batched Tx -> CurioVaultSessionStore -> LazyVGrid/Async Cache -> Monolith File Split + Dead Code Removal)
   │
   ▼
Phase 4 (In-Place Detail Editing -> Inline Table/Kanban/Charts Modes -> Confirmations/Undo -> HIG Focus/VoiceOver/Contrast/Watch)
   │
   ▼
Phase 5 (Xcode Enhanced Security + arm64e Slices + Entitlements -> CONSTRAINTS.md Ratchets + Release Notarization Script)
```

---

## Task List Index (`tasks/todo.md`)

### Phase 0: Emergency Credential, Backend & App Store Blockers
- [x] Task 1: Remove hardcoded Brave key & authenticate Cloudflare Worker `/brave/images`
- [x] Task 2: Harden Stripe license activation, add webhook minting & wire post-checkout frontend
- [x] Task 3: Lock down `curio-pair` & `curio://` deep links with URL token & draft preview
- [x] Task 4: Fix iOS StoreKit cold-start listener, Privacy manifests (`ITMS-91053`) & Export Compliance

### Checkpoint 1: Release & Credential Blockers Cleared
- [x] `bash scripts/check_constraints.sh --task` and `Curio` / `CurioiOS` / `CurioWatch` builds pass; zero client secrets remain

### Phase 1: Vault Session Isolation, `SecretFieldCipher` v2 & Loopback API Hardening
- [x] Task 5: Enforce session-gated vault hydration, split Keychain items & atomic lock transitions
- [x] Task 6: Upgrade `SecretFieldCipher` to vault-derived HKDF v2 & default `.curioarchive` backups
- [x] Task 7: Partition `MediaVault` encryption domains across Mac, iOS, Watch & `.group` image fields
- [x] Task 8: Harden `LocalDataBridgeServer` against DNS rebinding, socket DoS & `.secret` writes

### Checkpoint 2: Zero Vault Leaks & Hardened Local API
- [x] All vault isolation & `DataBridgeRouter` regression tests pass as strict `#expect`s (`0` known issues in `CurioAppTests`)

### Phase 2: Codecs, Numeric Safety, `Decimal` Currency & Multi-Peer Sync Convergence
- [x] Task 9: Fix CRLF CSV parsing, locale comma decimals & `.timeInterval` / `+1` phone round-trips
- [x] Task 10: Eliminate `Double -> Int64` traps, `Infinity` JSON crashes & Watch Crown clamping
- [x] Task 11: Adopt `Foundation.Decimal` for `.currency` fields & fix formula/chart math + `SIGBUS`
- [x] Task 12: Harden `CurioSyncKeyring` & `CurioSyncCoordinator` with split ratchets, roster gossip & HLC tombstones
- [x] Task 13: Migrate `ZeroKnowledgeiCloudRelay` to `CKRecordZone` change tokens & serialize `WCSession` bridges

### Checkpoint 3: Deterministic Codec, Formula & Sync Convergence
- [x] All `10` previously failing `withKnownIssue` regressions in `CurioStressAndEdgeCaseTests` converted to strict `#expect`s and passing (`0` known issues remaining)

### Phase 3: Core Store Unification, Incremental Performance & Monolith Decomposition
- [x] Task 14: Add `CurioDatabase.close()`, batched bulk transactions & `CurioVaultSessionStore` in `CurioCore`
- [x] Task 15: Migrate `WorkspaceStore`, `MobileWorkspaceStore` & `WatchWorkspaceStore` onto `CurioVaultSessionStore`
- [x] Task 16: Virtualize grids/tables (`LazyVGrid`/`LazyVStack`), cap chart textures & add async iOS image cache
- [x] Task 17: Split `ModalsAndSheets.swift` & `MobileDocumentViews.swift` into feature files & delete dead code

### Checkpoint 4: Sub-2ms Edits, 120Hz Virtualized Views & Modular Codebase
- [x] Single-field edits execute in `<2ms` without full-DB reload; all Swift files `<2,500` lines; all 3 platform apps build & pass tests

### Phase 4: Inline Editing, Unified Workspace Views, Destructive Safeguards & Apple HIG Polish
- [x] Task 18: Implement Apple Contacts–style in-place Detail editing (`⌘E`) & 1-tap iOS checkboxes/ratings
- [x] Task 19: Promote `List`, `Gallery`, `Table`, `Kanban` & `Charts` to inline workspace modes & retire modal `Explorer`
- [x] Task 20: Add destructive confirmation alerts, `⌘Z` / iOS toast Undo, `do/catch` error banners & menu de-cluttering
- [x] Task 21: Restore keyboard focus rings, VoiceOver traits, WCAG AA contrast, Dynamic Type, RTL & Watch complications

### Checkpoint 5: Full UX, Accessibility & HIG Compliance
- [x] Full Keyboard Access, VoiceOver labels, Light/Dark contrast, and worst-case `Break-UI` viewport tests pass cleanly

### Phase 5: Xcode Enhanced Security, Constraint Ratchets & Notarization Pipeline
- [x] Task 22: Apply Xcode Enhanced Security (`arm64e`, MTE soft-mode, `SWIFT_STRICT_CONCURRENCY=complete`) & sandbox alignment
- [x] Task 23: Ratchet `CONSTRAINTS.md` / `check_constraints.sh`, write `xcode-security-settings.md` & add `.dmg` notarization gate

### Checkpoint 6: Production Release Candidate Complete
- [x] `bash scripts/check_constraints.sh --full` + `xcodebuild test` pass with zero warnings/issues across all targets

---

## Parallelization Opportunities
- **Sequential Spine**: Tasks `5 -> 6 -> 7`, Tasks `9 -> 10 -> 11`, Tasks `12 -> 13`, and Tasks `14 -> 15 -> 17 -> 18/19` modify shared core models/stores and must run sequentially.
- **Parallelizable**: Tasks `1 & 2` (Worker + Brave) can run in parallel with Tasks `3 & 4` (Deep links + Plists/StoreKit); Task `8` (`LocalDataBridgeServer`) is independent of Task `7` (`MediaVault`); Task `16` (Grid/Chart virtualization) can run in parallel with Task `15` once Task `14` defines `CurioVaultSessionStore`.

---

## Risks and Mitigations

| Risk | Impact | Mitigation |
|---|---|---|
| Cold-boot redacted `[:]` records accidentally written back to SQLite, wiping encrypted collections | **High** | Enforce hard guard inside `CurioDatabase.upsertDocument` throwing `CurioSecurityError.vaultLocked` if `collectionIsLocked` or `wasLocked` while caller passes unhydrated record; handle lock toggles strictly inside SQLite `*Locked` transactions (Task 5). |
| Existing local v1 `.secret` envelopes (`"curio.master.aes256.v1"`) or showcase seeds (`"curio.demo.showcase"`) fail to decrypt | **High** | Keep read fallback for `"curio.master.aes256.v1"` with one-time upgrade to `"curio.vault.hkdf.v2"` upon unlock, preserve `"curio.demo.showcase"` for showcase seed tests, and bundle `wrappedVaultDEK` inside `.curioarchive` (Task 6). |
| Splitting `ModalsAndSheets.swift` (`12,165` lines) & `MobileDocumentViews.swift` (`6,818` lines) misses `private` helper visibility or target membership | **Medium** | Use `internal` package/module visibility across extracted feature files and regenerate `Curio.xcodeproj` deterministically from `project.yml` via `xcodegen generate` (Task 17). |
| `SWIFT_STRICT_CONCURRENCY = complete` surfaces new actor-isolation errors in AppKit/UIKit/Network bridges | **Medium** | Serialize `CurioSyncKeyring`/`WCSessionDelegate` first (Tasks 12–13) before turning on strict concurrency enforcement in `project.yml` (Task 22). |

---

## Open Questions
- None — all 12 architectural, security, UX, and build-configuration questions have been resolved. Ready for approval to start **Phase 0 (Task 1)**.
