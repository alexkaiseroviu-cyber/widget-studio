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
}
