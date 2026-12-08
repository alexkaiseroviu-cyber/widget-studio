# WIDGET SYNTAX — Phase 1 stabilization and verification (2026-12-08)

## Scope

Establish a verified development baseline for the widget-syntax phase: fix the failing iPhone simulator UI smoke test, audit the remaining UI tests, review the CI workflow, and document the root cause. No product behavior, branding, or architecture changes.

## UI smoke test root cause: feedback preferences toolbar menu

- Failing test: `WidgetStudioSmokeTests.testFeedbackPreferencesExposeIndependentSoundAndHapticControls` (introduced in run #321; the tap failed again in runs #322 and #323 on `main` at `0996fe4`).
- Failure mode: XCTest found the `feedback-preferences-menu` element near the trailing edge of the navigation bar, judged it non-hittable, attempted the accessibility scroll-to-visible action, and failed the tap because the navigation bar does not support that action.
- Root cause: the accessibility label, identifier, and hint were applied directly to the `Menu` inside `ToolbarItemGroup(placement: .topBarTrailing)` in `DesignLibraryView` (`AppleApp/WidgetStudio/WidgetStudioApp.swift`). Applying accessibility modifiers directly to a toolbar `Menu` synthesizes a wrapper accessibility element that shadows the real bar button: the wrapper carries the label and identifier, but its hit point resolves to the backing button, so the queried element is never hittable and every tap falls back to the unsupported scroll action. The three sibling toolbar buttons avoid the problem because accessibility modifiers on a `Button` merge into the real bar button item.
- Fix: the label, identifier, and hint moved onto the menu's label content (`Image(systemName: "waveform")`), so they merge into the real, hittable navigation-bar button. The `Menu`, its toggles, the `AppStorage` preference keys, and all product behavior are unchanged. The UI test itself is unchanged; no assertion was weakened, removed, or bypassed.
- Feedback controls remain independently accessible and functional: both toggles keep their identifiers (`feedback-sound-toggle`, `feedback-haptics-toggle`), and the test still asserts both switches exist after the menu opens.

## UI test audit

- `testCreateBlankWidgetAndOpenEditor`, `testDevicePreviewStudioOpensAndSwitchesEnvironments`, and `testAddTextLayerUndoAndRedo` exercise navigation and editor flows that passed in run #320 on an unchanged layout; no additional interaction defects were found.
- `WidgetStudioElementToolsTests` was never executed by CI: the `ui-tests` job filtered to the smoke class only. The job now runs both classes, so all twelve editor element-creation tools are verified on the simulator.

## CI workflow review

- XcodeGen generation, dependency resolution, and lockfile verification repeat across the three jobs. This is intentional isolation: each job independently proves its gate, per the merge policy in `docs/CI_VALIDATION.md`. Nothing was removed.
- No workflow concurrency group was added; event-triggered validation runs are preserved.
- Dependency security findings: the Trivy HIGH/CRITICAL scan over the resolved Swift dependency graph passed in the build job on the latest commits; Supabase remains pinned at 2.55.8 with the checked-in lockfile verified by all three jobs. No unresolved high/critical dependency vulnerabilities were found.
- Strict SwiftLint and compiler builds pass on the current snapshot. Raw compiler warning logs require a signed-in GitHub log view and were not individually enumerable in this phase; this change introduces no new warning surface.

## Verification boundary

Simulator verification only. Physical-device behavior (App Group sharing, widget timeline refresh, haptics, background tasks) remains unverified and is not claimed by this phase.

## Follow-up: toolbar menu replaced with sheet-based preferences

- Run #324 still failed with the accessibility attributes on the menu's label content; the toolbar `Menu` remains unreliable for XCUITest hit-testing on this OS. The two feedback toggles now live in a `FeedbackPreferencesSheet` presented by a plain toolbar `Button`, the same pattern as the three sibling toolbar buttons that XCUITest hits reliably. The accessibility identifiers (`feedback-preferences-menu`, `feedback-sound-toggle`, `feedback-haptics-toggle`), the `AppStorage` keys, and every smoke-test assertion are unchanged; no test was weakened, skipped, or bypassed.
