import XCTest

final class WidgetStudioSmokeTests: XCTestCase {
    @MainActor
    func testCreateBlankWidgetAndOpenEditor() {
        let app = XCUIApplication()
        app.launch()

        let createWidget = app.buttons["Create blank widget"]
        XCTAssertTrue(createWidget.waitForExistence(timeout: 10), "The library should expose the create-widget action.")
        attachScreenshot(of: app, named: "01-widget-library")
        createWidget.tap()

        XCTAssertTrue(app.navigationBars["New Widget"].waitForExistence(timeout: 5), "The new-widget sheet should open.")
        let create = app.buttons["Create"]
        XCTAssertTrue(create.waitForExistence(timeout: 5), "The new-widget sheet should expose Create.")
        create.tap()

        let design = app.staticTexts["My Widget"]
        XCTAssertTrue(design.waitForExistence(timeout: 10), "The new design should appear in the library.")
        design.tap()

        XCTAssertTrue(app.buttons["Save design"].waitForExistence(timeout: 10), "The editor should expose Save design.")
        XCTAssertTrue(app.buttons["Undo"].exists, "The editor should expose Undo.")
        XCTAssertTrue(app.buttons["Redo"].exists, "The editor should expose Redo.")
        XCTAssertTrue(app.buttons["Layers"].exists, "The editor should expose the Layers control.")
        XCTAssertTrue(app.buttons["Text"].exists, "The editor should expose the Text tool.")

        let editorScrollView = app.scrollViews["editor-content-scroll"]
        XCTAssertTrue(editorScrollView.waitForExistence(timeout: 5), "The editor content should remain vertically scrollable.")
        let backgroundHeading = app.staticTexts["CANVAS BACKGROUND"]
        XCTAssertTrue(backgroundHeading.waitForExistence(timeout: 5), "The canvas background controls should exist above the preview.")
        let backgroundPicker = app.otherElements["background-fill-picker"]
        let solidBackground = app.buttons["background-fill-solid"]
        let gradientBackground = app.buttons["background-fill-gradient"]
        XCTAssertTrue(backgroundPicker.waitForExistence(timeout: 5), "The canvas background fill controls should exist.")
        XCTAssertTrue(solidBackground.exists, "The Solid background option should exist.")
        XCTAssertTrue(gradientBackground.exists, "The Gradient background option should exist.")

        // Global canvas styling must be visible without scrolling past the preview.
        XCTAssertTrue(backgroundHeading.isHittable, "The canvas background heading should be visible when the editor opens.")
        XCTAssertTrue(solidBackground.isHittable, "The Solid background option should be visible and interactive when the editor opens.")
        XCTAssertTrue(gradientBackground.isHittable, "The Gradient background option should be visible and interactive when the editor opens.")
        // The toolbar and global background inspector are pinned outside the scrolling workspace.
        XCTAssertTrue(app.frame.contains(backgroundHeading.frame), "The background heading should be inside the app's visible screen. app=\(app.frame) heading=\(backgroundHeading.frame)")
        XCTAssertTrue(app.frame.contains(solidBackground.frame), "The Solid option should be inside the app's visible screen. app=\(app.frame) solid=\(solidBackground.frame)")
        XCTAssertTrue(app.frame.contains(gradientBackground.frame), "The Gradient option should be inside the app's visible screen. app=\(app.frame) gradient=\(gradientBackground.frame) solid=\(solidBackground.frame)")

        XCTAssertFalse(editorScrollView.frame.contains(backgroundHeading.frame), "The canvas background heading should remain outside the vertically scrolling workspace.")
        XCTAssertFalse(editorScrollView.frame.contains(solidBackground.frame), "The Solid option should remain outside the vertically scrolling workspace.")
        XCTAssertFalse(editorScrollView.frame.contains(gradientBackground.frame), "The Gradient option should remain outside the vertically scrolling workspace.")

        gradientBackground.tap()
        XCTAssertTrue(app.buttons["background-fill-gradient"].isSelected, "Selecting Gradient should update the background mode.")
        attachScreenshot(of: app, named: "03-widget-editor-background-controls")
    }

    @MainActor
    private func attachScreenshot(of app: XCUIApplication, named name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
