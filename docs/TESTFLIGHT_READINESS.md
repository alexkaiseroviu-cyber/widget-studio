# WIDGET SYNTAX — TestFlight distribution readiness

## Current state

The native application remains the SwiftUI/WidgetKit project in this repository. The existing GitHub Actions workflow builds the app and widget extension for the iOS Simulator with code signing disabled. That is useful CI evidence, but it does not produce an installable device archive or a TestFlight upload.

A cloud macOS runner can perform the archive, export, and upload. A local Mac is not required for that workflow.

## Blocking prerequisites

The repository intentionally still uses development placeholder identifiers:

- App: `com.example.widgetstudio`
- Widget extension: `com.example.widgetstudio.widget`
- App Group: `group.com.example.widgetstudio`

Do not submit a distribution archive with these placeholders. Before enabling the release workflow:

1. The owner must have an active Apple Developer Program membership and App Store Connect access.
2. Choose and confirm unique production identifiers for the app, widget extension, and shared App Group. Do not guess a reverse-DNS identifier or assume a domain is owned.
3. Register the app identifier and its WidgetKit extension identifier in the Apple Developer account; enable the App Groups capability and register the selected App Group.
4. Create matching App Store distribution provisioning profiles for the app and widget extension.
5. Create an Apple Distribution certificate and export its private key as a password-protected P12.
6. Create an App Store Connect API key with the minimum role needed for TestFlight upload.
7. Add the signing materials and identifiers to GitHub Actions secrets/variables. Never commit certificates, provisioning profiles, API private keys, passwords, or signing credentials.

## Planned cloud release workflow

Once the prerequisites above are supplied, add a separate manually dispatched GitHub Actions workflow on a current macOS runner that:

1. Checks out the exact selected commit and verifies the checked-in `Package.resolved`.
2. Generates the Xcode project using the committed `project.yml`.
3. Installs the distribution certificate into an ephemeral CI keychain and installs both provisioning profiles.
4. Applies the confirmed production bundle IDs and App Group identifier consistently to the app target, widget extension target, and entitlements.
5. Archives the app and embedded WidgetKit extension for generic iOS devices.
6. Exports an App Store Connect distribution IPA using the matching profiles.
7. Verifies the archive contains the app and widget extension with the expected identifiers and entitlements.
8. Uploads the IPA to App Store Connect using the API key.
9. Retains the archive/export logs as restricted workflow artifacts and never prints secret values.

Keep this distribution workflow separate from the existing unsigned simulator build, UI smoke test, and CodeQL jobs. Do not weaken or replace those checks.

## Acceptance criteria

- The signed archive builds from a clean checkout on GitHub's macOS runner.
- App and widget extension have the confirmed production bundle IDs.
- Both targets carry the same registered App Group entitlement.
- Code signing and provisioning validation pass for both targets.
- App Store Connect accepts the upload and processes the build.
- The processed build appears in TestFlight and can be installed by an authorized tester.

## Not yet verified

No signed device archive, provisioning validation, App Store Connect upload, TestFlight processing, or physical-device installation has been completed. These must remain marked pending until the corresponding evidence exists.
