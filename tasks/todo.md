# Curio — Live Step Tracker & Release Board

> **Single Source of Truth:** Work directly on `main` in `~/Projects/CollectionsReview`.  
> **Historical Logs:** Earlier audit and feature logs live in [`tasks/archive/todo-through-2026-12-17.md`](archive/todo-through-2026-12-17.md).

---

## 1. Current Focus / Active Steps
- [x] Add **Siri & Menu Bar Antigravity CLI Shortcuts** (`scripts/agy_siri_trigger.sh`, `scripts/generate_dev_siri_shortcuts.py`, and signed `.shortcut` bundles in `scripts/dev-shortcuts/`) for 1-tap / Siri **`Commit and Publish Curio`** and **`Ship Curio Build`** (auto-registering signed `.xcarchive` builds into Xcode Organizer via `scripts/build_appstore.sh --open-xcode`)
- [x] Replace mock tutorial stage previews with a **100% real-UI interactive Sneaker Collection tutorial** across Mac, iPhone, and iPad (pulsing glowing real buttons + modal-sheet guide overlays, pre-filled `"Sneaker Collection"` with `Model Name` / `Designer` / `Cost`, guided `"Condition"` dropdown + `"Photo"` image + `"Total Value"` summary setup, 2 pre-filled sneakers + 3rd `$300` entry auto-updating summary `$630 → $930`, `Condition`-grouped Table view, live Charts, `New Linked Note` two-way `[[Document]]` linking, and printable `Code 128` shoebox barcode generation in fields and tables)
- [x] Clean 840 MB of untracked local clutter (root PDFs/HTML, draft `logos/`, `dist/`, `build/`, caches, and `.DS_Store` files)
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
