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
        XCTAssertTrue(editorScrollView.waitForExistence(timeout: 5), "The editor content should be vertically scrollable.")
        let backgroundHeading = app.staticTexts["CANVAS BACKGROUND"]
        XCTAssertTrue(backgroundHeading.waitForExistence(timeout: 5), "The canvas background controls should exist below the canvas.")
        attachScreenshot(of: app, named: "02-widget-editor-top")
        let backgroundPicker = app.segmentedControls["Background fill"]
        XCTAssertTrue(backgroundPicker.waitForExistence(timeout: 5), "The canvas background fill control should exist.")

        for _ in 0..<4 {
            let pickerFrame = backgroundPicker.frame
            if backgroundPicker.isHittable,
               editorScrollView.frame.intersects(pickerFrame),
               app.frame.intersects(pickerFrame) {
                break
            }
            editorScrollView.swipeUp()
        }

        XCTAssertTrue(backgroundHeading.isHittable, "The canvas background heading should be reachable by scrolling.")
        XCTAssertTrue(backgroundPicker.isHittable, "The canvas background fill control should be visible and interactive after scrolling.")
        XCTAssertTrue(editorScrollView.frame.intersects(backgroundPicker.frame), "The background control should be inside the editor's visible scroll viewport.")
        backgroundPicker.tap()
        attachScreenshot(of: app, named: "03-widget-editor-scrolled")
    }

    @MainActor
    private func attachScreenshot(of app: XCUIApplication, named name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
