# Constraints

Last reviewed: 2026-12-01

## Floor (always enforced, no setup required)

- No new suppression comments: `swiftlint:disable`, `@ts-ignore`, `eslint-disable`, `nosemgrep`, `gitleaks:allow`
- No unimplemented stubs: `fatalError("Not implemented")`, `fatalError("TODO")`, empty `catch {}`, `TODO` placeholders standing in for implementation
- No skipped or deleted tests: `@Test(.disabled`, `XCTSkip(`, deleted `*Tests.swift` files, or stripped `#expect` / `XCTAssert` assertions
- No secrets in source: hardcoded API keys, private PEM blocks, `sk_live_`, `ghp_`, `AIza`, or 28-character recovery keys (redacted reporting only)
- This file does not get weakened to make a change pass

## Enforced with numbers

| Dimension | Rule | Checked by | Runs at |
|-----------|------|-----------|---------|
| Floor & Diff Guard | Zero floor violations against base ref | `node scripts/floor-guard.mjs --base a2de259eb2821d2a04962eca5ec9c9a568d346c8` | every task, review |
| Secrets | Zero hardcoded secret patterns (redacted output) | `bash scripts/check_constraints.sh --secrets` | every edit, task end |
| Architecture: Core | `CurioCore` contains ≤ 0 `AppKit`/`UIKit`/`WatchKit` imports | `bash scripts/check_constraints.sh --arch` | every edit, task end |
| Dependencies | ≤ 0 third-party remote package URLs (`100%` Apple frameworks) | `bash scripts/check_constraints.sh --deps` | task end, review |
| Watch Privacy | ≥ 1 `.privacySensitive` redaction guard in Watch/Widget views & ≤ 0 plaintext `sendMessage([` dictionary calls | `bash scripts/check_constraints.sh --watch-privacy` | task end, review |
| Core Types & Tests | ≥ 26 passing `CurioCore` tests, ≤ 0 failures under Swift 6.0 | `swift test --package-path Packages/CurioCore` | task end (under 15s) |
| Multi-Platform Build | ≤ 0 build errors across `Curio` (macOS), `CurioiOS` (iOS), `CurioWatch` & `CurioWatchWidgets` (watchOS) | `bash scripts/check_constraints.sh --builds` | phase checkpoints, review |

## Measured, not yet enforced

| Metric | Today | Direction |
|--------|-------|-----------|
| `CurioCore` automated test count | 26 | must not fall |
| Watch sync envelope full-original media count | 0 | must not grow |

## Exceptions

| ID | Rule | Path | Reason | Owner | Expires |
|----|------|------|--------|-------|---------|
