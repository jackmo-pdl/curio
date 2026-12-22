# Curio — Live Step Tracker & Release Board

> **Single Source of Truth:** Work directly on `main` in `~/Projects/CollectionsReview`.  
> **Historical Logs:** Earlier audit and feature logs live in [`tasks/archive/todo-through-2026-12-17.md`](archive/todo-through-2026-12-17.md).

---

## 1. Current Focus / Active Steps
- [x] Ship **Build `38`** (`v2.9.1`, tag `v2.9.1-b38`): sync changelogs/ASO/website docs, cut & push `v2.9.1-b38`, register signed `.xcarchive` builds into Xcode Organizer (`scripts/build_appstore.sh --upload-all --open-xcode`), and upload `CurioiOS` + `Curio` to App Store Connect
- [x] Tutorial & Barcode Studio UX Polish: unified size-preserving pulsing soft gradient outline/glow across all highlighted buttons/cards/inputs, larger-text compact translucent Liquid Glass tutorial cards with feathered dark/blurred backdrop halos and unobstructed Summary/list placement, direct checkmark New Collection prompt, automatic Document → Barcode Studio saving titled by document name, larger icon-only Copy + pronounced blue text-only `Open in Barcode Studio` document barcode popup, and dot-free Barcode Studio previews showing only the barcode type beneath the image and encoded data solely in Content
- [x] Ship **Build `37`** (`v2.9.1`, tag `v2.9.1-b37`): sync changelogs/ASO/website docs, commit & push tag, register signed `.xcarchive` builds into Xcode Organizer (`scripts/build_appstore.sh --open-xcode`), and upload `CurioiOS` + `Curio` to App Store Connect
- [x] Replace mock tutorial stage previews with a **100% real-UI interactive Sneaker Collection tutorial** across Mac, iPhone, and iPad (pulsing glowing real buttons + modal-sheet guide overlays, pre-filled `"Sneaker Collection"` with `Model Name` / `Designer` / `Cost`, guided `"Condition"` dropdown + `"Photo"` image + `"Total Value"` summary setup, 2 pre-filled sneakers + 3rd `$300` entry auto-updating summary `$630 → $930`, `Condition`-grouped Table view, live Charts, `New Linked Note` two-way `[[Document]]` linking, and printable `Code 128` shoebox barcode generation in fields and tables)

---

## 2. Queued for Next Build (`Build 39+`)
- [ ] Optional: Promote Build `38` in App Store Connect after current review / TestFlight processing completes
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
| `v2.9.1-b38` | `v2.9.1` (Build `38`) | `2026-12-22` | Compact translucent Liquid Glass tutorial cards with feathered dark/blurred halos, unified pulsing contour glow, Document → Barcode Studio library sync, and dot-free Barcode Studio UI |
| `v2.9.1-b37` | `v2.9.1` (Build `37`) | `2026-12-22` | Real-UI Sneaker Collection interactive tutorial, `Condition`-grouped Table view & inline barcode cells, and Xcode Organizer archive auto-registration |
| `v2.9.1-b36` | `v2.9.1` (Build `36`) | `2026-12-21` | First-Open Welcome Card, `OnboardingTourCoordinator`, connected `Collection → Fields & Lists` spotlight tour, problem-first ASO kits, Xcode Cloud `ci_scripts/` |
| `v2.9.1-b35` | `v2.9.1` (Build `35`) | `2026-12-19` | Sequential AAMVA parsing, blurred scan modal, tutorial & Retina polish, SF Symbol micro-animations |
| `v2.9.1-b34` | `v2.9.1` (Build `34`) | `2026-12-19` | Notes & Notebooks, `[[Document]]` links, Share to Note, full-screen Barcode Studio (14 encoders, 20-standard decoder, Vision + CoreML), 26 field types, 53 Shortcuts actions |
| `snapshot/pre-notes-barcode` | Pre-`2.9.1` Backup | `2026-12-18` | Immutable snapshot prior to Notes & Barcode Studio expansion |
