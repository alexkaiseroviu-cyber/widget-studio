# Widget Studio

Native iOS/iPadOS widget design studio built with SwiftUI, WidgetKit and a shared Swift package.

## Development

```sh
swift test
xcodegen generate --spec project.yml
```

## Current implementation

- Seven WidgetKit families: systemSmall, systemMedium, systemLarge, systemExtraLarge, accessoryInline, accessoryCircular and accessoryRectangular.
- Codable design documents, validation, templates and App Group publication.
- Native layer editor with move/resize, snapping, undo/redo, visibility and layer ordering.
- Text, shapes, symbols, progress, gauges, battery, clock/date, divider, chart and image elements.
- Photo import, image replacement, fill/fit modes and nine-position crop alignment.
- Supabase email authentication and owner-scoped design sync.
- Private Supabase Storage bucket and RLS-backed database migrations.

## Backend

The project targets the Supabase Free project in `us-east-1`. Never place a service-role key in the iOS client. Database ownership is enforced by RLS.

## Build status

Swift package tests and source syntax checks pass in the Linux development environment. An Apple SDK build, simulator validation, signing and TestFlight distribution still require the GitHub macOS build workflow and Apple signing configuration.
