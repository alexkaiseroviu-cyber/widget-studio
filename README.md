# Widget Studio

Native iOS/iPadOS custom widget builder. Shared design documents are declarative JSON so the SwiftUI editor and WidgetKit extension can render the same safe model.

## Core package

```sh
swift test
```

## Templates

The built-in catalog includes editable starters for all seven supported WidgetKit families. Templates instantiate as independent design documents with fresh IDs.

## Backend

`backend/migrations/001_initial_schema.sql` is a draft migration. Apply only after a Supabase project has been explicitly selected and verified. Never put Supabase service-role credentials in the iOS app; use a publishable key and enforce RLS.

## Monetization

Use StoreKit 2 directly for iOS subscriptions and lifetime purchases. Do not require a paid billing connector or third-party billing plugin for the first release.

## Supabase project

The Free-plan project is provisioned in `us-east-1`:

- Project ref: `kyndvdvefezprwdkhjsk`
- URL: `https://kyndvdvefezprwdkhjsk.supabase.co`
- iOS client uses the project's publishable key in `AppleApp/WidgetStudio/Backend/SupabaseConfiguration.swift`.
- Never place a Supabase secret/service-role key in the app or widget extension. All user-owned rows and objects are protected by RLS.
- Swift SDK is pinned to the stable `2.51.0` release line in `project.yml` (the v3 SDK is currently a public alpha).

The live database migrations are tracked in `backend/migrations/`. Migration `001_initial_schema` and the owner-index follow-up `002_index_asset_and_template_owners` have been applied to the hosted project.

## WidgetKit publication

The app and extension share `group.com.example.widgetstudio`. Saving or creating a design writes its validated Codable document to the App Group defaults store and requests a WidgetKit timeline reload. The extension renders the latest published document; add the Widget Studio widget to the Home Screen or Lock Screen after installing the app. The App Group identifier must remain identical in both targets and in the Apple Developer provisioning profiles.

## Cloud account and sync

Open the account icon in the design library to create an account or sign in with email/password, then run **Sync designs**. Sync is opt-in and manual in this milestone. Local-first editing continues without an account. The Supabase client uses only the publishable key; the database's authenticated RLS policies enforce ownership. Email confirmation settings are controlled by the Supabase Auth project configuration.

Cloud sync currently synchronizes design documents only. Image binary upload/download, remote deletion propagation, conflict-resolution UI, and automatic background sync remain future work.

## Automated iOS build

A GitHub Actions workflow is included at `.github/workflows/ios-build.yml`. It expects the repository root to contain `WidgetStudio-Development-Snapshot.zip`, extracts it, runs the Swift package tests, generates the Xcode project with XcodeGen, and builds the app plus WidgetKit extension for the iOS Simulator on a GitHub-hosted macOS runner. The workflow has not been executed yet because no GitHub remote repository is connected.
