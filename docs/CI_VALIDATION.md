# CI validation and merge policy

## Required validation before merging

All application, WidgetCore, test, project-generation, dependency, entitlement, and app-resource changes must be made on a short-lived branch and submitted as a pull request to `main`.

Do not merge a pull request while its **Tests and iOS simulator demo** check is pending or failing. The check is complete only when every stage succeeds:

1. `swift test` — the complete WidgetCore test suite.
2. XcodeGen project generation.
3. Swift package dependency resolution.
4. Generated WidgetKit extension metadata validation, including the WidgetKit extension point.
5. Compilation of both the iOS app and WidgetKit extension for the iOS Simulator.
6. Packaged `.appex/Info.plist` validation to confirm the built extension retains its WidgetKit extension point.
7. iPhone Simulator UI smoke test.
8. UI screenshot export.
9. Upload of the `WidgetStudio-Simulator-Demo` artifact.

A passing Swift test suite alone is not sufficient. The simulator build and UI smoke test are separate validation stages because Swift package tests do not compile all SwiftUI app and WidgetKit target code or prove that the app launches in the simulator.

## Failure handling

- Read the failing job log and identify the first actionable compiler, test, metadata, or simulator failure.
- Fix the underlying source, project-generation, or test-fixture defect; do not rerun unchanged code as a substitute for a fix.
- Keep related fixes together in the same pull request.
- Wait for the complete workflow after each correction before merging.
- Do not dispatch duplicate workflows when a push or pull-request event has already started the same validation.
- Do not add a workflow concurrency group that can replace pending runs; preserve event-triggered validation runs.

## Workflow triggers

- Pull requests targeting `main` run the complete validation pipeline.
- Pushes to `main` run the pipeline as a post-merge safety check, limited to application, package, project, and workflow inputs.
- Documentation-only changes do not trigger a full simulator build.
- Manual dispatch remains available for an intentional diagnostic run.

## Enforcement limitation

The connected GitHub integration does not have permission to configure repository branch protection or required-check rules. Therefore, this policy is the operating merge gate for changes made through this workflow; GitHub-side enforcement still requires a repository administrator to mark the **Tests and iOS simulator demo** check as required on `main`.
