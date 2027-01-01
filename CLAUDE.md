# KWh Gas Companion — working notes for Claude

iOS app (SwiftUI, iOS 18 target) with an Android port (`MyEVCompanion-Android/`) and shared data in
`shared/`. Xcode project: `KWh Gas Companion.xcodeproj`, scheme `KWh Gas Companion`, unit tests in
`KWh Gas CompanionTests` (UI tests are not run in CI). If `DESIGN.md` exists at the repo root, read it
before changing any UI.

## What you can and cannot verify

- Cloud sessions run on Linux: **Swift cannot be compiled or run there.** Say plainly what was not built
  or seen on a device. Never describe Swift you wrote as "builds" or "works" without a build.
- Local build and test (on a Mac):
  `xcodebuild -project "KWh Gas Companion.xcodeproj" -scheme "KWh Gas Companion" -destination "platform=iOS Simulator,name=<an installed iPhone simulator>" CODE_SIGNING_ALLOWED=NO test -only-testing:"KWh Gas CompanionTests"`
- **CI may be off.** `ios.yml` ("iOS build and tests") was found disabled in the repo's Actions settings
  (last changed 2026-11-11; the workflow file itself talks about saving macOS minutes), so PRs get no
  build. Do not re-enable it; the owner decides. When a PR
  shows no checks, look at the workflow's state (`gh workflow list --all`, or the GitHub Actions workflow
  list) and at recent runs **before** proposing a cause. If the workflow is on, note it only runs on
  non-draft PRs and skips markdown-only changes.

## Swift and concurrency

- The project builds in **Swift 5 language mode** (`SWIFT_VERSION = 5.0`), but Xcode reports Swift 6
  concurrency diagnostics (actor isolation, `Sendable`). Those become errors in Swift 6 mode, so treat
  every new warning as a blocker and fix it in the same change.
- Third-party SDK delegate protocols are often nonisolated (e.g. Google Mobile Ads). Do not mark a class
  that conforms to them `@MainActor`; look up UIKit objects in a main-actor view and pass them in.
- Anything that touches UI must be checked for **reachability**: trace from app launch to where it is
  presented, and look at environment flags that gate it (for example `adsInlineEnabled` is set to
  `false` app-wide in `MainTabView`, so inline banner cards never show).
- Debug builds must use Google's sample ad units; never show ad unit IDs or debug readouts to users.

## Editing safety

- Prefer the Edit tool for source changes. Avoid `sed`/`awk`/Python rewrites of Swift files.
- If a script edits files, run `git diff --stat origin/main` and read every **deleted** line before
  committing. Look at the whole diff, not just the part you meant to change. An earlier script deleted
  a class declaration this way and broke the build.
- Check that braces and declarations are still balanced after any block removal.

## Branches and PRs

- One feature per branch, from fresh `origin/main`; one PR per feature. Say when two PRs touch the same
  files so merge order can be decided.
- PRs are squash-merged. Do not merge, close or delete anything unless the owner asks.
- Before asking to merge, report: what was built and tested (and what was not), warnings seen, the code
  path that makes the feature reachable, and anything unverified. Wait for the owner's go-ahead.
- After merges, give the owner exact local sync commands (see `.claude/skills/sync`).

## Where things live

- Themes: `BrandThemeEngine.swift` (`BrandTokens`), `SystemTheme.swift` and `ThemeCoordinator.swift`
  (`AppThemeSpec`), `TeslaAppStyle.swift` (Tesla-look components), `DashboardView.swift`.
- Ads: `AdMobBannerView.swift` (`AdsConfig`), `AdBannerCard.swift`, `NativeAds.swift`.
- Settings: `SettingsView.swift`. Auth: `TeslaAuthManager.swift`, `TeslaMateStore.swift`.

## Working state and handoff

Read `CONTEXT.md` before starting: current focus, locked decisions, verify commands, open questions.

Standing rules:
- Ads: fixed 320x50 banners and native ad cards (`NativeAds.swift`) only. Do not add interstitial, app-open, rewarded or adaptive/large banner ads.
- Label paid content in plain sight: "Advertisement" above banners, the "Ad" badge on native ads, "Paid link" beside every link that can earn money, "From the developer" on own promotions.
- Never describe the app as free (app copy, README, store text, PR descriptions, code comments).
- Do not request or trigger Codex reviews (e.g. "@codex review") on pull requests.
- Prefer complete, compiling file replacements over fragments; no placeholder or "coming soon" screens.
- Nothing is done until the checks in `CONTEXT.md` pass. Report plainly when UI tests, device-only or network-dependent checks could not run.

## Session handoff
When asked to "wrap up" / "session handoff", or before clearing a long session:
- Update `CONTEXT.md` (focus, decisions, open questions, "Pick up here", date). Keep it short — this repo is public.
- Then reply in chat with a handoff summary: where it started; what shipped (PRs/commits); key files;
  running state (simulators, servers) with how to stop them; verification commands and results;
  deferred items; one-line "pick up here".
