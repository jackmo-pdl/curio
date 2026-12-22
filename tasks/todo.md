# Curio — Live Step Tracker & Release Board

> **Single Source of Truth:** Work directly on `main` in `~/Projects/CollectionsReview`.  
> **Historical Logs:** Earlier audit and feature logs live in [`tasks/archive/todo-through-2026-12-17.md`](archive/todo-through-2026-12-17.md).

---

## 1. Current Focus / Active Steps
- [x] Lock North Star Mission & problem-first positioning (everyday life + small-business inventory & live analytics)
- [x] Patch Mac & iOS App Store ASO kits (`marketing/app-store-aso-kit.md`, `marketing/ios-app-store-aso-kit.md`, `scripts/asc_sync_ios.py`)
- [x] Ship First-Open Welcome Card, `OnboardingTourCoordinator` (`@MainActor @Observable`), connected `Make a Collection → Modify Fields & Lists` flow, and dynamic `Anchor<CGRect>` spotlight callouts across Mac, iPhone, and iPad
- [x] Archive & upload **Build `36`** (`v2.9.1`) for both `CurioiOS` and `Curio` to App Store Connect (`VALID`)
- [x] Configure **Xcode Cloud** (`ci_scripts/ci_post_clone.sh`, `ci_scripts/ci_pre_xcodebuild.sh`, and Release Archive workflow)
- [x] Backfill permanent Git tags (`v2.9.1-b34`, `v2.9.1-b35`, `v2.9.1-b36`) and `scripts/cut_build.sh`

---

## 2. Queued for Next Build (`Build 37+`)
- [ ] Optional: Promote Build `36`+ in App Store Connect after current `WAITING_FOR_REVIEW` pass completes
- [ ] Optional: Visual website refresh in Framer (preserving `/packs/v1/*`, `/docs/`, `/learn/`, and `/privacy.html` redirects on `curiodb.app`)

---

## 3. Standard Checklist for Every New Build (`bash scripts/cut_build.sh <VERSION> <BUILD>`)
1. Log each completed change under `## [Unreleased]` in [`CHANGELOG.md`](../CHANGELOG.md) as work happens.
2. Promote `[Unreleased]` notes into [`CHANGELOG.md`](../CHANGELOG.md), [`marketing/changelog-macos.md`](../marketing/changelog-macos.md), [`marketing/changelog-ios.md`](../marketing/changelog-ios.md), [`marketing/brand-messaging-guide.md`](../marketing/brand-messaging-guide.md), [`README.md`](../README.md), and [`website/download.html`](../website/download.html).
3. Run `bash scripts/cut_build.sh <VERSION> <BUILD>` — runs `check_constraints.sh --task`, bumps `project.yml` + `Curio.xcodeproj`, commits, stamps immutable backup tag `v<VERSION>-b<BUILD>`, and pushes `main` + the tag to GitHub (triggering Xcode Cloud).

---

## 4. Recent Shipped Builds & Permanent Git Tag Snapshots

| Tag | Version & Build | Date | Highlights |
|---|---|---|---|
| `v2.9.1-b36` | `v2.9.1` (Build `36`) | `2026-12-21` | First-Open Welcome Card, `OnboardingTourCoordinator`, connected `Collection → Fields & Lists` spotlight tour, problem-first ASO kits, Xcode Cloud `ci_scripts/` |
| `v2.9.1-b35` | `v2.9.1` (Build `35`) | `2026-12-19` | Sequential AAMVA parsing, blurred scan modal, tutorial & Retina polish, SF Symbol micro-animations |
| `v2.9.1-b34` | `v2.9.1` (Build `34`) | `2026-12-19` | Notes & Notebooks, `[[Document]]` links, Share to Note, full-screen Barcode Studio (14 encoders, 20-standard decoder, Vision + CoreML), 26 field types, 53 Shortcuts actions |
| `snapshot/pre-notes-barcode` | Pre-`2.9.1` Backup | `2026-12-18` | Immutable snapshot prior to Notes & Barcode Studio expansion |
