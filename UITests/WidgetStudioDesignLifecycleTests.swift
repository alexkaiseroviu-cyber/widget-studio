import XCTest

/// Design-management lifecycle coverage: create blank, create from every template
/// family, rename, duplicate, delete, save/reopen, and persistence across an app
/// relaunch. Mirrors the launch/navigation patterns in WidgetStudioSmokeTests.
final class WidgetStudioDesignLifecycleTests: XCTestCase {
    @MainActor
    func testCreateBlankDesignWithCustomNameAndOpenEditor() {
        let app = XCUIApplication()
        app.launch()
        deleteAllDesigns(in: app)

        let design = createBlankDesign(named: "Focus Plan", in: app)
        XCTAssertTrue(
            design.label.contains("Small"),
            "A blank design should default to the Small widget family; got: \(design.label)"
        )

        openEditor(for: design, in: app)
        XCTAssertTrue(app.buttons["Undo"].exists, "The editor should expose Undo for a freshly created design.")
        XCTAssertTrue(app.buttons["Layers"].exists, "The editor should expose the Layers control for a freshly created design.")

        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(design.waitForExistence(timeout: 5), "Returning from the editor should show the design row again.")
    }

    @MainActor
    func testCreateDesignsFromEveryTemplateFamily() {
        let app = XCUIApplication()
        app.launch()
        deleteAllDesigns(in: app)

        let templates: [(title: String, family: String)] = [
            ("Focus", "Small"),
            ("Daily Agenda", "Medium"),
            ("Weekly Overview", "Large"),
            ("Workspace", "Extra Large"),
            ("Status", "Lock Screen Inline"),
            ("Progress Ring", "Lock Screen Circular"),
            ("Next Event", "Lock Screen Rectangular")
        ]

        for template in templates {
            let browse = app.buttons["Browse templates"]
            XCTAssertTrue(browse.waitForExistence(timeout: 10), "The library should expose the template browser.")
            browse.tap()

            let sheetTitle = app.navigationBars["Widget Templates"]
            XCTAssertTrue(sheetTitle.waitForExistence(timeout: 5), "The template browser sheet should open.")

            // Template rows are plain buttons inside the sheet whose label starts
            // with the template title; design rows behind the sheet always contain
            // the word "layers", so they are excluded from the query.
            let candidates = app.buttons
                .matching(NSPredicate(
                    format: "label BEGINSWITH %@ AND NOT (label CONTAINS %@)",
                    argumentArray: [template.title, "layers"]
                ))
            XCTAssertTrue(candidates.firstMatch.waitForExistence(timeout: 5),
                          "The template sheet should list the \(template.title) template.")
            candidates.element(boundBy: 0).tap()

            XCTAssertFalse(sheetTitle.waitForExistence(timeout: 3),
                           "Selecting a template should dismiss the browser sheet.")

            let designRow = app.buttons
                .matching(NSPredicate(
                    format: "label BEGINSWITH %@ AND label CONTAINS %@",
                    argumentArray: [template.title, template.family]
                ))
                .firstMatch
            XCTAssertTrue(designRow.waitForExistence(timeout: 10),
                          "A \(template.title) design for the \(template.family) family should appear in the library.")
        }

        attachScreenshot(of: app, named: "07-template-designs-in-library")
    }

    @MainActor
    func testRenameDesignAndPersistAcrossRelaunch() {
        let app = XCUIApplication()
        app.launch()
        deleteAllDesigns(in: app)

        let design = createBlankDesign(named: "My Widget", in: app)
        longPressRow(design)

        let rename = app.buttons["Rename"]
        XCTAssertTrue(rename.waitForExistence(timeout: 5), "The design row context menu should offer Rename.")
        rename.tap()

        let alert = app.alerts["Rename design"]
        XCTAssertTrue(alert.waitForExistence(timeout: 5), "Renaming should present the rename alert.")
        let nameField = alert.textFields.firstMatch
        XCTAssertTrue(nameField.waitForExistence(timeout: 3), "The rename alert should contain the name field.")
        nameField.tap()
        nameField.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 50))
        nameField.typeText("Focus Widget")
        alert.buttons["Save"].tap()

        let renamedRow = app.buttons
            .matching(NSPredicate(format: "label BEGINSWITH %@", "Focus Widget"))
            .firstMatch
        XCTAssertTrue(renamedRow.waitForExistence(timeout: 5), "The library should show the renamed design.")
        XCTAssertFalse(app.buttons
            .matching(NSPredicate(format: "label BEGINSWITH %@", "My Widget"))
            .firstMatch.exists, "The old design name should no longer appear in the library.")

        app.terminate()
        app.launch()
        XCTAssertTrue(renamedRow.waitForExistence(timeout: 10),
                      "The renamed design should persist after the application relaunches.")
    }

    @MainActor
    func testDuplicateDesignCreatesIndependentCopy() {
        let app = XCUIApplication()
        app.launch()
        deleteAllDesigns(in: app)

        let design = createBlankDesign(named: "My Widget", in: app)
        longPressRow(design)

        let duplicate = app.buttons["Duplicate"]
        XCTAssertTrue(duplicate.waitForExistence(timeout: 5), "The design row context menu should offer Duplicate.")
        duplicate.tap()

        let copyRow = app.buttons
            .matching(NSPredicate(format: "label BEGINSWITH %@", "My Widget Copy"))
            .firstMatch
        XCTAssertTrue(copyRow.waitForExistence(timeout: 5),
                      "Duplicating should create a copy named after the original.")
        XCTAssertTrue(app.buttons
            .matching(NSPredicate(format: "label BEGINSWITH %@", "My Widget,"))
            .firstMatch.exists, "The original design should remain in the library.")

        openEditor(for: copyRow, in: app)
        XCTAssertTrue(app.buttons["Undo"].exists, "The duplicated design should open its own editor.")

        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(design.waitForExistence(timeout: 5), "Returning to the library should show the original design.")
    }

    @MainActor
    func testDeleteDesignRestoresEmptyLibrary() {
        let app = XCUIApplication()
        app.launch()
        deleteAllDesigns(in: app)

        let design = createBlankDesign(named: "My Widget", in: app)
        longPressRow(design)

        let delete = app.buttons["Delete"]
        XCTAssertTrue(delete.waitForExistence(timeout: 5), "The design row context menu should offer Delete.")
        delete.tap()

        XCTAssertFalse(design.waitForExistence(timeout: 5), "Deleting should remove the design row.")
        XCTAssertTrue(app.staticTexts["No widgets yet"].waitForExistence(timeout: 5),
                      "An emptied library should show the empty state.")
    }

    @MainActor
    func testDeletedDesignStaysDeletedAfterRelaunch() {
        let app = XCUIApplication()
        app.launch()
        deleteAllDesigns(in: app)

        let design = createBlankDesign(named: "My Widget", in: app)
        longPressRow(design)
        let delete = app.buttons["Delete"]
        XCTAssertTrue(delete.waitForExistence(timeout: 5))
        delete.tap()
        XCTAssertTrue(app.staticTexts["No widgets yet"].waitForExistence(timeout: 5))

        app.terminate()
        app.launch()
        XCTAssertFalse(design.waitForExistence(timeout: 10),
                       "A deleted design must not reappear after the application relaunches.")
        XCTAssertTrue(app.staticTexts["No widgets yet"].waitForExistence(timeout: 5),
                      "The empty state should persist across a relaunch.")
    }

    @MainActor
    func testSavedDesignRestoresContentAfterRelaunch() {
        let app = XCUIApplication()
        app.launch()
        deleteAllDesigns(in: app)

        let design = createBlankDesign(named: "My Widget", in: app)
        openEditor(for: design, in: app)

        let addText = app.buttons["editor-toolbar-add-text"]
        XCTAssertTrue(addText.waitForExistence(timeout: 10), "The editor should expose the Text tool.")
        addText.tap()
        XCTAssertTrue(app.buttons["Layer: Your text"].waitForExistence(timeout: 5),
                      "Adding text should create a text layer.")

        let save = app.buttons["Save design"]
        XCTAssertTrue(save.waitForExistence(timeout: 5), "The editor should expose Save design.")
        save.tap()

        app.navigationBars.buttons.firstMatch.tap()
        let savedRow = app.buttons
            .matching(NSPredicate(format: "label BEGINSWITH %@", "My Widget"))
            .firstMatch
        XCTAssertTrue(savedRow.waitForExistence(timeout: 5))
        XCTAssertTrue(savedRow.label.contains("1 layers"),
                      "The saved design row should report one layer; got: \(savedRow.label)")

        app.terminate()
        app.launch()
        XCTAssertTrue(savedRow.waitForExistence(timeout: 10),
                      "The saved design should persist after the application relaunches.")
        XCTAssertTrue(savedRow.label.contains("1 layers"),
                      "The saved layer count should survive a relaunch; got: \(savedRow.label)")

        openEditor(for: savedRow, in: app)
        XCTAssertTrue(app.buttons["Layer: Your text"].waitForExistence(timeout: 10),
                      "The saved text layer should reappear when the design reopens.")
    }

    // MARK: - Helpers

    /// Creates a blank design from the library and returns its row element.
    @MainActor
    private func createBlankDesign(named name: String, in app: XCUIApplication) -> XCUIElement {
        let createWidget = app.buttons["Create blank widget"]
        XCTAssertTrue(createWidget.waitForExistence(timeout: 10), "The library should expose the create-widget action.")
        createWidget.tap()

        XCTAssertTrue(app.navigationBars["New Widget"].waitForExistence(timeout: 5),
                      "The new-widget sheet should open.")
        let nameField = app.textFields["Widget name"]
        XCTAssertTrue(nameField.waitForExistence(timeout: 5), "The new-widget sheet should contain the name field.")
        nameField.tap()
        nameField.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 50))
        nameField.typeText(name)

        let create = app.buttons["Create"]
        XCTAssertTrue(create.waitForExistence(timeout: 5), "The new-widget sheet should expose Create.")
        create.tap()

        let row = app.buttons
            .matching(NSPredicate(format: "label BEGINSWITH %@", name))
            .firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10), "The created design should appear in the library.")
        return row
    }

    @MainActor
    private func openEditor(for row: XCUIElement, in app: XCUIApplication) {
        row.tap()
        XCTAssertTrue(app.buttons["Save design"].waitForExistence(timeout: 10),
                      "Opening a design should present the editor.")
    }

    /// Long-presses a library row to reveal its context menu.
    @MainActor
    private func longPressRow(_ row: XCUIElement) {
        XCTAssertTrue(row.waitForExistence(timeout: 5), "The design row should exist before opening its context menu.")
        row.press(forDuration: 1.2)
    }

    /// Removes every design so each test starts from an empty library. App state
    /// persists between tests on the shared simulator; this also exercises the
    /// delete workflow itself.
    ///
    /// Rows are deleted with the swipe action, which is far cheaper than the
    /// context menu (about a second per row instead of ten). Context-menu
    /// deletion remains as a fallback. The default 3-minute execution-time
    /// allowance in CI makes the per-row cost matter.
    @MainActor
    private func deleteAllDesigns(in app: XCUIApplication) {
        let emptyState = app.staticTexts["No widgets yet"]
        if emptyState.waitForExistence(timeout: 3) { return }

        let rowPredicate = NSPredicate(
            format: "label CONTAINS %@ AND label CONTAINS %@",
            argumentArray: ["layers", "updated"]
        )
        var passes = 0
        while !emptyState.exists && passes < 20 {
            passes += 1
            let row = app.buttons.matching(rowPredicate).firstMatch
            guard row.exists else { break }
            row.swipeLeft()
            if app.buttons["Delete"].waitForExistence(timeout: 2) {
                app.buttons["Delete"].tap()
            } else {
                longPressRow(row)
                guard app.buttons["Delete"].waitForExistence(timeout: 3) else { break }
                app.buttons["Delete"].tap()
            }
        }
        XCTAssertTrue(emptyState.waitForExistence(timeout: 5),
                      "Cleanup should be able to empty the design library.")
    }

    @MainActor
    private func attachScreenshot(of app: XCUIApplication, named name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
