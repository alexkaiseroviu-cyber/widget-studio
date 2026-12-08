# WIDGET SYNTAX — Phase 1 stabilization and verification (2026-12-08)

## Scope

Stabilize the native iPhone editor and its automated verification without changing the product identity or replacing the SwiftUI/WidgetKit architecture.

## Feedback preferences interaction defect

- Failing test: `WidgetStudioSmokeTests.testFeedbackPreferencesExposeIndependentSoundAndHapticControls`.
- Observed failure: XCTest located the feedback preferences toolbar item but could not tap the toolbar `Menu`; attempts to scroll the navigation bar to the item failed.
- Fix: replaced the toolbar `Menu` with a standard toolbar `Button` that presents `FeedbackPreferencesSheet`. The sound and haptic settings remain independent `AppStorage` values. The accessibility identifiers remain stable, and the UI test was not weakened or skipped.
- Run #325, attempt 2, on commit `28d2907`: iOS app and WidgetKit extension build passed; Swift package tests, strict SwiftLint, lockfile verification, and Trivy dependency scan passed; all five simulator UI tests passed with zero failures. The CodeQL job was still running at the time of this update.
- The feedback test has since been strengthened to change each switch independently, assert that the other setting does not change, restore the original values, and verify persistence after reopening the sheet. Run #326 on commit `6baa466` is validating that expanded test.

## Additional audit fixes

- Photo import now uses ImageIO thumbnail decoding with a 2048-pixel maximum before rasterizing to JPEG. This avoids forcing a full-resolution camera image into a bitmap during import and reduces peak decoded-image memory. Run #327 on commit `8d1b852` is queued for validation.
- Removed the tracked `tmp/nonexistent` placeholder file.
- Supabase Storage owner-folder policies previously compared the path segment case-sensitively against `auth.uid()::text`. The Swift client uses `UUID.uuidString`, while PostgreSQL formats UUID text in lowercase. Added migration `004_case_insensitive_storage_owner_policy.sql`, applied it to the existing Free-plan project, and re-read `pg_policies` to verify all four SELECT/INSERT/UPDATE/DELETE policies now compare normalized folder names. The migration is recorded as `20261208220714`. Runs #328 and #330 are queued for repository validation.

## Verification boundary

- Simulator verification is not physical-device verification. Real App Group sharing, Home Screen and Lock Screen rendering, WidgetKit refresh cadence, background execution, and hardware haptics still require device testing.
- Supabase policy definitions and migration history were verified against the connected project. An authenticated end-to-end asset upload/download/replacement/deletion test and multi-account isolation test remain outstanding.
- No App Store/TestFlight readiness claim is made. Development bundle identifiers and App Group identifiers remain placeholders pending the release-signing phase.
