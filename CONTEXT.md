# CONTEXT

Short working state for the next session (person or AI). Read this first, then `README.md`.
Keep it under ~40 lines. Update it at the end of every working session. This repo is public: keep this file technical — no credentials, business plans or private notes.

## Current focus
- My EV Companion: on-device EV cost tracking for iPhone/iPad, with an Android port in `MyEVCompanion-Android/`.

## Decisions locked
- Yearly recap (owner request, December 31, 2026): `YearRecap.swift` does the sums (unit tested), `YearRecapStoryView.swift` plays them, `YearRecapView.swift` opens them. In Tools all year, on the dashboard in December and January. A missing cost is reported, never called free. No gas comparison without a gas price and miles.
- Road look (owner request, December 31, 2026): `RoadDashboardHero.swift` is the dashboard hero in every theme, with an off switch in the dashboard layout editor. `RoadDashboardData.swift` holds the sums for it, for Costs (`MonthlyCostsView.swift`) and for Service (`ServiceBookView.swift`). `VehicleCutout.swift` needs a real device: Vision cannot cut out subjects on a simulator. All art is drawn in code and is our own.
- State electricity prices (owner request, December 31, 2026): `StateElectricity.swift` holds the October 2026 table, public EIA figures as listed by homecostpulse.com. The site has no API and the app does not read it live. Update the table by hand when a new month is out.
- Banner ads only, fixed 320x50, iOS and Android (PRs #61, #62).
- Never described as free (PR #60).
- Stale offers, tax rates and dates removed (PR #54).

## Verify (run before calling anything done)
```bash
# Build (no signing)
xcodebuild -project "KWh Gas Companion.xcodeproj" -scheme "KWh Gas Companion" \
  -sdk iphonesimulator -destination "generic/platform=iOS Simulator" \
  CODE_SIGNING_ALLOWED=NO build
# Unit tests — pick a simulator id from: xcrun simctl list devices available | grep iPhone
xcodebuild -project "KWh Gas Companion.xcodeproj" -scheme "KWh Gas Companion" \
  -destination "platform=iOS Simulator,id=<UDID>" \
  CODE_SIGNING_ALLOWED=NO -only-testing:"KWh Gas CompanionTests" test
# Android (MyEVCompanion-Android/)
cd MyEVCompanion-Android && ./gradlew testDebugUnitTest assembleDebug   # needs JDK 17 + Android SDK
```
Expected: `** BUILD SUCCEEDED **` and `** TEST SUCCEEDED **`. UI tests are not part of this check — say so rather than implying they passed. Simulator ads are Google test ads; production serving needs a release-like device build checked with Ad Inspector. Expected: `BUILD SUCCESSFUL`. `ios.yml` would run the iOS tests on macos-latest, but it is currently disabled in the repo's Actions settings (check with `gh workflow list --all`), so a PR shows no iOS check.

## Open questions / deferred
- Open Aikido Android fixes: #63 (backup config), #64 (exported components).
- Open dependency PRs: #55 (actions), #56 (Gradle).

## Pick up here
Review the Aikido Android security PRs (#63, #64) and get them ready for the owner to merge.

_Last updated: 2026-12-06_
