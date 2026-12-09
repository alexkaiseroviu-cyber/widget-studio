# WIDGET SYNTAX — Phase 1 stabilization and verification (2026-12-08)

## Scope

Stabilize the native iPhone editor and its automated verification without changing the product identity or replacing the SwiftUI/WidgetKit architecture.

## Feedback preferences interaction defect

- Failing test: `WidgetStudioSmokeTests.testFeedbackPreferencesExposeIndependentSoundAndHapticControls`.
- Observed failure: XCTest located the feedback preferences toolbar item but could not tap the toolbar `Menu`; attempts to scroll the navigation bar to the item failed.
- Fix: replaced the toolbar `Menu` with a standard toolbar `Button` that presents `FeedbackPreferencesSheet`. The sound and haptic settings remain independent `AppStorage` values. The accessibility identifiers remain stable, and the UI test was not weakened or skipped.
- The dedicated sheet and independent sound/haptic controls are retained. The expanded UI test now taps the actual trailing switch hit targets, asserts independent state changes, restores the original values, and verifies persistence after reopening the sheet.
- GitHub Actions run #331 on commit `1193c62916106b0d9ee38944732f3642c6d2c248` passed all jobs, including the complete simulator UI smoke suite and CodeQL security analysis. [Run #331](https://github.com/alexkaiseroviu-cyber/widget-studio/actions/runs/48191868792).

## Additional audit fixes

- Photo import now uses ImageIO thumbnail decoding with a 2048-pixel maximum before rasterizing to JPEG. This reduces peak decoded-image memory. The change is included in the successful run #331 build.
- Removed the tracked `tmp/nonexistent` placeholder file.
- Supabase Storage owner-folder policies previously compared the path segment case-sensitively against `auth.uid()::text`. The Swift client uses `UUID.uuidString`, while PostgreSQL formats UUID text in lowercase. Migration `004_case_insensitive_storage_owner_policy.sql` was applied to the existing Free-plan project; all four SELECT/INSERT/UPDATE/DELETE policies were re-read and verified. Migration version: `20261208220714`. Repository validation passed in run #331.

## Verification boundary

- GitHub Actions run #331 completed successfully: strict lint, package tests, dependency lockfile verification, Trivy HIGH/CRITICAL scan, iOS app and WidgetKit extension build, all five simulator UI tests, and CodeQL security analysis passed.

## Verification boundary

- Simulator verification is not physical-device verification. Real App Group sharing, Home Screen and Lock Screen rendering, WidgetKit refresh cadence, background execution, and hardware haptics still require device testing.
- Supabase policy definitions and migration history were verified against the connected project. An authenticated end-to-end asset upload/download/replacement/deletion test and multi-account isolation test remain outstanding.
- No App Store/TestFlight readiness claim is made. Development bundle identifiers and App Group identifiers remain placeholders pending the release-signing phase.
