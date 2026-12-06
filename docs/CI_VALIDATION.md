# CI validation and merge policy

## Required validation before merging

All application, WidgetCore, test, project-generation, dependency, entitlement, and app-resource changes must be made on a short-lived branch and submitted as a pull request to `main`.

Do not merge a pull request while any required validation job is pending or failing. The current workflow has three independent jobs:

1. **Lint, unit tests, and iOS build**
   - Strict SwiftLint.
   - Complete `swift test` suite.
   - XcodeGen project generation and Swift package resolution.
   - Trivy HIGH/CRITICAL dependency scan.
   - Generated WidgetKit extension metadata validation.
   - iOS app and WidgetKit extension simulator build.
2. **iPhone simulator UI smoke test**
   - Boot and verify an available iPhone simulator.
   - Run the UI smoke test with bounded XCTest execution allowances.
   - Capture simulator diagnostics even on failure.
   - Export screenshots when the result bundle is readable.
   - Upload simulator diagnostics and demo evidence without masking the original test result.
3. **CodeQL security analysis**
   - Independently generate and resolve the Xcode project.
   - Build the app and widget extension under CodeQL tracing.
   - Run the security-extended Swift query suite.
   - Enforce the high/critical security threshold (security severity >= 7.0).

All three jobs must complete successfully. A passing Swift test suite alone is not sufficient. A successful compile does not prove the simulator UI test ran. A successful CodeQL action must also pass the repository's explicit SARIF severity gate.

## Failure handling

- Read the failing job log and identify the first actionable compiler, test, metadata, simulator, dependency, or analysis failure.
- Fix the underlying source, project-generation, test-fixture, or runner problem; do not rerun unchanged code as a substitute for a fix.
- Preserve UI containment assertions and security checks.
- Keep related fixes together in the same pull request.
- Wait for the complete workflow after each correction before merging.
- Do not dispatch duplicate workflows when a push or pull-request event has already started validation.
- Do not add a workflow concurrency group that can replace pending runs; preserve event-triggered validation.

## Workflow triggers

- Pull requests targeting `main` run the complete validation pipeline.
- Pushes to `main` run the pipeline as a post-merge safety check, limited to application, package, project, and workflow inputs.
- Documentation-only changes do not trigger a full simulator build.
- Manual dispatch remains available for an intentional diagnostic run.

## Enforcement limitation

The connected GitHub integration cannot configure repository branch protection or required-check rules. Therefore, this policy is the operating merge gate for changes made through this workflow; GitHub-side enforcement still requires a repository administrator to mark all three jobs as required on `main`.
