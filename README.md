# Widget Syntax — iOS Widget Designer

Native SwiftUI iOS/iPadOS widget designer with a shared declarative design model for the editor and WidgetKit extension.

## Requirements

- Xcode 16 or later with the iOS 17 SDK (the CI currently uses a GitHub-hosted macOS 15 runner)
- Swift 6
- XcodeGen

An Apple Developer account, registered App IDs, App Groups, and provisioning profiles are required for physical-device signing and distribution—not for the unsigned iOS Simulator demo.

## Core package and tests

Run the core package tests from the repository root:

```sh
swift test
```

The test suite covers document encoding/decoding, legacy image settings, validation, template families and copies, asset-file safety, and the WidgetKit publication document contract.

## iOS project

Generate the Xcode project and build the app plus WidgetKit extension:

```sh
xcodegen generate --spec project.yml
xcodebuild -project WidgetStudio.xcodeproj -scheme WidgetStudio -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO build
```

The GitHub Actions workflow at `.github/workflows/ios-build.yml` runs package tests, project generation, dependency resolution, generated and packaged WidgetKit metadata checks, an iPhone Simulator UI smoke test, screenshot export, and demo artifact upload. The uploaded artifact is named `WidgetStudio-Simulator-Demo` and contains simulator build/demo evidence. It is not an installable iPhone/TestFlight package; a simulator app bundle must be run in an iOS Simulator on a Mac.

## WidgetKit publication

The app and extension share the App Group identifier `group.com.example.widgetstudio`. Saving a design writes its Codable document to the shared defaults store and requests a WidgetKit timeline reload. Add the Widget Syntax widget to the Home Screen or Lock Screen after installing the signed app.

The App Group identifier and bundle identifiers in `project.yml` and both entitlement files are development placeholders. Before device distribution, replace them with identifiers registered to the app owner's Apple Developer team, enable the same App Group for both App IDs, and configure matching provisioning profiles.

## Templates and editor

The built-in template catalog contains starter designs for all seven supported WidgetKit families. Templates instantiate as independent editable documents with fresh identifiers.

The editor supports local design persistence, layer editing, image import, image fit/fill alignment, and WidgetKit publication. The extension renders the supported design elements from the shared document.

On iPad with a hardware keyboard, the editor supports Command-Z to undo, Shift-Command-Z to redo, and Command-S to save.

## Supabase backend

The iOS client connects to the selected Supabase Free-plan project using its publishable key. Never embed a Supabase secret/service-role key in the app. Authenticated database and storage access is intended to be constrained by row-level security (RLS) and owner-scoped storage policies.

The live project's migrations are tracked in `backend/migrations/`. Cloud sync is opt-in and can be initiated manually; automatic synchronization is debounced and best-effort background refresh is registered with iOS. Sync includes design documents and associated image assets, durable deletion tombstones, and baseline-aware conflict detection with explicit device/cloud/keep-both resolution. iOS controls whether and when background refresh actually runs.

Email confirmation behavior is controlled by the Supabase Auth project settings. End-to-end signed-in device testing against the hosted Data API and Storage remains a release-validation task.

## Release limitations

A successful simulator build and UI smoke test do not establish that the app is ready for App Store release. Device signing, App Group entitlement provisioning, physical-device testing, widget refresh behavior, accessibility review, privacy disclosures, and TestFlight/App Store validation remain outstanding.

Monetization can be implemented with StoreKit 2 after the core editor and device experience are validated.
