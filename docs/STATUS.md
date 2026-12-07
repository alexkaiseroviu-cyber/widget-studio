# WIDGET SYNTAX — development status

Last updated: 2026-12-06 (post-merge audit)

## Current verified snapshot

Product branding is **WIDGET SYNTAX**. Repository and Xcode target names remain `WidgetStudio` for compatibility.

- Main branch: `aec4a2727f19c52a663cc20d8ac9c0c99e80bd9f` (verified merge commit for PR #34; post-merge workflow run #294 passed all three jobs).
- PR #29 merged the CI isolation redesign; its three independent validation jobs passed.
- PR #30 was a duplicate implementation and was closed as superseded by PR #29.
- PR #31 is merged. It changes the WidgetKit timeline refresh policy from `.never` to a follow-up request after 15 minutes so date/clock snapshots are periodically regenerated. The system controls actual refresh timing and may defer requests.
- PR #34 is merged. It checks in the complete Xcode Swift dependency resolution (`Package.resolved`) and restores/verifies that lockfile in build, simulator UI-test, and CodeQL jobs.
- Post-merge workflow run #294 (`47720402257`) passed all three jobs on the PR #34 merge commit: lint/unit tests/iOS build, CodeQL analysis with the high/critical threshold, and iPhone simulator UI smoke test with diagnostics/evidence upload.
- Final PR #31 workflow run #285 passed all three jobs on head `a0f44e47514df0b3a623dcd2d7a02ba6f690db64`: strict SwiftLint, 58 Swift package tests, dependency scan, XcodeGen/project resolution, iOS app and WidgetKit extension build, iPhone simulator UI smoke test with screenshot/diagnostic export, and CodeQL analysis with the high/critical threshold gate.
- PR #28's responsive background inspector fix is merged. The simulator smoke test retains viewport containment and pinned-control assertions.

## Latest verified change

- Pull request: https://github.com/alexkaiseroviu-cyber/widget-studio/pull/31
- Final validation: https://github.com/alexkaiseroviu-cyber/widget-studio/actions/runs/47644931896
- Merge commit: `ce1db98fdf85b4a6241d60b2c38d2f85c226b600`
- The timeline request is a best-effort refresh hint, not a guarantee of a 15-minute visible update. Physical-device refresh cadence remains unverified.

## Current audit findings and release boundaries

- **Cloud ownership/integrity:** personal sync explicitly filters designs by the authenticated user; remote documents and asset metadata are validated before use. Supabase RLS remains the server-side authority.
- **Secrets:** the app embeds a Supabase publishable key, not a service-role key. Never place a service-role key in the client.
- **Dependency reproducibility:** the direct Supabase SDK version is pinned to 2.55.8. The complete Xcode Swift dependency graph is now committed in `Package.resolved`; CI restores it and fails if resolution changes it.
- **Backend runtime:** migrations and client-side ownership checks are present, but authenticated multi-user RLS, Storage lifecycle, deletion propagation, and conflict resolution still require signed-in integration tests against the hosted project.
- **Widget runtime:** simulator build and UI smoke tests pass. Real Home Screen/Lock Screen refresh cadence, App Group sharing, image rendering, and background refresh scheduling still require physical-device verification.
- **Distribution:** bundle IDs and App Group values remain development placeholders. Apple Developer signing, provisioning, TestFlight, privacy disclosures, accessibility, and App Store release review remain outstanding.
- **UI coverage:** current automated coverage includes 58 WidgetCore unit tests and one iPhone UI smoke test. iPad/split-view, Dynamic Type, VoiceOver on-device, image-import UX, undo/redo interaction, and signed-in cloud flows need broader coverage.

Do not label the product release-ready based only on simulator CI. Preserve all UI containment and security assertions; fix underlying defects rather than weakening gates.

## Historical implementation log

The sections below retain earlier implementation notes and CI history. Their dated run numbers and "active work" statements describe the state at the time they were written, not the current repository state.


## Repository and build pipeline

- Repository: `alexkaiseroviu-cyber/widget-studio` (public; visibility verified on 2026-12-03).
- iOS project is generated with XcodeGen on GitHub-hosted macOS runners.
- The GitHub Actions workflow runs Swift package tests, generates the Xcode project, resolves dependencies, validates generated and packaged WidgetKit metadata, builds the app and extension, launches the app in an iPhone Simulator UI smoke test, exports screenshots, and uploads the `WidgetStudio-Simulator-Demo` artifact.
- Latest post-merge verification: run #184 (commit `5083d5f3ac044bf720d3c0ae1cab24520ca0918b`) is in progress. Swift tests, project generation, dependency resolution, generated metadata validation, app/extension compilation, and packaged extension metadata validation have passed; the simulator UI smoke test and evidence upload are still pending. Do not mark this run successful until its final conclusion is `success`.
- Earlier hosted-runner allocation failures (runs #72–#83) were resolved after repository visibility was changed to public. Runs #155 and #156 confirm that GitHub-hosted macOS runner allocation and the full simulator pipeline are working.
- Run #39 passed Swift package tests, Xcode project generation, dependency resolution, and compilation of the iOS app plus WidgetKit extension; the simulator app artifact uploaded successfully.
- Run #40 passed Swift package tests, Xcode project generation, dependency resolution, iOS app and WidgetKit extension compilation, and simulator app artifact upload. The gradient editor, gradient persistence test, shadow editor, shadow WidgetKit rendering, shadow persistence test, saved appearance preset UI, and explicit `WidgetCore.FillStyle` qualification are included in the verified build.
- A core codec round-trip test for saved appearance presets is committed in `de8e7517fd98927580dfe74b74f3bfecf4e3a9a0`; CI run #41 passed.
- Battery telemetry and WidgetKit rendering passed CI runs #42–#45, including Swift package tests, iOS app/widget compilation, and simulator artifact upload.
- Chart data model, parser, editor controls, Swift Charts editor preview, and WidgetKit line/bar rendering all passed CI runs #45–#50. Each workflow completed successfully, including app and widget compilation and simulator artifact upload. Run #50 additionally passed malformed/non-finite input handling and chart document-persistence regression tests.

## Current CI run-retention policy

- The workflow intentionally has no concurrency group. GitHub concurrency permits only one running and one pending run per group; additional commits can replace the pending run even when cancellation of the running job is disabled.
- Do not restore workflow-level concurrency or manually dispatch duplicate runs. Let push and pull-request events start their own validation.
- The required check is named `Tests and iOS simulator demo`; the workflow includes generated/packaged extension metadata checks, simulator UI smoke testing, screenshot export, and demo artifact upload.

## Implemented

- Root-cause fix: the simulator compiler repeatedly timed out type-checking the composite SwiftUI layer-row `HStack` in `WidgetEditorView.swift` (runs #150, #153, and #154). The row is now split into a dedicated `WidgetLayerRowVisual` view with separately typed icon, title, visibility control, and selection outline. This addresses the recurring expression rather than retrying the same build. A follow-up correction changes the layer-count and accessibility labels to use live Swift interpolation.

### Undo and redo history
- A template-clone regression test initially contained doubled Swift key-path escape characters; CI run #89 exposed the compile errors. Corrected all ten malformed key paths in commit `ea3e1ac`; the correction is queued for CI verification in run #95.
- Extracted editor history into the `WidgetCore.DesignHistory` value type so history behavior can be unit-tested independently of SwiftUI.
- History snapshots are value-semantic document copies; duplicate checkpoints are ignored, new edits after undo clear the redo branch, and both stacks are bounded by a configurable limit (default 60, minimum 1).
- Updated the editor toolbar and undo/redo handlers to use `DesignHistory`, retaining selection cleanup when restoring a document.
- Added regression tests for undo/redo round trips, branching after undo, duplicate checkpoints, history limits, snapshot isolation, and invalid limits. CI verification pending.

### Core document model
- Design validation now also checks document background fills and saved appearance presets. Added regression tests for invalid background colors and invalid saved-style values. Commits `1236003` and `4491257`. These changes were included in successful simulator build #84.
- Expanded design validation to reject malformed appearance values: invalid six-digit hex colors, negative/non-finite border and shadow dimensions, non-positive/non-finite font sizes, and malformed or unsorted gradient stops. Added duplicate asset-ID detection. Regression tests cover invalid styles, malformed gradients, and duplicate asset identifiers. Included in successful simulator build #84.
- Codable widget design documents with normalized element frames.
- Seven WidgetKit families: systemSmall, systemMedium, systemLarge, systemExtraLarge, accessoryInline, accessoryCircular, and accessoryRectangular.
- Elements: text, image, shape, symbol, progress, gauge, battery, countdown, clock, date, divider, and chart.
- Appearance model: solid and linear-gradient fills, foreground and border colors, border width, corner radius, opacity, shadows, typography, and font design.
- Persistent groups, asset references, and saved-style data structures.
- JSON codec and design validation.
- Added opt-in validated JSON import/export APIs: `decodeValidated` rejects decoded documents with schema or integrity issues, and `encodeValidated` prevents exporting invalid documents while preserving the permissive legacy `decode`/`encode` APIs for existing stored data. Regression tests cover valid round-trip, invalid import, and invalid export. Swift package tests and full iOS simulator build/artifact stages passed in CI runs #85–#87.
- Added built-in template integrity reporting (`TemplateCatalog.validationIssues`) and regression coverage asserting all seven templates validate, and cloned designs receive independent document/element IDs while preserving family and element structure. Verified in successful CI run #88.
- Progress parsing supports normalized fractions and percentage values with clamping.
- Countdown date parsing and ISO-8601 serialization.

### Native iOS editor
- SwiftUI app shell, design library, template browser, new-design flow, and local UserDefaults persistence.
- Seven built-in editable starter templates, covering all supported WidgetKit families.
- Layer list with selection, visibility, duplication, deletion, and z-order changes.
- Canvas drag/move and resize gestures, 2.5% snapping, and frame boundary clamping.
- Undo/redo history bounded to 60 document snapshots.
- Add text, shapes, symbols, progress indicators, gauges, charts, countdowns, and images.
- Chart inspector supports line/bar selection and up to 24 comma-separated numeric points; chart preview renders with Swift Charts.
- Inspector controls for text content, font size, opacity, normalized frame values, image fit/crop mode, and nine-position image alignment.
- Color controls for canvas background and selected element foreground/fill.
- Inspector controls include text font weight/typeface, shape corner radius and border width/color, canvas and shape solid/gradient fills with adjustable stops/angle, and element shadow color/blur/offsets.
- Saved appearance presets can be saved from the selected layer and applied to another selected layer in the same design; UI implementation is verified in CI run #40, and codec round-trip coverage passed in CI run #41.
- Photo import normalizes images to JPEG and compresses them below the 10 MB asset limit.
- Replacing a selected image preserves its layer identity and frame.

### Local asset lifecycle
- Added a conservative local asset garbage collector for the shared App Group `WidgetAssets` directory.
- The collector builds its reference set from every successfully decoded persisted design and the document currently published to WidgetKit. If the persisted design cache or published document cannot be decoded, cleanup aborts.
- Only direct-child regular files with UUID-based names and supported image extensions (`jpg`, `png`, `heic`, `webp`) are eligible. Hidden files, directories, symlinks, unsafe names, and unrelated files are ignored.
- Referenced files are always retained. Unreferenced files must be older than seven days before selection.
- Cleanup is suspended while the editor is active, protecting in-memory undo/redo snapshots and image imports. It runs after a successful library load/save and when the editor closes.
- The selection policy has unit tests authored for referenced files, recent orphans, old orphans, unsafe/unmanaged filenames, and fail-closed reference handling; those tests passed in the completed simulator CI pipeline.
- File deletion is constrained to the resolved asset directory; enumeration or deletion errors stop the cleanup pass. This is a best-effort local storage optimization, not a required part of saving or cloud sync.
- Cleanup now also protects all three persisted documents in unresolved sync conflicts (baseline, local, and remote), as well as saved designs and the currently published WidgetKit document. Shared App Group behavior and real device file cleanup remain untested because signing/device setup is deferred.

### WidgetKit extension
- Document-driven rendering from the App Group shared container.
- Battery elements render the last-known device battery percentage shared by the app, with a clear prompt when no reading is available.
- Supports all seven WidgetKit families.
- Renders visible text, shapes, symbols, progress, gauges, line/bar charts, countdowns, clock/date, dividers, and imported image assets.
- Supports solid/gradient backgrounds, shape fills, text typography, element shadows, image fit/crop mode, and crop alignment.
- Countdown uses WidgetKit-compatible timer text for live display.

### Backend
- Supabase Free project: `widget-studio`, project ref `kyndvdvefezprwdkhjsk`, region `us-east-1`.
- Schema includes profiles, designs, assets, and templates.
- Row Level Security is enabled; owner-scoped policies protect application rows and private image storage.
- iOS client uses Supabase Swift SDK and a publishable key; no service-role key is embedded in source.
- Email/password authentication, manual sync, debounced automatic sync, and best-effort `BGAppRefreshTask` scheduling are implemented; actual background execution remains controlled by iOS.
- Cloud sync uploads/hydrates image assets, records owner-scoped metadata in `public.assets`, and merges design records using update timestamps.
- A synchronized deletion tombstone is persisted before its cloud design row is deleted; the tombstone remains to prevent another device from restoring the deleted design.
- After a successful merge, cloud asset garbage collection compares metadata paths against asset filenames referenced by local and remote designs. It removes only owner-prefixed, safe filenames older than seven days and absent from the reference set. Object bytes are deleted through the Supabase Storage API, then the metadata row is deleted. The grace period protects uploads while another device is still saving its design.
- Durable deletion tombstones are stored locally and synchronized through the owner-scoped `design_deletions` table; tombstones suppress stale design copies during merge.
- Baseline-aware cloud conflict detection compares local and remote document content against each device's last successfully synchronized snapshot, excluding `updatedAt` metadata.
- Concurrent divergent edits are retained as conflict records rather than silently overwritten. The library exposes explicit actions to keep this device's version, keep the cloud version, or preserve both under a new design ID.
- Sync baselines and unresolved conflict snapshots persist locally across app launches. Legacy installations without a baseline use the previous timestamp-based first-sync behavior and establish a baseline after synchronization.
- Migration `003_design_deletion_tombstones.sql` is applied to the Supabase project. The table, three owner-scoped RLS policies, and authenticated SELECT/INSERT/UPDATE grants were verified directly; Supabase security advisors returned no lints for this change.
- Deletion propagation implementation passed simulator CI runs #53 and #54, including app and widget compilation and simulator artifact upload.
- Conflict-decision unit tests cover local-only changes, remote-only changes, divergent concurrent edits, identical concurrent edits, unchanged documents, and first-sync fallback. GitHub Actions run #58 passed all tests and compiled the iOS app and WidgetKit extension; the simulator artifact uploaded successfully.
- WidgetKit publication now validates the design document before writing it to the shared app-group defaults; the widget extension validates again when decoding. Invalid or structurally inconsistent documents are rejected rather than published/rendered. Valid round-trip and invalid encode/decode regression tests were added.
- The library now reports WidgetKit publication state, including successful publication, rejected invalid documents (while preserving the previous published widget), unavailable app-group storage, and the no-design-published state after deleting the final design.
- Editor preview parity pass: battery layers now use the same last-published battery snapshot and level-specific SF Symbol as WidgetKit; text line limits/scaling, clock typography, date styling, divider thickness, and linear-progress tint were aligned. Widget-side gradients now preserve authored stop locations instead of redistributing colors evenly, matching the editor's positioned gradient stops.
- Undo/redo uses a bounded, value-semantic history (60 snapshots by default). Continuous canvas drags create one checkpoint at gesture start; inspector slider interactions and text-entry fields for layer content, progress values, and chart values now use grouped history transactions so a complete drag or editing session is one undo step instead of many intermediate snapshots. Grouping and undo-boundary regression tests are included.
- Template validation/cloning, validated JSON import/export, and grouped undo history passed GitHub Actions runs #95 and #96. Both runs completed every stage successfully, including Swift tests, Xcode project generation, package resolution, iOS app and WidgetKit extension compilation, and simulator artifact upload.
- End-to-end authentication, Data API, and Storage operations from an actual signed-in iOS runtime remain unverified.

## Apple signing and distribution — deliberately deferred

The project currently retains placeholder Apple identifiers, including `com.example.widgetstudio` and the example App Group. The user has chosen to defer paid Apple Developer Program enrollment until funding is available.

Therefore:
- Do not configure distribution signing, provisioning profiles, registered App IDs, or TestFlight yet.
- Continue using GitHub-hosted macOS runners and iOS Simulator builds.
- The uploaded simulator `.app` is not installable on a physical iPhone and is not a TestFlight package.
- When the user is ready to fund enrollment, replace placeholder identifiers with identifiers registered to their Apple Developer team and configure signing secrets securely in GitHub.

## Responsive element-boundary behavior

- Both the in-app editor and WidgetKit renderer now clip each element's rendered content to its own normalized layout frame. This prevents long text, oversized symbols, and image content from bleeding into neighboring elements while preserving shadows outside the clipped content bounds.
- The editor's unfilled-shape fallback now uses the same default foreground color as the published widget renderer, removing a preview-versus-widget color discrepancy.
- Image fill/fit and nine-position alignment are already mapped identically in the editor and widget extension; the new per-element clipping makes their bounds consistent as well.
- Device-specific WidgetKit dimensions still vary. Family preview aspect ratios remain estimates; verify actual visual output on devices once installation is available.

## Shared widget-family preview metrics

- `WidgetFamily` in WidgetCore now owns the editor preview aspect ratio, corner radius, and display label for all seven supported families.
- The editor reads these shared metrics rather than maintaining a second family mapping.
- The WidgetKit renderer reads the shared family corner-radius values, keeping its clipping behavior aligned with the editor preview.
- A core regression test asserts complete family coverage and the expected values for each family. Actual rendered dimensions remain device-dependent; preview aspect ratios are approximations, not claims about fixed system widget pixel sizes.

## Widget-family preview selection

- The editor now exposes all seven supported WidgetKit families in a live preview selector: Small, Medium, Large, Extra Large, Lock Screen Inline, Circular, and Rectangular.
- Changing the preview family updates the design document, participates in undo history, and persists through the existing save callback.
- The editor canvas corner radius now follows the same family-specific values as the WidgetKit renderer, reducing a visible preview mismatch.
- The selector and preview integration are simulator-build verified in successful run #156.


## Image corner-radius parity

- The image element's configured corner radius is now applied to both imported image content and the missing-image placeholder in the editor preview and WidgetKit renderer.
- The change uses the same SwiftUI rounded-rectangle clipping policy in both render paths.
- Simulator CI is required to verify compilation; actual on-device visual verification remains outstanding.

## Shared responsive text sizing and image fallback parity

- `ElementStyle.resolvedFontSize` centralizes the supported 8–48 point text-size bounds in WidgetCore; both the editor preview and WidgetKit renderer use the same value.
- A core regression test covers in-range values and both clamp boundaries.
- The missing-image placeholder now uses the same 8-point inset in the editor preview and WidgetKit renderer.
- These changes are simulator-build verified in successful run #156; visual behavior on physical devices remains unverified.

## Known limitations and remaining validation

- Physical iPhone/iPad installation and WidgetKit refresh behavior have not been tested.
- App Group entitlements use placeholder identifiers until Apple Developer setup is funded.
- Battery telemetry is implemented and simulator-build verified as a last-known snapshot: the iOS app enables UIDevice battery monitoring, writes the reading to App Group defaults, and requests WidgetKit timeline reloads when the app is active or battery notifications arrive. The widget renders the stored percentage; it does not poll continuously in the background. Physical-device refresh behavior remains untested.
- Chart data model, parsing, editor controls, editor preview, and WidgetKit line/bar rendering are implemented and simulator-build verified in CI runs #46–#49. Additional malformed-input, non-finite input, and document-persistence regression tests passed in CI run #50. Physical-device visual QA remains outstanding.
- Supabase end-to-end runtime behavior requires signed-in simulator/device validation.
- Cloud deletion propagation is implemented and simulator-build verified; live multi-device deletion behavior still requires signed-in runtime testing.
- Conflict detection and manual conflict-resolution UI are implemented and simulator-build verified. Live conflict resolution across signed-in devices remains untested.
- Automatic cloud sync is debounced after local create/edit/delete operations and when the app becomes active; overlapping requests are queued for a follow-up sync. The library exposes sync status and a retry action for failed syncs.
- Best-effort iOS background refresh is registered with `BGTaskScheduler` using `BGAppRefreshTask`, the permitted task identifier, and the `fetch` background mode. Refresh requests ask for an earliest start 15 minutes later, but iOS controls actual scheduling and may defer or omit execution. The task checks authentication, re-schedules after completion, and responds to task expiration with cancellation checkpoints. Device-level scheduling and live background network behavior remain untested.
- Cloud asset cleanup is implemented and simulator-build verified, but has not yet been exercised with a signed-in runtime containing actual objects. The live `widget-assets` bucket and `public.assets` table were both empty at implementation time, so no user files were deleted during development.
- Accessibility, localization, performance, privacy review, and full release QA remain outstanding.

## Development rule

Only mark a feature as verified after the relevant CI build or runtime test has completed successfully. Keep simulator build status separate from device signing and distribution status.


- The editor now exposes all seven supported WidgetKit families in a live preview selector: Small, Medium, Large, Extra Large, Lock Screen Inline, Circular, and Rectangular.
- Changing the preview family updates the design document, participates in undo history, and persists through the existing save callback.
- The editor canvas corner radius now follows the same family-specific values as the WidgetKit renderer, reducing a visible preview mismatch.
- The selector and preview integration are simulator-build verified in successful run #156.

## Known limitations and remaining validation

- Physical iPhone/iPad installation and WidgetKit refresh behavior have not been tested.
- App Group entitlements use placeholder identifiers until Apple Developer setup is funded.
- Battery telemetry is implemented and simulator-build verified as a last-known snapshot: the iOS app enables UIDevice battery monitoring, writes the reading to App Group defaults, and requests WidgetKit timeline reloads when the app is active or battery notifications arrive. The widget renders the stored percentage; it does not poll continuously in the background. Physical-device refresh behavior remains untested.
- Chart data model, parsing, editor controls, editor preview, and WidgetKit line/bar rendering are implemented and simulator-build verified in CI runs #46–#49. Additional malformed-input, non-finite input, and document-persistence regression tests passed in CI run #50. Physical-device visual QA remains outstanding.
- Supabase end-to-end runtime behavior requires signed-in simulator/device validation.
- Cloud deletion propagation is implemented and simulator-build verified; live multi-device deletion behavior still requires signed-in runtime testing.
- Conflict detection and manual conflict-resolution UI are implemented and simulator-build verified. Live conflict resolution across signed-in devices remains untested.
- Automatic cloud sync is debounced after local create/edit/delete operations and when the app becomes active; overlapping requests are queued for a follow-up sync. The library exposes sync status and a retry action for failed syncs.
- Best-effort iOS background refresh is registered with `BGTaskScheduler` using `BGAppRefreshTask`, the permitted task identifier, and the `fetch` background mode. Refresh requests ask for an earliest start 15 minutes later, but iOS controls actual scheduling and may defer or omit execution. The task checks authentication, re-schedules after completion, and responds to task expiration with cancellation checkpoints. Device-level scheduling and live background network behavior remain untested.
- Cloud asset cleanup is implemented and simulator-build verified, but has not yet been exercised with a signed-in runtime containing actual objects. The live `widget-assets` bucket and `public.assets` table were both empty at implementation time, so no user files were deleted during development.
- Accessibility, localization, performance, privacy review, and full release QA remain outstanding.

## Development rule

Only mark a feature as verified after the relevant CI build or runtime test has completed successfully. Keep simulator build status separate from device signing and distribution status.


- `WidgetFamily` in WidgetCore now owns the editor preview aspect ratio, corner radius, and display label for all seven supported families.
- The editor reads these shared metrics rather than maintaining a second family mapping.
- The WidgetKit renderer reads the shared family corner-radius values, keeping its clipping behavior aligned with the editor preview.
- A core regression test asserts complete family coverage and the expected values for each family. Actual rendered dimensions remain device-dependent; preview aspect ratios are approximations, not claims about fixed system widget pixel sizes.

## Widget-family preview selection

- The editor now exposes all seven supported WidgetKit families in a live preview selector: Small, Medium, Large, Extra Large, Lock Screen Inline, Circular, and Rectangular.
- Changing the preview family updates the design document, participates in undo history, and persists through the existing save callback.
- The editor canvas corner radius now follows the same family-specific values as the WidgetKit renderer, reducing a visible preview mismatch.
- The new selector and visual parity change require the current GitHub Actions simulator build to complete before they can be marked build-verified.


## Known limitations and remaining validation

- Physical iPhone/iPad installation and WidgetKit refresh behavior have not been tested.
- App Group entitlements use placeholder identifiers until Apple Developer setup is funded.
- Battery telemetry is implemented and simulator-build verified as a last-known snapshot: the iOS app enables UIDevice battery monitoring, writes the reading to App Group defaults, and requests WidgetKit timeline reloads when the app is active or battery notifications arrive. The widget renders the stored percentage; it does not poll continuously in the background. Physical-device refresh behavior remains untested.
- Chart data model, parsing, editor controls, editor preview, and WidgetKit line/bar rendering are implemented and simulator-build verified in CI runs #46–#49. Additional malformed-input, non-finite input, and document-persistence regression tests passed in CI run #50. Physical-device visual QA remains outstanding.
- Supabase end-to-end runtime behavior requires signed-in simulator/device validation.
- Cloud deletion propagation is implemented and simulator-build verified; live multi-device deletion behavior still requires signed-in runtime testing.
- Conflict detection and manual conflict-resolution UI are implemented and simulator-build verified. Live conflict resolution across signed-in devices remains untested.
- Automatic cloud sync is debounced after local create/edit/delete operations and when the app becomes active; overlapping requests are queued for a follow-up sync. The library exposes sync status and a retry action for failed syncs.
- Best-effort iOS background refresh is registered with `BGTaskScheduler` using `BGAppRefreshTask`, the permitted task identifier, and the `fetch` background mode. Refresh requests ask for an earliest start 15 minutes later, but iOS controls actual scheduling and may defer or omit execution. The task checks authentication, re-schedules after completion, and responds to task expiration with cancellation checkpoints. Device-level scheduling and live background network behavior remain untested.
- Cloud asset cleanup is implemented and simulator-build verified, but has not yet been exercised with a signed-in runtime containing actual objects. The live `widget-assets` bucket and `public.assets` table were both empty at implementation time, so no user files were deleted during development.
- Accessibility, localization, performance, privacy review, and full release QA remain outstanding.

## Development rule

Only mark a feature as verified after the relevant CI build or runtime test has completed successfully. Keep simulator build status separate from device signing and distribution status.


- The editor now exposes all seven supported WidgetKit families in a live preview selector: Small, Medium, Large, Extra Large, Lock Screen Inline, Circular, and Rectangular.
- Changing the preview family updates the design document, participates in undo history, and persists through the existing save callback.
- The editor canvas corner radius now follows the same family-specific values as the WidgetKit renderer, reducing a visible preview mismatch.
- The new selector and visual parity change require the current GitHub Actions simulator build to complete before they can be marked build-verified.

## Known limitations and remaining validation

- Physical iPhone/iPad installation and WidgetKit refresh behavior have not been tested.
- App Group entitlements use placeholder identifiers until Apple Developer setup is funded.
- Battery telemetry is implemented and simulator-build verified as a last-known snapshot: the iOS app enables UIDevice battery monitoring, writes the reading to App Group defaults, and requests WidgetKit timeline reloads when the app is active or battery notifications arrive. The widget renders the stored percentage; it does not poll continuously in the background. Physical-device refresh behavior remains untested.
- Chart data model, parsing, editor controls, editor preview, and WidgetKit line/bar rendering are implemented and simulator-build verified in CI runs #46–#49. Additional malformed-input, non-finite input, and document-persistence regression tests passed in CI run #50. Physical-device visual QA remains outstanding.
- Supabase end-to-end runtime behavior requires signed-in simulator/device validation.
- Cloud deletion propagation is implemented and simulator-build verified; live multi-device deletion behavior still requires signed-in runtime testing.
- Conflict detection and manual conflict-resolution UI are implemented and simulator-build verified. Live conflict resolution across signed-in devices remains untested.
- Automatic cloud sync is debounced after local create/edit/delete operations and when the app becomes active; overlapping requests are queued for a follow-up sync. The library exposes sync status and a retry action for failed syncs.
- Best-effort iOS background refresh is registered with `BGTaskScheduler` using `BGAppRefreshTask`, the permitted task identifier, and the `fetch` background mode. Refresh requests ask for an earliest start 15 minutes later, but iOS controls actual scheduling and may defer or omit execution. The task checks authentication, re-schedules after completion, and responds to task expiration with cancellation checkpoints. Device-level scheduling and live background network behavior remain untested.
- Cloud asset cleanup is implemented and simulator-build verified, but has not yet been exercised with a signed-in runtime containing actual objects. The live `widget-assets` bucket and `public.assets` table were both empty at implementation time, so no user files were deleted during development.
- Accessibility, localization, performance, privacy review, and full release QA remain outstanding.

## Development rule

Only mark a feature as verified after the relevant CI build or runtime test has completed successfully. Keep simulator build status separate from device signing and distribution status.

## Image asset import and integrity hardening

- Photo import now normalizes image orientation and downsamples source images to a maximum 2048-pixel edge before JPEG compression, reducing memory pressure and avoiding false rejections of high-resolution camera photos that remain oversized after quality-only compression.
- Asset references are now validated against the managed UUID filename format, supported extension/MIME-type pairing, and the 10 MB byte-count limit before the app or WidgetKit extension loads an image.
- Asset store read, URL, and remove operations reject malformed asset metadata instead of trusting a path-safe filename alone.
- Regression tests cover valid and malformed metadata plus import/read/remove file lifecycle.
- The editor and WidgetKit renderer continue to use the same image fill/fit and nine-position alignment settings. This hardening is simulator-build verified in successful run #156; physical-device rendering and memory behavior remain untested.


## VoiceOver layer management

- The canvas exposes VoiceOver custom actions to select, move, and resize an element without dragging.
- The layer list now exposes VoiceOver custom actions to move a layer forward/backward, duplicate it, or delete it, alongside the existing context-menu commands.
- These controls use the same editor operations and undo checkpoints as their touch/context-menu equivalents. Simulator build verification passed in successful run #156; physical VoiceOver testing remains outstanding.


## Layer-row compiler refactor

- Split layer-row rendering, selection styling, VoiceOver actions, and context-menu actions into smaller SwiftUI view expressions to avoid the Xcode compiler type-check timeout in the iOS simulator build.
- Preserved layer selection, visibility, move-forward/backward, duplicate, delete, and undo-compatible editor operations.
- Simulator build verification passed in successful run #155.


## Hardware-keyboard editing shortcuts

- The editor toolbar exposes Command-Z for undo, Shift-Command-Z for redo, and Command-S for save when an iPad hardware keyboard is connected.
- Shortcuts invoke the same bounded history and save operations as the on-screen controls. Hardware-keyboard behavior still requires physical-device verification.


## CI action runtime maintenance

- Updated `actions/checkout` and `actions/upload-artifact` from major version 4 to major version 7. The v7 releases run on Node.js 24, removing the Node.js 20 deprecation warning observed in run #156.
- The upgrade was verified end to end in successful run #157.


## Background sync result and asset-reference safety

- Background refresh now receives an explicit Boolean result from the sync operation. Missing authentication, an already-running sync, cancellation, and network/processing errors are not reported to iOS as successful refreshes; only a completed sync returns success.
- Asset references must have a managed UUID filename whose UUID matches the reference ID, a supported extension/MIME-type pairing, and a valid declared byte count.
- Local asset removal now applies the same strict validation as reads and URL resolution. Cloud upload/download validate metadata and payload sizes before constructing storage paths or accepting bytes. Cloud garbage collection only deletes owner-scoped records whose stored metadata matches a valid managed asset reference.
- Added regression coverage ensuring malformed references cannot delete unrelated files or a valid asset through a mismatched ID or invalid byte-count metadata.
- Simulator CI verification passed in successful run #159; signed-in cloud behavior and iOS background scheduling still require device/runtime testing.


## Canvas background inspector visibility hardening

- Root cause confirmed in GitHub Actions run #233: the Solid and Gradient controls were inside the vertical editor ScrollView. The smoke test found Gradient hittable but outside the app's visible frame, failing the required screen-containment assertion.
- The editor toolbar and global canvas background inspector are now outside the vertical ScrollView and pinned above the scrolling canvas, layers, and inspector workspace.
- The UI smoke test retains existence, hittability, and app-frame containment assertions for the heading, Solid, and Gradient controls. Only the obsolete requirement that pinned controls be inside the scroll-view frame is removed.
- This change is pending CI validation; do not mark the issue resolved until the full workflow and screenshot review pass.
