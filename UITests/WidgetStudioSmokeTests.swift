import XCTest

final class WidgetStudioSmokeTests: XCTestCase {
    @MainActor
    func testFeedbackPreferencesExposeIndependentSoundAndHapticControls() {
        let app = XCUIApplication()
        app.launch()

        let preferences = app.buttons["Feedback preferences"]
        XCTAssertTrue(preferences.waitForExistence(timeout: 5))
        preferences.tap()

        let sound = app.switches["feedback-sound-toggle"]
        let haptics = app.switches["feedback-haptics-toggle"]
        XCTAssertTrue(sound.waitForExistence(timeout: 3))
        XCTAssertTrue(haptics.waitForExistence(timeout: 3))

        let originalSound = sound.value as? String
        let originalHaptics = haptics.value as? String
        XCTAssertNotNil(originalSound, "The sound preference should expose its switch value.")
        XCTAssertNotNil(originalHaptics, "The haptic preference should expose its switch value.")

        // Tap the native switch control at the trailing edge of each Toggle row.
        // XCUI's default center tap lands on the label in a Form row on this
        // simulator, which does not activate the switch control itself.
        let tapSwitch = { (element: XCUIElement) in
            element.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
        }

        tapSwitch(sound)
        XCTAssertNotEqual(sound.value as? String, originalSound, "Changing sound should update its own setting.")
        XCTAssertEqual(haptics.value as? String, originalHaptics, "Changing sound must not change haptics.")

        tapSwitch(haptics)
        XCTAssertNotEqual(haptics.value as? String, originalHaptics, "Changing haptics should update its own setting.")

        // Restore the original settings so this test is repeatable on shared CI simulators.
        tapSwitch(haptics)
        tapSwitch(sound)
        XCTAssertEqual(sound.value as? String, originalSound)
        XCTAssertEqual(haptics.value as? String, originalHaptics)

        app.buttons["Done"].tap()
        preferences.tap()
        XCTAssertEqual(app.switches["feedback-sound-toggle"].value as? String, originalSound,
                       "Sound preference should persist after closing and reopening the sheet.")
        XCTAssertEqual(app.switches["feedback-haptics-toggle"].value as? String, originalHaptics,
                       "Haptic preference should persist after closing and reopening the sheet.")
    }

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

        let design = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "My Widget")).firstMatch
        XCTAssertTrue(design.waitForExistence(timeout: 10), "The new design should appear in the library.")
        design.tap()

        XCTAssertTrue(app.buttons["Save design"].waitForExistence(timeout: 10), "The editor should expose Save design.")
        XCTAssertTrue(app.buttons["Undo"].exists, "The editor should expose Undo.")
        XCTAssertTrue(app.buttons["Redo"].exists, "The editor should expose Redo.")
        XCTAssertTrue(app.buttons["Layers"].exists, "The editor should expose the Layers control.")
        XCTAssertTrue(app.buttons["editor-toolbar-add-text"].exists, "The editor should expose the Text tool.")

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
        XCTAssertTrue(app.frame.contains(backgroundHeading.frame), "The background heading should be inside the app's visible screen.")
        XCTAssertTrue(app.frame.contains(solidBackground.frame), "The Solid option should be inside the app's visible screen.")
        XCTAssertTrue(app.frame.contains(gradientBackground.frame), "The Gradient option should be inside the app's visible screen.")

        XCTAssertFalse(editorScrollView.frame.contains(backgroundHeading.frame), "The canvas background heading should remain outside the vertically scrolling workspace.")
        XCTAssertFalse(editorScrollView.frame.contains(solidBackground.frame), "The Solid option should remain outside the vertically scrolling workspace.")
        XCTAssertFalse(editorScrollView.frame.contains(gradientBackground.frame), "The Gradient option should remain outside the vertically scrolling workspace.")

        gradientBackground.tap()
        XCTAssertTrue(app.buttons["background-fill-gradient"].isSelected, "Selecting Gradient should update the background mode.")

        let radialBackground = app.buttons["background-fill-radial"]
        XCTAssertTrue(radialBackground.exists, "The Radial background option should exist.")
        radialBackground.tap()
        XCTAssertTrue(app.buttons["background-fill-radial"].isSelected, "Selecting Radial should update the background mode.")

        let gridToggle = app.buttons["editor-toggle-grid"]
        XCTAssertTrue(gridToggle.waitForExistence(timeout: 5), "Canvas grid toggle should be available.")
        let beforeLabel = gridToggle.label
        gridToggle.tap()
        XCTAssertEqual(gridToggle.label, beforeLabel == "Show grid" ? "Hide grid" : "Show grid", "Toggling the canvas grid should flip its accessibility label.")
        attachScreenshot(of: app, named: "03-widget-editor-background-controls")
    }

    @MainActor
    func testEmptyCanvasQuickStartAddsTextLayer() {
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

        let quickStartText = app.buttons["empty-canvas-add-text"]
        XCTAssertTrue(quickStartText.waitForExistence(timeout: 10), "An empty canvas should offer a direct Text quick-start action.")
        XCTAssertTrue(quickStartText.isHittable, "The empty-canvas quick-start action should be visible and interactive.")
        quickStartText.tap()

        XCTAssertTrue(
            app.buttons["Layer: Your text"].waitForExistence(timeout: 5),
            "The quick-start action should create and select the first text layer."
        )
    }

    @MainActor
    func testPhase2InspectorExposesLayerAndTypographyControls() {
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

        let addText = app.buttons["editor-toolbar-add-text"]
        XCTAssertTrue(addText.waitForExistence(timeout: 10))
        addText.tap()

        let textLayer = app.buttons["Layer: Your text"]
        XCTAssertTrue(textLayer.waitForExistence(timeout: 5))
        textLayer.tap()

        XCTAssertTrue(app.textFields["editor-layer-name"].waitForExistence(timeout: 5), "Layer naming should be available.")
        XCTAssertTrue(app.descendants(matching: .any)["editor-font-size-control"].waitForExistence(timeout: 5)
                      || app.staticTexts["Font size"].exists,
                      "Typography controls should be available.")
        XCTAssertTrue(app.buttons["editor-family-visibility"].exists, "Family visibility controls should be available.")
        XCTAssertTrue(app.buttons["editor-toggle-grid"].exists, "Grid overlay control should remain available.")
        attachScreenshot(of: app, named: "06-phase2-inspector-controls")
    }

    @MainActor
    func testDevicePreviewStudioOpensAndSwitchesEnvironments() {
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

        let previewButton = app.buttons["editor-device-preview"]
        XCTAssertTrue(previewButton.waitForExistence(timeout: 10))
        previewButton.tap()

        XCTAssertTrue(app.navigationBars["Device Preview"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.segmentedControls["device-preview-device"].exists)
        XCTAssertTrue(app.segmentedControls["device-preview-environment"].exists)
        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "device-preview-widget").firstMatch.exists)
        attachScreenshot(of: app, named: "05-device-preview-studio")

        app.buttons["Lock Screen"].tap()
        XCTAssertTrue(app.staticTexts["9:41"].firstMatch.waitForExistence(timeout: 3))
        app.buttons["StandBy"].tap()
        XCTAssertTrue(app.buttons["device-preview-close"].exists)
        app.buttons["device-preview-close"].tap()
        XCTAssertTrue(app.buttons["editor-device-preview"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testAddTextLayerUndoAndRedo() {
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

        let addText = app.buttons["editor-toolbar-add-text"]
        XCTAssertTrue(addText.waitForExistence(timeout: 10))
        addText.tap()

        let undo = app.buttons["Undo"]
        let redo = app.buttons["Redo"]
        let textLayer = app.buttons["Layer: Your text"]
        XCTAssertTrue(textLayer.waitForExistence(timeout: 5), "Adding text should create a selectable text layer.")
        XCTAssertTrue(undo.isEnabled, "Adding a layer should create an undo checkpoint.")
        undo.tap()

        XCTAssertFalse(textLayer.waitForExistence(timeout: 2), "Undo should remove the newly added text layer.")
        XCTAssertTrue(redo.isEnabled, "Undo should make Redo available.")
        redo.tap()

        XCTAssertTrue(textLayer.waitForExistence(timeout: 5), "Redo should restore the text layer.")
        attachScreenshot(of: app, named: "04-editor-undo-redo")
    }

    @MainActor
    private func attachScreenshot(of app: XCUIApplication, named name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}