import XCTest

final class WidgetStudioElementToolsTests: XCTestCase {
    @MainActor
    func testEditorExposesAllTwelveElementCreationTools() {
        let app = XCUIApplication()
        app.launch()

        let createWidget = app.buttons["Create blank widget"]
        XCTAssertTrue(createWidget.waitForExistence(timeout: 10))
        createWidget.tap()

        let create = app.buttons["Create"]
        XCTAssertTrue(create.waitForExistence(timeout: 5))
        create.tap()

        let design = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "My Widget")).firstMatch
        XCTAssertTrue(design.waitForExistence(timeout: 10))
        design.tap()

        let tools = [
            "Text", "Image", "Shape", "Symbol", "Progress", "Gauge",
            "Battery", "Countdown", "Clock", "Date", "Divider", "Chart"
        ]
        for tool in tools {
            XCTAssertTrue(app.buttons[tool].waitForExistence(timeout: 5),
                          "Expected the editor to expose the \\(tool) creation tool.")
        }
    }
    @MainActor
    func testEditorExposesMultiSelectionAndLayerOrderingControls() {
        let app = XCUIApplication()
        app.launch()

        let createWidget = app.buttons["Create blank widget"]
        XCTAssertTrue(createWidget.waitForExistence(timeout: 10))
        createWidget.tap()

        let create = app.buttons["Create"]
        XCTAssertTrue(create.waitForExistence(timeout: 5))
        create.tap()

        let design = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "My Widget")).firstMatch
        XCTAssertTrue(design.waitForExistence(timeout: 10))
        design.tap()

        let editorScroll = app.scrollViews["editor-content-scroll"]
        XCTAssertTrue(editorScroll.waitForExistence(timeout: 5))
        editorScroll.swipeUp()

        let multiSelect = app.buttons["editor-multi-select-toggle"]
        XCTAssertTrue(multiSelect.waitForExistence(timeout: 5))
        multiSelect.tap()

        XCTAssertTrue(app.buttons["editor-group-selection"].exists)
        XCTAssertTrue(app.buttons["editor-ungroup-selection"].exists)
        XCTAssertTrue(app.buttons["editor-align-selection"].exists)
        XCTAssertTrue(app.buttons["editor-distribute-selection"].exists)
        XCTAssertTrue(app.buttons["editor-send-backward"].exists)
        XCTAssertTrue(app.buttons["editor-bring-forward"].exists)
        XCTAssertTrue(app.buttons["editor-send-to-back"].exists)
        XCTAssertTrue(app.buttons["editor-bring-to-front"].exists)

        // The Edit control lives in the horizontal tool strip and may require
        // scrolling on compact widths; existence is enough for this smoke check.
        XCTAssertTrue(app.buttons["editor-edit-selection-menu"].exists)
    }

}
