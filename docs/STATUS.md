# Widget Studio — verified development status

## Workspace recovery disclosure
The previous chat's claimed development archive is not present in the current execution workspace or the user's searchable Library. This repository is a clean reconstruction baseline, not the source tree from the earlier claimed milestones. Features from those earlier milestone reports must not be treated as present or verified in this repository unless reimplemented here.

## Implemented in this repository
- Swift Package Manager core targeting iOS 17 / macOS 14.
- Codable widget design document with normalized element frames and family definitions.
- Element model for text, images, shapes, symbols, progress, gauges, battery, countdown, clock, date, divider and charts.
- Appearance model with solid/linear-gradient fills, typography, borders, shadows and opacity.
- Persistent group, asset-reference and saved-style data structures.
- JSON codec and validation for frame bounds, opacity, missing assets and group integrity.
- Native SwiftUI app shell: design library, new-design sheet, editor canvas, text/shape insertion, element selection, drag-to-move, text inspector and local UserDefaults persistence.
- WidgetKit extension shell with a static placeholder widget. It does not yet load saved design documents.
- XcodeGen project manifest.
- Supabase live backend provisioned on the Free plan with profiles, designs, assets, templates, RLS and private per-user asset storage.
- StoreKit 2 is the selected monetization path; no paid billing connector is required.

## Verified
- `swift test`: 5 core tests passed.
- `swiftc -frontend -parse` passed for core, app and widget-extension Swift source files.
- `project.yml` parsed as YAML.
- Git working tree clean after commit.

## Not verified / blocked
- Linux environment has Swift but no Xcode, iOS SDK, simulator or Apple signing identity. SwiftUI and WidgetKit files were syntax-parsed, not type-checked or built for iOS.
- XcodeGen is not installed; project generation has not run.
- Supabase project `widget-studio` (`kyndvdvefezprwdkhjsk`) is live in `us-east-1`, status `ACTIVE_HEALTHY`, on the organization Free plan. Creation quote was $0/month.
- Initial schema and owner-index migrations are applied and recorded in migration history.
- Live verification: 4/4 application tables have RLS enabled, 15 table policies exist, and the private `widget-assets` bucket has 4 owner-scoped policies.
- Security and health advisor checks returned no findings. Performance advisor reports only unused-index INFO notices because no workload has used the indexes yet.
- iOS project now references the stable Supabase Swift SDK 2.51.0 line and uses the project URL plus publishable key; no secret/service-role key is embedded.
- No remote GitHub repository or push exists.
- No TestFlight or App Store build exists.

## Milestone: built-in template catalog (2026-12-02)
- Added seven editable starter templates covering all seven WidgetKit families.
- Added template filtering by family and independent instantiation with regenerated document, element, group, and asset IDs.
- Added native SwiftUI template browser to the design library; selecting a template creates a normal editable project.
- Added tests for family coverage, independent copies, and template document validation.
- Verification in this Linux workspace: `swift test` passed 7 tests; `swiftc -frontend -parse` passed for core, app, and widget-extension source; `git diff --check` passed.
- Not verified: Xcode/iOS SDK compilation, simulator/device rendering, and live WidgetKit behavior.

## Milestone: live Supabase backend provisioned (2026-12-02)
- User explicitly authorized the selected organization and Free plan only.
- Created project `widget-studio` (`kyndvdvefezprwdkhjsk`) in `us-east-1`; project reached `ACTIVE_HEALTHY`.
- Applied `001_initial_widget_studio_schema` and `002_index_asset_and_template_owners`.
- Verified four application tables, RLS on every table, 15 public-table policies, private `widget-assets` bucket, and four Storage ownership policies.
- Security and health advisors returned no findings. Performance advisor returned informational unused-index notices only; no workload has exercised the indexes yet.
- Added the stable Supabase Swift SDK dependency and app-side client configuration using the publishable key. No service-role/secret key is present in client source.
- No paid upgrade, add-on, or paid connector was enabled.
- Remaining: finish app authentication and cloud repository integration, validate Data API access from the actual iOS client, implement profile bootstrap and cloud sync, and complete Apple-platform build/device QA.

## Milestone: WidgetKit shared-design publication (2026-12-02)
- Added a stable app-group publication contract in `WidgetCore` for encoded design documents.
- Added matching App Group entitlements to the iOS app and widget extension targets.
- The app now publishes newly created and edited designs to the shared container and requests a WidgetKit timeline reload.
- Replaced the static widget placeholder with a document-driven renderer that reads the latest published design and renders visible layers, solid/gradient backgrounds, text, shapes, symbols, progress, battery, clock/date, dividers, image placeholders and chart placeholders.
- Added support for the iPad `systemExtraLarge` family in the widget configuration.
- Added a round-trip test for the app/extension publication contract.
- Not verified: Apple-platform compilation, entitlement signing, simulator rendering, and physical-device WidgetKit refresh; this environment has no Xcode or iOS SDK. Image assets and live data sources are still not hydrated into widget rendering.

## Milestone: Supabase email authentication and design sync client (2026-12-02)
- Added an authenticated repository using the existing Supabase Swift SDK client and publishable key.
- Added email/password sign-up, sign-in and sign-out UI, plus a manual cloud-sync action.
- Added owner-scoped design upserts and remote fetches against the existing `designs` table; RLS remains the server-side ownership boundary.
- Sync compares local and remote `updatedAt` values before upserting, then merges the resulting cloud records into the local library. Local designs remain usable without an account.
- Not verified: iOS SDK type-check, live Auth email confirmation behavior, and end-to-end Data API operations from an installed iOS app. Those require Xcode/device or simulator and an actual account session.

## Milestone: layer-based editor foundations (2026-12-02)
- Reworked the native editor around a selectable layer stack with per-layer visibility controls and context actions for duplication, deletion, and z-order changes.
- Added direct canvas move and bottom-right resize handles, normalized 2.5% grid snapping, and boundary clamping to keep layers inside the widget canvas.
- Added an inspector for text content, font size, opacity, and normalized X/Y/width/height values.
- Added undo/redo history (bounded to 60 document snapshots), new symbol insertion, and gradient-aware canvas backgrounds and shape fills.
- Editor document changes now pass a refreshed `updatedAt` timestamp to the local/cloud save callback.
- Verification in this environment: `swift test` passed 8 tests; Swift frontend syntax parsing passed for app, backend, widget extension and core Swift files; `git diff --check` passed.
- Limitations: selection is single-layer; multi-select/group editing, true edge/center alignment guides, color-picker controls, image import/asset hydration, and Apple-platform type-check/device QA remain outstanding. SwiftUI code is syntax-parsed only because Xcode/iOS SDK is unavailable here.

## Milestone: image asset pipeline foundations (2026-12-02)
- Added a Foundation-only `AssetFileStore` that stores image bytes separately from design JSON, generates UUID-based filenames, validates supported image MIME types, enforces the 10 MB bucket limit, rejects path traversal filenames, and supports read/remove operations.
- Added core tests for asset round-trip, safe filenames, unsupported formats, empty payloads, oversized payloads, and removal.
- Added PhotosUI image selection to the editor. Imported photos are decoded and normalized to JPEG, compressed under the 10 MB asset limit, written into the App Group `WidgetAssets` directory, and inserted as selectable image layers.
- Updated the editor canvas and WidgetKit extension to render the stored image file rather than a generic image placeholder.
- Added authenticated Supabase Storage upload/download calls using owner-scoped paths (`<user UUID>/<asset filename>`), reusing the existing private `widget-assets` bucket and its RLS policies. Cloud sync uploads local asset bytes before saving design metadata and hydrates missing remote asset files into the shared App Group directory.
- Verification in this Linux environment: `swift test` passed 10 tests; `swiftc -frontend -parse` passed for all Swift source files.
- Not verified: Apple SDK type-check/build, Photos picker behavior, App Group container access, image rendering on WidgetKit, and Supabase Storage operations from a signed-in iOS app. This environment has no Xcode/iOS SDK. Image cropping controls and storage cleanup for assets no longer referenced by any design remain future work.

## Milestone: image crop controls and asset lifecycle (2026-12-03)
- Added backward-compatible per-image content mode (`fill/crop` or `fit/contain`) and nine-position crop alignment to the shared design document model.
- Added image inspector controls for fit mode and crop alignment; both the editor canvas and WidgetKit renderer now use the same persisted settings.
- Selecting a photo while an image layer is selected replaces that layer's asset without changing its frame or layer identity; otherwise a new image layer is created.
- Removing an image layer now removes its asset metadata only when no remaining layer references that asset. Binary files are retained so undo can restore a deleted image safely; physical garbage collection and remote object deletion remain future work.
- Added tests for crop-setting round trips and decoding older design documents that predate the new optional fields.
- Added a GitHub Actions macOS build workflow under `.github/workflows/ios-build.yml`, ready to run after the source archive and workflow are uploaded to a private GitHub repository.
- Verification in this Linux workspace: `swift test` passed 12 tests; Swift frontend syntax parsing passed for all Swift source files; project YAML parsed; `git diff --check` passed.
- GitHub check: the connected GitHub account currently exposes zero repositories. No remote has been created or pushed, and the Actions workflow has not run.
- Still not verified: Xcode/iOS SDK type-check/build, Photos picker behavior, image cropping appearance on device, App Group/widget execution, and live Supabase Storage operations.
