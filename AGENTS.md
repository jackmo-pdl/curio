# Agent Guidelines

Read `CONSTRAINTS.md` before writing code. Do not weaken it to make a change pass.

- Run `bash scripts/check_constraints.sh --fast` during edits and `bash scripts/check_constraints.sh --task` at the end of each task.
- **Step-by-Step Verification & Alignment:** Execute multi-part plans one step at a time, pausing between each step to verify there is zero code degradation and to review and confirm alignment with the user before moving to the next step.
- **Automatic Changelog & Task Sync:** Every time a set of revisions is completed, automatically log the changes under `## [Unreleased]` in `CHANGELOG.md` and update `tasks/todo.md` so project tracking stays continuously organized.
- **Step & Roadmap Tracking:** Keep `tasks/todo.md` updated as a concise 1-page step board (`Current Focus`, `Queued for Next Build`, `Recent Shipped Builds`). Archive lengthy historical checklists under `tasks/archive/`.
- **Single-Branch & Tag Discipline:** Work cleanly toward `main` (avoid pushing long-lived worktree/fork branches to `origin`). Use immutable annotated Git tags (`v<VERSION>-b<BUILD>`, e.g. `v2.9.1-b36`) to snapshot every build instead of `backup/*` branches.
- **Every New Build Rule:** Whenever cutting or uploading a new build, always update `CHANGELOG.md` (promoting `## [Unreleased]`), `marketing/changelog-macos.md`, `marketing/changelog-ios.md`, `marketing/brand-messaging-guide.md`, `marketing/app-store-aso-kit.md`, `marketing/ios-app-store-aso-kit.md`, `README.md`, and `website/` (`download.html` / `index.html`), then tag and push via `bash scripts/cut_build.sh <VERSION> <BUILD>`.
- **Typography & Inline Separators:** Never use middle-dot or bullet-operator characters (`∙`, `·`, or inline `•`) to separate text strings in UI labels, badges, subtitles, headers, or cards. Use clean natural punctuation (em-dashes `—`, commas `, `, colons `: `, parentheses `( )`) or separate layout elements instead.
