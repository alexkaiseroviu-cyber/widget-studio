import XCTest
@testable import WidgetCore

final class Phase2EditorCapabilitiesTests: XCTestCase {
    private func element(
        x: Double = 0.2,
        y: Double = 0.2,
        width: Double = 0.3,
        height: Double = 0.2,
        locked: Bool = false
    ) -> DesignElement {
        DesignElement(
            kind: .shape,
            frame: .init(x: x, y: y, width: width, height: height),
            style: .init(fill: .solid(hex: "#38BDF8")),
            isLocked: locked
        )
    }

    // MARK: - Codec / model

    func testLegacyDocumentsDecodeWithPhase2Defaults() throws {
        let legacy = """
        {"assets":[],"background":{"solid":{"hex":"#111318"}},"elements":[{"content":"Hi","frame":{"height":0.2,"width":0.5,"x":0.1,"y":0.1},"id":"11111111-1111-1111-1111-111111111111","isVisible":true,"kind":"text","style":{"fontDesign":"default","fontSize":18,"fontWeight":"bold","opacity":1,"borderWidth":0,"cornerRadius":0,"shadowRadius":0,"shadowX":0,"shadowY":0}}],"family":"systemSmall","groups":[],"id":"22222222-2222-2222-2222-222222222222","name":"Legacy","savedStyles":[],"schemaVersion":1,"updatedAt":0}
        """
        let data = Data(legacy.utf8)
        let document = try DesignDocumentCodec.decodeValidated(data)
        XCTAssertEqual(document.elements[0].rotationDegrees, 0)
        XCTAssertFalse(document.elements[0].isLocked)
        XCTAssertFalse(document.elements[0].aspectRatioLocked)
        XCTAssertNil(document.elements[0].visibleFamilies)
        XCTAssertEqual(document.elements[0].style.lineHeightMultiple, 1)
        XCTAssertEqual(document.elements[0].style.textTransform, .none)
        XCTAssertEqual(document.canvasSettings.snapIncrement, 0.025)
        XCTAssertTrue(DesignValidator.validate(document).isEmpty)
    }

    func testPhase2FieldsRoundTripThroughValidatedCodec() throws {
        let assetID = UUID()
        var document = WidgetDesignDocument(
            name: "Phase2",
            background: .radialGradient(
                stops: [
                    .init(location: 0, hex: "#38BDF8"),
                    .init(location: 1, hex: "#111318")
                ],
                centerX: 0.5,
                centerY: 0.4,
                startRadius: 0.05,
                endRadius: 0.8
            ),
            elements: [
                DesignElement(
                    kind: .text,
                    frame: .init(x: 0.1, y: 0.1, width: 0.6, height: 0.25),
                    content: "hello",
                    style: .init(
                        fontSize: 22,
                        fontWeight: "semibold",
                        lineHeightMultiple: 1.2,
                        letterSpacing: 1.5,
                        textTransform: .uppercase,
                        lineLimit: 2,
                        minimumScaleFactor: 0.5,
                        truncationMode: .middle,
                        verticalAlignment: .top,
                        usesDynamicType: true
                    ),
                    name: "Title",
                    rotationDegrees: 15,
                    aspectRatioLocked: true,
                    visibleFamilies: [.systemSmall, .systemMedium]
                ),
                DesignElement(
                    kind: .image,
                    frame: .init(x: 0.2, y: 0.4, width: 0.5, height: 0.4),
                    assetID: assetID,
                    isLocked: true
                )
            ],
            assets: [
                AssetReference(id: assetID, fileName: "\(assetID.uuidString.lowercased()).jpg", mimeType: "image/jpeg", byteCount: 32)
            ],
            canvasSettings: .init(snapIncrement: 0.05, showGrid: true, snapToGuides: false),
            backgroundImageAssetID: assetID,
            backgroundImageContentMode: .fill,
            backgroundOverlayHex: "#111318",
            backgroundOverlayOpacity: 0.25
        )
        document.savedStyles = [SavedStyle(name: "Hero", style: document.elements[0].style)]

        let data = try DesignDocumentCodec.encodeValidated(document)
        let decoded = try DesignDocumentCodec.decodeValidated(data)
        XCTAssertEqual(decoded, document)
        XCTAssertEqual(decoded.elements[0].displayName, "Title")
        XCTAssertTrue(decoded.elements[0].isVisible(in: .systemSmall))
        XCTAssertFalse(decoded.elements[0].isVisible(in: .systemLarge))
        XCTAssertFalse(decoded.elements[1].isVisible(in: .systemSmall) == false && decoded.elements[1].isLocked)
    }

    // MARK: - Transform ops

    func testLockedElementsDoNotMove() {
        let locked = element(locked: true)
        let moved = EditorDocumentOperations.moveElements(
            [locked],
            selectedIDs: [locked.id],
            deltaX: 0.1,
            deltaY: 0.1
        )
        XCTAssertNil(moved)
    }

    func testAspectLockedResizeKeepsRatio() throws {
        let shape = DesignElement(
            kind: .shape,
            frame: .init(x: 0.1, y: 0.1, width: 0.4, height: 0.2),
            aspectRatioLocked: true
        )
        let resized = try XCTUnwrap(
            EditorTransformOperations.resizeElements(
                [shape],
                selectedIDs: [shape.id],
                handle: .trailing,
                deltaX: 0.2,
                deltaY: 0
            )
        )
        let frame = resized[0].frame
        XCTAssertEqual(frame.width / frame.height, 2, accuracy: 0.05)
        XCTAssertLessThanOrEqual(frame.maxX, 1)
        XCTAssertLessThanOrEqual(frame.maxY, 1)
    }

    func testRotateSnapsAndNormalizes() throws {
        let shape = element()
        let rotated = try XCTUnwrap(
            EditorTransformOperations.rotateElements(
                [shape],
                selectedIDs: [shape.id],
                deltaDegrees: 40,
                snapDegrees: 15
            )
        )
        XCTAssertEqual(rotated[0].rotationDegrees, 45, accuracy: 0.001)
    }

    func testFamilyVisibilityFiltering() {
        let smallOnly = DesignElement(
            kind: .text,
            frame: .init(x: 0.1, y: 0.1, width: 0.4, height: 0.2),
            content: "Small",
            visibleFamilies: [.systemSmall]
        )
        let always = element()
        let document = WidgetDesignDocument(name: "Doc", elements: [smallOnly, always])
        let visible = EditorTransformOperations.elementsVisible(in: document, family: .systemMedium)
        XCTAssertEqual(visible.map(\.id), [always.id])
    }

    func testGuideTargetsDetectNearbyEdges() {
        let moving = [NormalizedRect(x: 0.2, y: 0.2, width: 0.2, height: 0.2)]
        let others = [NormalizedRect(x: 0.205, y: 0.5, width: 0.2, height: 0.2)]
        let guides = EditorTransformOperations.guideTargets(for: moving, against: others, threshold: 0.01)
        XCTAssertFalse(guides.vertical.isEmpty)
    }

    // MARK: - Typography / color

    func testTypographyTransformAndLimits() {
        XCTAssertEqual(TypographyRendering.transformedText("Hi", transform: .uppercase), "HI")
        XCTAssertEqual(TypographyRendering.resolvedLineLimit(.init(lineLimit: 3)), 3)
        XCTAssertEqual(TypographyRendering.resolvedMinimumScaleFactor(.init(minimumScaleFactor: 0.2)), 0.2, accuracy: 0.0001)
    }

    func testColorUtilitiesHexRGBHSBRoundTrip() throws {
        let hex = try XCTUnwrap(ColorUtilities.normalizeHex("38bdf8"))
        XCTAssertEqual(hex, "#38BDF8")
        let rgb = try XCTUnwrap(ColorUtilities.rgb(fromHex: hex))
        let again = ColorUtilities.hex(fromRGB: rgb)
        XCTAssertEqual(again, "#38BDF8")
        let hsb = ColorUtilities.hsb(fromRGB: rgb)
        let fromHSB = ColorUtilities.hex(fromHSB: hsb)
        XCTAssertEqual(fromHSB, "#38BDF8")
        XCTAssertTrue(ColorUtilities.brandPalette.contains("#111318"))
    }

    // MARK: - Document library / presets

    func testRenameAndDuplicateDesignPreserveIndependence() throws {
        let assetID = UUID()
        let original = WidgetDesignDocument(
            name: "Original",
            elements: [
                DesignElement(
                    kind: .image,
                    frame: .init(x: 0.1, y: 0.1, width: 0.4, height: 0.4),
                    assetID: assetID
                )
            ],
            assets: [
                AssetReference(id: assetID, fileName: "\(assetID.uuidString.lowercased()).jpg", mimeType: "image/jpeg", byteCount: 12)
            ],
            savedStyles: [SavedStyle(name: "Base", style: .init(fontSize: 20))]
        )
        let renamed = try XCTUnwrap(DocumentLibraryOperations.rename(original, to: " Renamed "))
        XCTAssertEqual(renamed.name, "Renamed")
        XCTAssertNil(DocumentLibraryOperations.rename(renamed, to: "Renamed"))

        let copy = try DocumentLibraryOperations.duplicate(original)
        XCTAssertNotEqual(copy.id, original.id)
        XCTAssertEqual(copy.name, "Original Copy")
        XCTAssertNotEqual(copy.elements[0].id, original.elements[0].id)
        XCTAssertNotEqual(copy.assets[0].id, original.assets[0].id)
        XCTAssertEqual(copy.elements[0].assetID, copy.assets[0].id)
        XCTAssertNotEqual(copy.savedStyles[0].id, original.savedStyles[0].id)
        XCTAssertTrue(DesignValidator.validate(copy).isEmpty)
    }

    func testSavedStyleUpsertAndDelete() throws {
        var document = WidgetDesignDocument(name: "Styles")
        document = try XCTUnwrap(
            DocumentLibraryOperations.upsertSavedStyle(document, name: " Title ", style: .init(fontSize: 24, fontWeight: "bold"))
        )
        XCTAssertEqual(document.savedStyles.count, 1)
        document = try XCTUnwrap(
            DocumentLibraryOperations.upsertSavedStyle(document, name: "title", style: .init(fontSize: 18))
        )
        XCTAssertEqual(document.savedStyles.count, 1)
        XCTAssertEqual(document.savedStyles[0].style.fontSize, 18)
        let styleID = document.savedStyles[0].id
        document = try XCTUnwrap(DocumentLibraryOperations.deleteSavedStyle(document, styleID: styleID))
        XCTAssertTrue(document.savedStyles.isEmpty)
    }

    func testInvalidRadialGradientIsRejected() {
        let document = WidgetDesignDocument(
            name: "Bad",
            background: .radialGradient(
                stops: [.init(location: 0, hex: "#FFFFFF")],
                centerX: 0.5,
                centerY: 0.5,
                startRadius: 0.2,
                endRadius: 0.1
            )
        )
        XCTAssertTrue(DesignValidator.validate(document).contains(.invalidBackground))
    }

    func testDuplicateRemapsBackgroundImageAsset() throws {
        let assetID = UUID()
        let original = WidgetDesignDocument(
            name: "BG",
            assets: [
                AssetReference(
                    id: assetID,
                    fileName: "\(assetID.uuidString.lowercased()).jpg",
                    mimeType: "image/jpeg",
                    byteCount: 8
                )
            ],
            backgroundImageAssetID: assetID,
            backgroundImageContentMode: .fit,
            backgroundOverlayHex: "#111318",
            backgroundOverlayOpacity: 0.35
        )
        let copy = try DocumentLibraryOperations.duplicate(original)
        XCTAssertNotEqual(copy.backgroundImageAssetID, original.backgroundImageAssetID)
        XCTAssertEqual(copy.backgroundImageAssetID, copy.assets.first?.id)
        XCTAssertEqual(copy.backgroundImageContentMode, .fit)
        XCTAssertEqual(copy.backgroundOverlayHex, "#111318")
        XCTAssertEqual(copy.backgroundOverlayOpacity, 0.35, accuracy: 0.0001)
        XCTAssertTrue(DesignValidator.validate(copy).isEmpty)
    }

    func testDuplicateCopiesAssetBytesWhenStoreProvided() throws {
        let temp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: temp, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: temp) }
        let store = AssetFileStore(rootURL: temp)
        let bytes = Data(repeating: 0xAB, count: 32)
        let originalAsset = try store.importData(bytes, mimeType: "image/jpeg")
        let original = WidgetDesignDocument(
            name: "With Asset",
            elements: [
                DesignElement(kind: .image, frame: .init(x: 0.1, y: 0.1, width: 0.4, height: 0.4), assetID: originalAsset.id)
            ],
            assets: [originalAsset]
        )
        let copy = try DocumentLibraryOperations.duplicate(original, assetStore: store)
        let copiedAsset = try XCTUnwrap(copy.assets.first)
        XCTAssertNotEqual(copiedAsset.id, originalAsset.id)
        XCTAssertEqual(try store.data(for: copiedAsset), bytes)
        XCTAssertTrue(FileManager.default.fileExists(atPath: temp.appendingPathComponent(copiedAsset.fileName).path))
    }

    func testLineLimitNilRoundTripsAsUnlimited() throws {
        var document = WidgetDesignDocument(
            name: "Unlimited",
            elements: [
                DesignElement(
                    kind: .text,
                    frame: .init(x: 0.1, y: 0.1, width: 0.5, height: 0.2),
                    content: "Hi",
                    style: .init(lineLimit: nil)
                )
            ]
        )
        document.elements[0].style.lineLimit = nil
        let data = try DesignDocumentCodec.encodeValidated(document)
        let decoded = try DesignDocumentCodec.decodeValidated(data)
        XCTAssertNil(decoded.elements[0].style.lineLimit)
    }

    func testTrailingResizeDoesNotShiftFixedEdge() {
        let frame = NormalizedRect(x: 0.5, y: 0.2, width: 0.4, height: 0.3)
        let resized = EditorTransformOperations.resize(
            frame: frame,
            handle: .trailing,
            deltaX: 0.2,
            deltaY: 0,
            aspectRatio: nil,
            snapIncrement: 0.025
        )
        XCTAssertEqual(resized.x, 0.5, accuracy: 0.0001)
        XCTAssertEqual(resized.width, 0.5, accuracy: 0.0001)
    }

    func testNonFiniteHSBHueDoesNotTrap() {
        let rgb = ColorUtilities.rgb(fromHSB: .init(hue: .nan, saturation: 0.5, brightness: 0.8))
        XCTAssertEqual(rgb.red, 0.8, accuracy: 0.0001)
        XCTAssertEqual(rgb.green, 0.8, accuracy: 0.0001)
        XCTAssertEqual(rgb.blue, 0.8, accuracy: 0.0001)
    }
}
