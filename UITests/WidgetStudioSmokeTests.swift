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
        let backgroundPicker = app.segmentedControls["background-fill-picker"]
        XCTAssertTrue(backgroundPicker.waitForExistence(timeout: 5), "The canvas background fill control should exist.")

        // The canvas may be taller than the visible screen. Keep scrolling until
        // both the heading and the complete control are inside the app viewport.
        for _ in 0..<12 {
            let pickerFrame = backgroundPicker.frame
            let headingFrame = backgroundHeading.frame
            if backgroundPicker.isHittable,
               editorScrollView.frame.contains(pickerFrame),
               editorScrollView.frame.contains(headingFrame),
               app.frame.contains(pickerFrame),
               app.frame.contains(headingFrame) {
                break
            }
            // Swipe within the app's actual visible viewport. The scroll view's
            // accessibility frame can extend beyond the screen when its content is tall.
            let swipeStart = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.85))
            let swipeEnd = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.25))
            swipeStart.press(forDuration: 0.05, thenDragTo: swipeEnd)
        }

        XCTAssertTrue(backgroundHeading.isHittable, "The canvas background heading should be reachable by scrolling.")
        XCTAssertTrue(backgroundPicker.isHittable, "The canvas background fill control should be visible and interactive after scrolling.")
        XCTAssertTrue(editorScrollView.frame.contains(backgroundHeading.frame), "The full background heading should be inside the visible scroll viewport.")
        XCTAssertTrue(editorScrollView.frame.contains(backgroundPicker.frame), "The full background control should be inside the visible scroll viewport.")
        XCTAssertTrue(app.frame.contains(backgroundHeading.frame), "The background heading should be inside the app's visible screen.")
        XCTAssertTrue(app.frame.contains(backgroundPicker.frame), "The background control should be inside the app's visible screen.")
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
