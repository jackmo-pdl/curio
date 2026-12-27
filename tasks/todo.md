# Curio — Live Step Tracker & Segmented QA / Release Board

> **Single Source of Truth:** Work directly on `main` in `~/Projects/CollectionsReview`.  
> **App Store Review Status:** `v2.9.1` (Build `38`, tag `v2.9.1-b38`) is submitted to App Store Connect (*Waiting for Review*). Keep `website/download.html` on `v2.9.1` until App Store approval lands.  
> **Active Target:** **`v2.9.2` (Build `39`)** — Apple silicon macOS (`arm64` / `arm64e`, `macOS 15.0+`) & iPhone/iPad (`iOS/iPadOS 18.0+`), App Store + StoreKit 2 only.  
> **Historical Logs:** Earlier feature and sprint logs live in [`tasks/archive/todo-through-2026-12-17.md`](archive/todo-through-2026-12-17.md).

---

## 1. Active Release Readiness — `v2.9.2` (Build `39`)

### Completed in `v2.9.2` (Build `39`)
- [x] **Security & Privacy Audit (`SEC-01` – `SEC-25`, `25 / 25` `RESOLVED` in [`SECURITY_PRIVACY_AUDIT.md`](../SECURITY_PRIVACY_AUDIT.md)):**
  - Full-App Lock (`isAppLockEnabled`) enforced across all 53 Apple Shortcuts / App Intents, redacted Home Screen & Desktop Widget snapshots, Share Extension target catalog, and deferred `curio://` / file-open queues (`SEC-01`), plus modal dismissal & `@State` secret scrubbing on lock/background (`SEC-03`), expanded macOS `blurWhenInactive` (`SEC-07`), and sheet `NSWindow.sharingType = .none` + `0s` instant resign-active lock (`SEC-13`).
  - App Group Share Extension Keychain unification (`kSecUseDataProtectionKeychain` entitlement gate, non-destructive `.quarantine/` fallback, per-entry `402` isolation, pixel-bomb guards on `NSImageRep`/`UIImage`, and `defer`-flushed timestamp-preserving outbound audit logs) (`SEC-21` – `SEC-24`).
  - E2EE LAN Sync & Ratchet hardening: Ed25519 challenge-response authentication on LAN `.syncAck`/`.syncPull`, unlocked-vault requirement on `approveJoinRequest`, unified `256`-step FIFO `skippedMessageKeys` window, byte-safe big-endian `UInt32` wire framing + `<= 4 MB` paginated envelopes, atomic `applyInboundEnvelope` with schema tombstones, HLC/`SQLBind.blob(Data())` fixes, and v2 peer fingerprints (`SEC-14` – `SEC-20`).
  - Vault, Clipboard & Network guards: locked-collection `SavedBarcode` isolation (`SEC-02`), authenticated verifier-checked `importRecoveryKey` (`SEC-04`), locked `upsertDocumentLocked` pre-delete guard (`SEC-05`), redacted cross-collection Note backlinks (`SEC-06`), `ConcealedClipboard` (`localOnly` + 45s auto-clear) across URL tokens, pairing URIs, Barcode Studio parsed rows, and `.barcode` field context menus (`SEC-08`), `KeychainSecretStore.deleteData` presence cleanup (`SEC-09`), async DNS re-verification on same-host HTTP redirects (`SEC-10`), showcase secret upgrade (`SEC-11`), CSPRNG/Keychain status check (`SEC-12`), and active `MKLocalSearch` cancellation on Offline Mode toggle (`SEC-25`).
- [x] **Master Cross-Subsystem Audit (`CURIO-001` – `CURIO-081`, `81 / 81` `RESOLVED` in [`CURIO_AUDIT.md`](../CURIO_AUDIT.md)):**
  - All API, Importing, Exporting, Apple Shortcuts, and CSV Handling findings resolved and regression-covered across `Audit*BugTests.swift` and `AuditWave2And3BugTests.swift`.
- [x] **Simplified `Getting Started` Onboarding & Native `TipKit` Discovery:**
  - Streamlined first-run onboarding around a single **`Getting Started`** collection (`5` visual guides, `1` pinned welcome guide) paired with progressive Apple `TipKit` contextual hints (`CurioContextualTips`) and instant reopen/reset from `Help` (macOS) and `Settings -> Guides` (iOS/iPadOS).
- [x] **10-Item Apple HIG, Liquid Glass, Typography, 4pt Grid & Accessibility Overhaul:**
  - `100%` Dynamic Type across `CurioiOS/`, `CurioWidgetsShared/`, and `#else` iOS branches of shared DesignSystem/ShareExtension views (`0` fixed iOS point sizes; `@ScaledMetric` icons/badges).
  - Toolbar/chrome decluttering, progressive-disclosure modals/inspectors, full macOS keyboard navigation (`0` `.focusEffectDisabled()`), iPadOS spatial split-view parity, `CurioSpacing` 4pt grid + `.curioFlexibleSheetFrame(...)` across `100%` of macOS modal sheets, VoiceOver labels + `44pt`/`24pt` hit targets + `AX1–AX5` stacking, luminance-aware `Color.curioAccessibleForeground`, and `accessibilityReduceMotion` guards.
  - Workspace hygiene: extracted `MobilePinnedAndNewCollectionViews.swift` (`all` Swift files `< 2,500` lines), eliminated `100%` of inline `"•"` / `"·"` / `"∙"` bullet separators across app and widget targets, and prepared **`v2.9.2` (Build `39`)**.

### Remaining Release Steps for `v2.9.2` (Build `39`)
- [x] Step 1: Reconcile `SECURITY_PRIVACY_AUDIT.md` (`25 / 25` `RESOLVED`) & `CURIO_AUDIT.md` (`81 / 81` `RESOLVED`) and add Category × Platform Segment Matrices.
- [x] Step 2: Clean up `tasks/todo.md` & `tasks/plan.md` (purge retired targets/distribution refs and add the `Build 40+` Segmented QA / Audit Board).
- [x] Step 3: Sync `CHANGELOG.md`, `marketing/changelog-macos.md`, `marketing/changelog-ios.md`, and `marketing/brand-messaging-guide.md` for `v2.9.2` (Build `39`) while keeping `website/download.html` on `v2.9.1`.
- [x] Step 4: Sync `project.yml` / `Curio.xcodeproj` to `2.9.2` (Build `39`), run `bash scripts/check_constraints.sh` (full verification gates + `239` `CurioCore` tests + macOS & iOS builds), and ratchet `CONSTRAINTS.md` test count floor upward (`192` -> `239`) before cutting tag `v2.9.2-b39`.

---

## 2. Segmented QA & Polish Board (`Build 40+` — Bite-Size Category × Platform Matrix)

> Future audits, UI polish passes, and regression reviews target **one cell (or sub-segment) at a time** instead of monolithic whole-codebase sweeps.

| Category | Shared / `CurioCore` | `macOS` (`Curio`) | `iPhone & iPad` (`CurioiOS`) | `Widgets & Extensions` |
| :--- | :--- | :--- | :--- | :--- |
| **1. Security, Vault & Privacy** | Baseline clean (`SEC-01`–`25`, `CURIO-001`–`081` green) | Baseline clean (`blurWhenInactive`, window capture, instant `0s` lock) | Baseline clean (sheet dismissal & `@State` secret scrub on lock) | Baseline clean (App Lock widget redaction & Data Protection spool key) |
| **2. Onboarding, Guides & Help** | `Getting Started` seeder (`5` guides, `1` pin) | `TipKit` contextual discovery & `Help` menu reset QA | `TipKit` contextual discovery & `Settings -> Guides` reset QA | Starter `.shortcut` catalog & locked/empty widget guidance |
| **3. UI, HIG & Accessibility** | Shared tokens & accessibility helpers | **Queued (`Build 40`):** Migrate `#if os(macOS)` `.system(size:)` calls (`~860` sites) to `CurioTypography` in 4 visual sub-segments (`3A`–`3D` below) | Baseline clean (`100%` Dynamic Type, `44pt` hit targets, `< 2,500`-line views) | Baseline clean (`100%` Dynamic Type, `0` bullet separators) |
| **4. Collections, Notes, Barcodes & Media** | `MediaVault`, FTS5, formulas & `ConcealedClipboard` helpers | Table / Kanban / Charts / Barcode Studio desktop ergonomics | Camera scanner, inline 1-tap fields & iPad split-view ergonomics | Share Sheet media/CSV spooling & Medium Widget 3-cover shelf |
| **5. Sync, Import/Export & Automation** | Signal/PQ E2EE sync, `.curioarchive` & RFC-4180 CSV codecs | Bonjour LAN / CloudKit sync & `curio://` automation QA | StoreKit 2 Pro entitlements & Shortcuts background execution QA | 53 App Intents, Share Target Catalog & Widget timeline reloads |

### Queued `Build 40` Bite-Size Sub-Segments — macOS `.system(size:)` -> `CurioTypography` Migration
*Deferred intentionally from `Build 39` (`v2.9.2`) because iOS/iPadOS/Widgets are already 100% Dynamic Type, while migrating ~860 macOS point-size calls (including ~75 sub-11pt micro-badges/chart ticks and ~280 fractional `*.5pt` calls) should be visually verified screen-by-screen to prevent pill/header clipping:*
- [ ] **Segment `3A` (`macOS` DesignSystem & Shared Chrome):** Migrate `#if os(macOS)` `.system(size:)` sites in `CurioSharedUI.swift`, `CurioAddressMapUI.swift`, `CurioBarcodeSharedUI.swift`, `CurioTrackpadSwipeRow.swift`, `LiquidGlassDesignSystem.swift`, and `WebClipShareSheetUI.swift`.
- [ ] **Segment `3B` (`macOS` Main Workspace, Table/Kanban & Inspector):** Migrate `MainWorkspaceView.swift`, `MainWorkspaceSubviews.swift`, `InlineWorkspaceModesView.swift`, `DocumentInspectorView.swift`, and `VaultMediaAndSearchPillViews.swift` (eliminating `9pt`/`9.5pt`/`10pt`/`10.5pt` micro-badges while checking fixed-height pills).
- [ ] **Segment `3C` (`macOS` Charts & Notes Workspace):** Migrate `CollectionChartsView.swift`, `CollectionChartBuilder.swift`, `NotesWorkspaceSupport.swift`, and `WebClipsWorkspaceSupport.swift` (verifying chart axis ticks & toolbar pills).
- [ ] **Segment `3D` (`macOS` Modals & Barcode Studio):** Migrate `DocumentEditorModal.swift`, `FieldDesignerModal.swift`, `BarcodeStudioModal.swift`, `BarcodeStudioWorkspaceViews.swift`, `FormulaWebImageAndRecipesModals.swift`, `CollectionAndSidebarModals.swift`, `ExplorerAndListsModals.swift`, `ProSecurityAndSyncModals.swift`, and `Settings*` sheets.

---

## 3. Standard Checklist for Every New Build (`bash scripts/cut_build.sh <VERSION> <BUILD>`)
1. Log each completed change under `## [Unreleased]` in [`CHANGELOG.md`](../CHANGELOG.md) as work happens.
2. Promote `[Unreleased]` notes into [`CHANGELOG.md`](../CHANGELOG.md), [`marketing/changelog-macos.md`](../marketing/changelog-macos.md), [`marketing/changelog-ios.md`](../marketing/changelog-ios.md), and [`marketing/brand-messaging-guide.md`](../marketing/brand-messaging-guide.md) (plus [`README.md`](../README.md) when user-facing capabilities change).
3. **Website Download Gate:** Only bump [`website/download.html`](../website/download.html) once the corresponding version is approved and live on the App Store (keep `website/download.html` on the currently live/submitted version while a build is *Waiting for Review*).
4. Run `bash scripts/check_constraints.sh` and then `bash scripts/cut_build.sh <VERSION> <BUILD>` — stamps immutable git tag `v<VERSION>-b<BUILD>` and pushes `main` + tag to GitHub.

---

## 4. Recent Shipped & Submitted Builds

| Tag | Version & Build | Date | Status & Highlights |
|---|---|---|---|
| `v2.9.2-b39` *(pending tag)* | `v2.9.2` (Build `39`) | `2026-12-26` | **Ready for Verification:** `SEC-01`–`SEC-25` & `CURIO-001`–`CURIO-081` complete, streamlined `Getting Started` (5 guides) + `TipKit`, 10-item Apple HIG & Accessibility overhaul, zero bullet separators |
| `v2.9.1-b38` | `v2.9.1` (Build `38`) | `2026-12-22` | **Submitted (Waiting for Review):** Liquid Glass onboarding polish, Document -> Barcode Studio library sync, dot-free Barcode Studio UI |
| `v2.9.1-b37` | `v2.9.1` (Build `37`) | `2026-12-22` | Interactive tutorial refinements, grouped Table view & inline barcode cells, Xcode Organizer archive registration |
| `v2.9.1-b36` | `v2.9.1` (Build `36`) | `2026-12-21` | First-open welcome flow, problem-first ASO kits, Xcode Cloud `ci_scripts/` |
| `v2.9.1-b35` | `v2.9.1` (Build `35`) | `2026-12-19` | Sequential AAMVA parsing, blurred scan modal, Retina polish, SF Symbol micro-animations |
| `v2.9.1-b34` | `v2.9.1` (Build `34`) | `2026-12-19` | Notes & Notebooks, `[[Document]]` links, Share to Note, full-screen Barcode Studio (14 encoders, 20-standard decoder), 26 field types, 53 Shortcuts actions |
