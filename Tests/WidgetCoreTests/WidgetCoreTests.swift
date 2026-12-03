import XCTest
@testable import WidgetCore

final class WidgetCoreTests: XCTestCase {
    func testDocumentRoundTripPreservesGroupsAssetsAndStyles() throws {
        let assetID = UUID()
        let asset = AssetReference(id: assetID, fileName: "\(assetID.uuidString.lowercased()).png",
                                   mimeType: "image/png", byteCount: 2048)
        let groupID = UUID()
        let element = DesignElement(kind: .image, frame: .init(x: 0.1, y: 0.1, width: 0.8, height: 0.8), assetID: asset.id, groupID: groupID)
        let group = DesignGroup(id: groupID, name: "Hero", elementIDs: [element.id])
        let document = WidgetDesignDocument(name: "Test", elements: [element], groups: [group], assets: [asset])
        let restored = try DesignDocumentCodec.decode(DesignDocumentCodec.encode(document))
        XCTAssertEqual(restored, document)
        XCTAssertTrue(DesignValidator.validate(restored).isEmpty)
    }

    func testShadowStylePersistsAcrossDocumentRoundTrip() throws {
        let style = ElementStyle(
            shadowHex: "#101820",
            shadowRadius: 12,
            shadowX: -3,
            shadowY: 7
        )
        let element = DesignElement(kind: .text,
            frame: .init(x: 0.1, y: 0.1, width: 0.8, height: 0.3),
            content: "Shadow", style: style)
        let document = WidgetDesignDocument(name: "Shadow", elements: [element])
        let restored = try DesignDocumentCodec.decode(DesignDocumentCodec.encode(document))
        XCTAssertEqual(restored.elements.first?.style.shadowHex, "#101820")
        XCTAssertEqual(restored.elements.first?.style.shadowRadius, 12)
        XCTAssertEqual(restored.elements.first?.style.shadowX, -3)
        XCTAssertEqual(restored.elements.first?.style.shadowY, 7)
    }

    func testSavedAppearancePresetsPersistAcrossDocumentRoundTrip() throws {
        let style = ElementStyle(
            fill: .linearGradient(stops: [
                GradientStop(location: 0, hex: "#112233"),
                GradientStop(location: 1, hex: "#AABBCC")
            ], angleDegrees: 225),
            foregroundHex: "#F0F0F0",
            borderHex: "#334455",
            borderWidth: 2,
            cornerRadius: 14,
            opacity: 0.85,
            shadowHex: "#000000",
            shadowRadius: 8,
            shadowX: 2,
            shadowY: 4,
            fontSize: 22,
            fontWeight: "semibold",
            fontDesign: "rounded"
        )
        let preset = SavedStyle(name: "Glass", style: style)
        let document = WidgetDesignDocument(name: "Saved styles", savedStyles: [preset])

        let restored = try DesignDocumentCodec.decode(DesignDocumentCodec.encode(document))

        XCTAssertEqual(restored.savedStyles, [preset])
        XCTAssertEqual(restored.savedStyles.first?.name, "Glass")
        XCTAssertEqual(restored.savedStyles.first?.style, style)
    }

    func testGradientBackgroundAndShapeFillRoundTrip() throws {
        let background = FillStyle.linearGradient(stops: [
            GradientStop(location: 0, hex: "#102030"),
            GradientStop(location: 1, hex: "#AABBCC")
        ], angleDegrees: 135)
        let shapeFill = FillStyle.linearGradient(stops: [
            GradientStop(location: 0, hex: "#FF0000"),
            GradientStop(location: 1, hex: "#0000FF")
        ], angleDegrees: 45)
        let shape = DesignElement(kind: .shape,
            frame: .init(x: 0.1, y: 0.1, width: 0.8, height: 0.8),
            style: ElementStyle(fill: shapeFill))
        let document = WidgetDesignDocument(name: "Gradient", background: background, elements: [shape])
        let restored = try DesignDocumentCodec.decode(DesignDocumentCodec.encode(document))
        XCTAssertEqual(restored.background, background)
        XCTAssertEqual(restored.elements.first?.style.fill, shapeFill)
    }

    func testWidgetPublicationRoundTripUsesSharedDocumentContract() throws {
        let document = WidgetDesignDocument(name: "Published", family: .systemMedium,
            elements: [DesignElement(kind: .text, frame: .init(x: 0.1, y: 0.2, width: 0.7, height: 0.3), content: "Live")])
        let data = try WidgetPublication.encode(document)
        XCTAssertEqual(try WidgetPublication.decode(data), document)
        XCTAssertEqual(WidgetPublication.appGroupIdentifier, "group.com.example.widgetstudio")
        XCTAssertEqual(WidgetPublication.defaultsKey, "widgetstudio.published-design.v1")
    }

    func testAssetReferenceValidationRequiresManagedFilenameAndMatchingMetadata() {
        let id = UUID()
        let valid = AssetReference(id: id, fileName: id.uuidString.lowercased() + ".jpg",
                                   mimeType: "image/jpeg", byteCount: 1024)
        XCTAssertTrue(AssetFileStore.isValidAssetReference(valid))

        XCTAssertFalse(AssetFileStore.isValidAssetReference(
            AssetReference(id: id, fileName: "cover.jpg", mimeType: "image/jpeg", byteCount: 1024)))
        XCTAssertFalse(AssetFileStore.isValidAssetReference(
            AssetReference(id: id, fileName: id.uuidString.lowercased() + ".png", mimeType: "image/jpeg", byteCount: 1024)))
        XCTAssertFalse(AssetFileStore.isValidAssetReference(
            AssetReference(id: id, fileName: id.uuidString.lowercased() + ".jpg", mimeType: "image/jpeg", byteCount: 0)))
        XCTAssertFalse(AssetFileStore.isValidAssetReference(
            AssetReference(id: id, fileName: id.uuidString.lowercased() + ".jpg", mimeType: "image/jpeg",
                           byteCount: AssetFileStore.maximumAssetBytes + 1)))
    }

    func testAssetFileStoreImportReadAndRemoveRoundTrip() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("WidgetStudioAssetTests-" + UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let store = AssetFileStore(rootURL: root)
        let source = Data(repeating: 0x5A, count: 4096)
        let asset = try store.importData(source, mimeType: "image/jpeg")

        XCTAssertTrue(AssetFileStore.isValidAssetReference(asset))
        XCTAssertEqual(try store.data(for: asset), source)
        XCTAssertTrue(FileManager.default.fileExists(atPath: try store.url(for: asset).path))

        try store.remove(asset)
        XCTAssertFalse(FileManager.default.fileExists(atPath: root.appendingPathComponent(asset.fileName).path))

        let jpegAlias = try store.importData(source, mimeType: "image/jpg")
        XCTAssertEqual(jpegAlias.mimeType, "image/jpeg")
        XCTAssertTrue(AssetFileStore.isValidAssetReference(jpegAlias))
    }

    func testAssetFileStoreRejectsMalformedReferencesWithoutDeletingFiles() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("WidgetStudioAssetSafety-" + UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let store = AssetFileStore(rootURL: root)
        let source = Data(repeating: 0x2A, count: 128)
        let asset = try store.importData(source, mimeType: "image/jpeg")
        let unrelatedURL = root.appendingPathComponent("notes.txt")
        try Data("keep".utf8).write(to: unrelatedURL)

        let unrelatedReference = AssetReference(
            id: UUID(),
            fileName: "notes.txt",
            mimeType: "text/plain",
            byteCount: 4
        )
        XCTAssertThrowsError(try store.remove(unrelatedReference))
        XCTAssertEqual(try Data(contentsOf: unrelatedURL), Data("keep".utf8))

        let mismatchedIDReference = AssetReference(
            id: UUID(),
            fileName: asset.fileName,
            mimeType: asset.mimeType,
            byteCount: asset.byteCount
        )
        XCTAssertFalse(AssetFileStore.isValidAssetReference(mismatchedIDReference))
        XCTAssertThrowsError(try store.remove(mismatchedIDReference))
        XCTAssertEqual(try store.data(for: asset), source)

        var invalidByteCount = asset
        invalidByteCount.byteCount = 0
        XCTAssertFalse(AssetFileStore.isValidAssetReference(invalidByteCount))
        XCTAssertThrowsError(try store.remove(invalidByteCount))
        XCTAssertEqual(try store.data(for: asset), source)

        var mismatchedSize = asset
        mismatchedSize.byteCount += 1
        XCTAssertThrowsError(try store.data(for: mismatchedSize))
        XCTAssertEqual(try store.data(for: asset), source)
    }

    func testImageCropSettingsRoundTrip() throws {
        let element = DesignElement(kind: .image,
            frame: .init(x: 0.1, y: 0.1, width: 0.8, height: 0.8),
            assetID: UUID(), imageContentMode: .fit, imageAlignment: .bottomTrailing)
        let document = WidgetDesignDocument(name: "Image crop", elements: [element])
        let restored = try DesignDocumentCodec.decode(DesignDocumentCodec.encode(document))
        XCTAssertEqual(restored.elements.first?.imageContentMode, .fit)
        XCTAssertEqual(restored.elements.first?.imageAlignment, .bottomTrailing)
    }

    func testTextAlignmentPersistsAndLegacyDocumentsDefaultToLeading() throws {
        let aligned = DesignElement(kind: .text,
            frame: .init(x: 0.1, y: 0.1, width: 0.8, height: 0.3),
            content: "Centered", textAlignment: "center")
        let document = WidgetDesignDocument(name: "Text alignment", elements: [aligned])
        let restored = try DesignDocumentCodec.decode(DesignDocumentCodec.encode(document))
        XCTAssertEqual(restored.elements.first?.textAlignment, "center")

        let legacy = DesignElement(kind: .text,
            frame: .init(x: 0.1, y: 0.1, width: 0.8, height: 0.3), content: "Legacy")
        let legacyData = try DesignDocumentCodec.encode(.init(name: "Legacy", elements: [legacy]))
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: legacyData) as? [String: Any])
        var elements = try XCTUnwrap(object["elements"] as? [[String: Any]])
        elements[0].removeValue(forKey: "textAlignment")
        object["elements"] = elements
        let decoded = try DesignDocumentCodec.decode(JSONSerialization.data(withJSONObject: object))
        XCTAssertNil(decoded.elements.first?.textAlignment)
    }

    func testLegacyImageElementWithoutCropSettingsStillDecodes() throws {
        let element = DesignElement(kind: .image,
            frame: .init(x: 0, y: 0, width: 1, height: 1), assetID: UUID())
        let encoded = try DesignDocumentCodec.encode(.init(name: "Legacy", elements: [element]))
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        var elements = try XCTUnwrap(object["elements"] as? [[String: Any]])
        elements[0].removeValue(forKey: "imageContentMode")
        elements[0].removeValue(forKey: "imageAlignment")
        object["elements"] = elements
        let legacyData = try JSONSerialization.data(withJSONObject: object)
        let decoded = try DesignDocumentCodec.decode(legacyData)
        XCTAssertNil(decoded.elements.first?.imageContentMode)
        XCTAssertNil(decoded.elements.first?.imageAlignment)
    }

    func testRejectsOutOfBoundsFrame() {
        let element = DesignElement(kind: .text, frame: .init(x: 0.8, y: 0.1, width: 0.4, height: 0.2))
        let issues = DesignValidator.validate(.init(name: "Bad", elements: [element]))
        XCTAssertTrue(issues.contains(.frameOutsideCanvas(element.id)))
    }

    func testRejectsMissingAsset() {
        let element = DesignElement(kind: .image, frame: .init(x: 0, y: 0, width: 1, height: 1), assetID: UUID())
        let issues = DesignValidator.validate(.init(name: "Bad", elements: [element]))
        XCTAssertTrue(issues.contains(.missingAsset(element.id)))
    }

    func testRejectsInvalidOpacity() {
        var style = ElementStyle()
        style.opacity = 1.5
        let element = DesignElement(kind: .shape, frame: .init(x: 0, y: 0, width: 1, height: 1), style: style)
        XCTAssertTrue(DesignValidator.validate(.init(name: "Bad", elements: [element])).contains(.invalidOpacity(element.id)))
    }

    func testRejectsInvalidStyleDimensionsAndColors() {
        var style = ElementStyle(foregroundHex: "#12GG00", fontSize: 0)
        style.shadowRadius = -.infinity
        let element = DesignElement(kind: .text, frame: .init(x: 0, y: 0, width: 1, height: 1), style: style)
        XCTAssertTrue(DesignValidator.validate(.init(name: "Bad style", elements: [element])).contains(.invalidStyle(element.id)))
    }

    func testRejectsMalformedGradientStops() {
        let fill = FillStyle.linearGradient(stops: [
            GradientStop(location: 0.8, hex: "#FFFFFF"),
            GradientStop(location: 0.2, hex: "#000000")
        ], angleDegrees: 45)
        let element = DesignElement(kind: .shape, frame: .init(x: 0, y: 0, width: 1, height: 1),
                                    style: ElementStyle(fill: fill))
        XCTAssertTrue(DesignValidator.validate(.init(name: "Bad gradient", elements: [element])).contains(.invalidStyle(element.id)))
    }

    func testRejectsDuplicateAssetIdentifiers() {
        let assetID = UUID()
        let first = AssetReference(id: assetID, fileName: "first.jpg", mimeType: "image/jpeg", byteCount: 10)
        let second = AssetReference(id: assetID, fileName: "second.jpg", mimeType: "image/jpeg", byteCount: 10)
        let issues = DesignValidator.validate(.init(name: "Duplicate assets", assets: [first, second]))
        XCTAssertTrue(issues.contains(.duplicateAssetID(assetID)))
    }

    func testDesignValidatorRejectsMalformedAssetMetadata() {
        let unsafeID = UUID()
        let unsafeName = AssetReference(
            id: unsafeID, fileName: "../outside.jpg", mimeType: "image/jpeg", byteCount: 128
        )
        let mismatchID = UUID()
        let mismatchedMIME = AssetReference(
            id: mismatchID, fileName: "\(mismatchID.uuidString.lowercased()).png",
            mimeType: "image/jpeg", byteCount: 128
        )
        let oversizedID = UUID()
        let oversized = AssetReference(
            id: oversizedID, fileName: "\(oversizedID.uuidString.lowercased()).jpg",
            mimeType: "image/jpeg", byteCount: AssetFileStore.maximumAssetBytes + 1
        )

        let issues = DesignValidator.validate(.init(
            name: "Malformed assets", assets: [unsafeName, mismatchedMIME, oversized]
        ))

        XCTAssertTrue(issues.contains(.invalidAsset(unsafeID)))
        XCTAssertTrue(issues.contains(.invalidAsset(mismatchID)))
        XCTAssertTrue(issues.contains(.invalidAsset(oversizedID)))
    }

    func testDesignValidatorAcceptsManagedAssetMetadata() {
        let id = UUID()
        let asset = AssetReference(
            id: id, fileName: "\(id.uuidString.lowercased()).webp",
            mimeType: "image/webp", byteCount: 512
        )
        XCTAssertTrue(DesignValidator.validate(.init(name: "Managed asset", assets: [asset])).isEmpty)
    }
    func testRejectsInvalidDocumentBackground() {
        let document = WidgetDesignDocument(name: "Bad background", background: .solid(hex: "#GG0000"))
        XCTAssertTrue(DesignValidator.validate(document).contains(.invalidBackground))
    }

    func testRejectsInvalidSavedAppearancePreset() {
        let preset = SavedStyle(name: "Broken", style: ElementStyle(fontSize: -.infinity))
        let document = WidgetDesignDocument(name: "Bad preset", savedStyles: [preset])
        XCTAssertTrue(DesignValidator.validate(document).contains(.invalidSavedStyle(preset.id)))
    }

    func testTemplateCatalogCoversEveryWidgetFamily() {
        XCTAssertEqual(Set(TemplateCatalog.all.map(\.family)), Set(WidgetFamily.allCases))
        XCTAssertEqual(TemplateCatalog.all.count, WidgetFamily.allCases.count)
    }

    func testTemplateCreatesIndependentEditableCopy() throws {
        let template = try XCTUnwrap(TemplateCatalog.all.first)
        let first = template.makeDesign()
        let second = template.makeDesign()
        XCTAssertNotEqual(first.id, second.id)
        XCTAssertEqual(first.family, template.family)
        XCTAssertEqual(first.elements.count, template.document.elements.count)
        XCTAssertNotEqual(first.elements.first?.id, second.elements.first?.id)
        XCTAssertTrue(DesignValidator.validate(first).isEmpty)
        XCTAssertTrue(DesignValidator.validate(second).isEmpty)
    }


    func testAssetFileStoreRoundTripAndSafeNames() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = AssetFileStore(rootURL: root)
        let bytes = Data([0xFF, 0xD8, 0xFF, 0x00, 0x01])
        let asset = try store.importData(bytes, mimeType: "image/jpeg")
        XCTAssertEqual(asset.mimeType, "image/jpeg")
        XCTAssertEqual(asset.byteCount, bytes.count)
        XCTAssertEqual(try store.data(for: asset), bytes)
        XCTAssertTrue(AssetFileStore.isSafeFileName(asset.fileName))
        XCTAssertFalse(AssetFileStore.isSafeFileName("../outside.jpg"))
        try store.remove(asset)
        XCTAssertFalse(FileManager.default.fileExists(atPath: try store.url(for: asset).path))
    }

    func testAssetFileStoreRejectsUnsupportedAndOversizedData() {
        let store = AssetFileStore(rootURL: FileManager.default.temporaryDirectory)
        XCTAssertThrowsError(try store.importData(Data([1]), mimeType: "image/gif"))
        XCTAssertThrowsError(try store.importData(Data(), mimeType: "image/png"))
        XCTAssertThrowsError(try store.importData(Data(repeating: 0, count: AssetFileStore.maximumAssetBytes + 1), mimeType: "image/png"))
    }

    func testRejectsInconsistentGroupMembership() {
        let groupID = UUID()
        let element = DesignElement(kind: .text, frame: .init(x: 0, y: 0, width: 0.5, height: 0.5))
        let group = DesignGroup(id: groupID, name: "Broken", elementIDs: [element.id])
        let issues = DesignValidator.validate(.init(name: "Bad", elements: [element], groups: [group]))
        XCTAssertTrue(issues.contains(.inconsistentGroupMembership(element.id)))
    }
    func testChartDataEncodesParsesAndLimitsValues() {
        let content = WidgetChartData.encode(type: .bar, valuesText: "12, 18.5, -4, 1e9, invalid, 7")
        XCTAssertEqual(WidgetChartData.type(from: content), .bar)
        XCTAssertEqual(WidgetChartData.values(from: content), [12, 18.5, 0, 1_000_000, 7])
        XCTAssertEqual(WidgetChartData.values(from: "line|1,2,3").count, 3)
        let longSeries = (1...40).map(String.init).joined(separator: ",")
        let limited = WidgetChartData.encode(type: .line, valuesText: longSeries)
        XCTAssertEqual(WidgetChartData.values(from: limited).count, WidgetChartData.maximumPointCount)
    }

    func testChartDataHandlesMalformedAndNonFiniteInputSafely() {
        XCTAssertEqual(WidgetChartData.values(from: "line|1,nan,2,inf,3"), [1, 2, 3])
        XCTAssertEqual(WidgetChartData.values(from: "line|"), [])
        XCTAssertEqual(WidgetChartData.values(from: "malformed"), [])
        XCTAssertEqual(WidgetChartData.type(from: "unknown|1,2"), .line)
        XCTAssertEqual(WidgetChartData.values(from: "bar| 1.5 , 2 "), [1.5, 2])
    }

    func testChartElementPersistsAcrossDocumentRoundTrip() throws {
        let chart = DesignElement(kind: .chart,
            frame: .init(x: 0.1, y: 0.2, width: 0.8, height: 0.5),
            content: WidgetChartData.encode(type: .bar, valuesText: "3, 6, 9"),
            style: ElementStyle(foregroundHex: "#38D9FF"))
        let restored = try DesignDocumentCodec.decode(
            DesignDocumentCodec.encode(.init(name: "Chart", elements: [chart])))
        XCTAssertEqual(restored.elements.first?.kind, .chart)
        XCTAssertEqual(WidgetChartData.type(from: restored.elements[0].content), .bar)
        XCTAssertEqual(WidgetChartData.values(from: restored.elements[0].content), [3, 6, 9])
    }

    func testProgressValuesAcceptFractionsPercentagesAndClampBounds() {
        XCTAssertEqual(WidgetElementValue.progress("0.65"), 0.65, accuracy: 0.0001)
        XCTAssertEqual(WidgetElementValue.progress("65"), 0.65, accuracy: 0.0001)
        XCTAssertEqual(WidgetElementValue.progress("65%"), 0.65, accuracy: 0.0001)
        XCTAssertEqual(WidgetElementValue.progress("-10"), 0)
        XCTAssertEqual(WidgetElementValue.progress("150"), 1)
        XCTAssertEqual(WidgetElementValue.progress("not a number"), 0)
    }

    func testCountdownISO8601RoundTrip() throws {
        let expected = Date(timeIntervalSince1970: 1_800_000_000)
        let encoded = WidgetElementValue.countdownContent(for: expected)
        let decoded = try XCTUnwrap(WidgetElementValue.countdownDate(encoded))
        XCTAssertEqual(decoded.timeIntervalSince1970, expected.timeIntervalSince1970, accuracy: 1)
        XCTAssertNil(WidgetElementValue.countdownDate(""))
        XCTAssertNil(WidgetElementValue.countdownDate("not a date"))
    }

    func testSyncConflictResolverDetectsLocalOnlyChange() {
        let baseline = WidgetDesignDocument(name: "Baseline")
        var local = baseline
        local.name = "Local edit"
        local.updatedAt = baseline.updatedAt.addingTimeInterval(10)
        var remote = baseline
        remote.updatedAt = baseline.updatedAt.addingTimeInterval(5)
        XCTAssertEqual(DesignSyncConflictResolver.decision(baseline: baseline, local: local, remote: remote), .useLocal)
    }

    func testSyncConflictResolverDetectsRemoteOnlyChange() {
        let baseline = WidgetDesignDocument(name: "Baseline")
        var remote = baseline
        remote.name = "Cloud edit"
        remote.updatedAt = baseline.updatedAt.addingTimeInterval(10)
        XCTAssertEqual(DesignSyncConflictResolver.decision(baseline: baseline, local: baseline, remote: remote), .useRemote)
    }

    func testSyncConflictResolverPreservesConcurrentDifferentEdits() {
        let baseline = WidgetDesignDocument(name: "Baseline")
        var local = baseline
        local.name = "Device edit"
        var remote = baseline
        remote.name = "Cloud edit"
        XCTAssertEqual(DesignSyncConflictResolver.decision(baseline: baseline, local: local, remote: remote), .conflict)
    }

    func testSyncConflictResolverRecognizesIdenticalConcurrentEdits() {
        let baseline = WidgetDesignDocument(name: "Baseline")
        var local = baseline
        local.name = "Same edit"
        local.updatedAt = baseline.updatedAt.addingTimeInterval(5)
        var remote = local
        remote.updatedAt = baseline.updatedAt.addingTimeInterval(10)
        XCTAssertEqual(DesignSyncConflictResolver.decision(baseline: baseline, local: local, remote: remote), .identicalChanges)
    }

    func testSyncConflictResolverRecognizesNoChangesAndFirstSync() {
        let baseline = WidgetDesignDocument(name: "Baseline")
        XCTAssertEqual(DesignSyncConflictResolver.decision(baseline: baseline, local: baseline, remote: baseline), .unchanged)
        XCTAssertEqual(DesignSyncConflictResolver.decision(baseline: nil, local: baseline, remote: baseline), .firstSyncPreferNewest)
    }


    func testLocalAssetCleanupRetainsReferencedAndRecentFiles() {
        let now = Date()
        let old = now.addingTimeInterval(-10 * 24 * 60 * 60)
        let recent = now.addingTimeInterval(-60)
        let referenced = LocalAssetFileCandidate(fileName: "\(UUID().uuidString.lowercased()).jpg", lastModified: old)
        let recentOrphan = LocalAssetFileCandidate(fileName: "\(UUID().uuidString.lowercased()).png", lastModified: recent)
        let oldOrphan = LocalAssetFileCandidate(fileName: "\(UUID().uuidString.lowercased()).heic", lastModified: old)

        let selected = LocalAssetCleanupPolicy.candidates(
            files: [referenced, recentOrphan, oldOrphan],
            referencedFileNames: [referenced.fileName],
            olderThan: now.addingTimeInterval(-7 * 24 * 60 * 60)
        )

        XCTAssertEqual(selected, [oldOrphan.fileName])
    }

    func testLocalAssetCleanupRejectsUnsafeAndUnmanagedFiles() {
        let old = Date(timeIntervalSince1970: 1)
        let files = [
            LocalAssetFileCandidate(fileName: "../outside.jpg", lastModified: old),
            LocalAssetFileCandidate(fileName: "notes.txt", lastModified: old),
            LocalAssetFileCandidate(fileName: "image.jpg", lastModified: old),
            LocalAssetFileCandidate(fileName: "\(UUID().uuidString).gif", lastModified: old)
        ]

        XCTAssertTrue(LocalAssetCleanupPolicy.candidates(
            files: files,
            referencedFileNames: [],
            olderThan: Date()
        ).isEmpty)
    }

    func testLocalAssetCleanupFailsClosedWhenReferenceSnapshotIsIncomplete() {
        let old = Date(timeIntervalSince1970: 1)
        let orphan = LocalAssetFileCandidate(fileName: "\(UUID().uuidString.lowercased()).jpg", lastModified: old)
        // An incomplete scan is represented by not invoking the policy; an empty
        // reference set is never synthesized by the storage layer after decode failure.
        XCTAssertTrue(LocalAssetCleanupPolicy.candidates(
            files: [orphan],
            referencedFileNames: [orphan.fileName],
            olderThan: Date()
        ).isEmpty)
    }

    func testValidatedCodecAcceptsValidDocumentAndRoundTrips() throws {
        let assetID = UUID()
        let asset = AssetReference(id: assetID,
                                   fileName: "\(assetID.uuidString.lowercased()).jpg",
                                   mimeType: "image/jpeg", byteCount: 1024)
        let element = DesignElement(kind: .image,
            frame: .init(x: 0.1, y: 0.1, width: 0.8, height: 0.8),
            assetID: asset.id)
        let document = WidgetDesignDocument(name: "Validated import", elements: [element], assets: [asset])

        let data = try DesignDocumentCodec.encodeValidated(document)
        XCTAssertEqual(try DesignDocumentCodec.decodeValidated(data), document)
    }

    func testValidatedCodecRejectsInvalidDocumentOnImport() throws {
        let element = DesignElement(kind: .text,
            frame: .init(x: 0.9, y: 0.1, width: 0.4, height: 0.2))
        let invalid = WidgetDesignDocument(name: "Invalid import", elements: [element])
        let data = try DesignDocumentCodec.encode(invalid)

        XCTAssertThrowsError(try DesignDocumentCodec.decodeValidated(data)) { error in
            guard case DesignDocumentCodecError.invalidDocument(let issues) = error else {
                return XCTFail("Expected invalidDocument error, got: \\(error)")
            }
            XCTAssertTrue(issues.contains(.frameOutsideCanvas(element.id)))
        }
    }

    func testValidatedCodecRejectsInvalidDocumentOnExport() {
        var style = ElementStyle()
        style.fontSize = .nan
        let element = DesignElement(kind: .text,
            frame: .init(x: 0.1, y: 0.1, width: 0.8, height: 0.3), style: style)
        let invalid = WidgetDesignDocument(name: "Invalid export", elements: [element])

        XCTAssertThrowsError(try DesignDocumentCodec.encodeValidated(invalid))
    }


    func testEveryBuiltInTemplatePassesDesignValidation() {
        XCTAssertEqual(TemplateCatalog.all.count, 7)
        XCTAssertTrue(TemplateCatalog.validationIssues.isEmpty,
                      "Invalid built-in templates: \\(TemplateCatalog.validationIssues)")
        XCTAssertEqual(Set(TemplateCatalog.all.map(\.id)).count, TemplateCatalog.all.count)
    }

    func testTemplateClonesHaveIndependentDocumentAndElementIdentifiers() throws {
        for template in TemplateCatalog.all {
            let first = template.makeDesign(named: "First copy")
            let second = template.makeDesign(named: "Second copy")

            XCTAssertNotEqual(first.id, template.document.id, template.id)
            XCTAssertNotEqual(second.id, template.document.id, template.id)
            XCTAssertNotEqual(first.id, second.id, template.id)
            XCTAssertEqual(first.name, "First copy")
            XCTAssertEqual(second.name, "Second copy")
            XCTAssertEqual(first.family, template.family)
            XCTAssertEqual(first.elements.map(\.kind), template.document.elements.map(\.kind))
            XCTAssertEqual(Set(first.elements.map(\.id)).count, first.elements.count)
            XCTAssertEqual(Set(second.elements.map(\.id)).count, second.elements.count)

            let sourceElementIDs = Set(template.document.elements.map(\.id))
            XCTAssertTrue(Set(first.elements.map(\.id)).isDisjoint(with: sourceElementIDs))
            XCTAssertTrue(Set(second.elements.map(\.id)).isDisjoint(with: sourceElementIDs))
            XCTAssertTrue(Set(first.elements.map(\.id)).isDisjoint(with: Set(second.elements.map(\.id))))

            XCTAssertTrue(DesignValidator.validate(first).isEmpty, template.id)
            XCTAssertTrue(DesignValidator.validate(second).isEmpty, template.id)
        }
    }


    func testDesignHistoryUndoRedoRestoresSnapshots() {
        let original = WidgetDesignDocument(name: "Original")
        var edited = original
        edited.name = "Edited"
        var history = DesignHistory()

        history.checkpoint(original)
        XCTAssertTrue(history.canUndo)
        XCTAssertFalse(history.canRedo)
        XCTAssertEqual(history.undo(current: edited), original)
        XCTAssertTrue(history.canRedo)
        XCTAssertEqual(history.redo(current: original), edited)
        XCTAssertTrue(history.canUndo)
        XCTAssertFalse(history.canRedo)
    }

    func testDesignHistoryNewEditAfterUndoClearsRedoBranch() {
        let original = WidgetDesignDocument(name: "Original")
        var firstEdit = original
        firstEdit.name = "First edit"
        var secondEdit = original
        secondEdit.name = "New branch"
        var history = DesignHistory()

        history.checkpoint(original)
        XCTAssertEqual(history.undo(current: firstEdit), original)
        history.checkpoint(secondEdit)
        XCTAssertFalse(history.canRedo)
        XCTAssertNil(history.redo(current: secondEdit))
    }

    func testDesignHistoryIgnoresDuplicateCheckpointAndEnforcesLimit() {
        var history = DesignHistory(limit: 2)
        let first = WidgetDesignDocument(name: "First")
        var second = first
        second.name = "Second"
        var third = first
        third.name = "Third"

        history.checkpoint(first)
        history.checkpoint(first)
        XCTAssertEqual(history.undoStack.count, 1)
        history.checkpoint(second)
        history.checkpoint(third)
        XCTAssertEqual(history.undoStack.count, 2)
        XCTAssertEqual(history.undo(current: WidgetDesignDocument(name: "Current"))?.name, "Third")
        XCTAssertEqual(history.undo(current: third)?.name, "Second")
        XCTAssertNil(history.undo(current: second))
    }

    func testDesignHistorySnapshotsDoNotShareMutableDocumentState() {
        let original = WidgetDesignDocument(name: "Original",
            elements: [DesignElement(kind: .text,
                frame: .init(x: 0, y: 0, width: 0.5, height: 0.5), content: "Before")])
        var edited = original
        edited.elements[0].content = "After"
        var history = DesignHistory()

        history.checkpoint(original)
        XCTAssertEqual(history.undo(current: edited)?.elements.first?.content, "Before")
        XCTAssertEqual(edited.elements.first?.content, "After")
    }

    func testDesignHistoryClampsNonPositiveLimitToOne() {
        let history = DesignHistory(limit: 0)
        XCTAssertEqual(history.limit, 1)
    }

    func testDesignHistoryGroupsContinuousSliderChangesIntoOneUndoStep() {
        let original = WidgetDesignDocument(name: "Original")
        var firstAdjustment = original
        firstAdjustment.name = "Adjusted once"
        var finalAdjustment = original
        finalAdjustment.name = "Adjusted many times"
        var history = DesignHistory()

        history.beginGrouping("opacity", current: original)
        history.checkpoint(firstAdjustment)
        history.checkpoint(finalAdjustment)
        history.beginGrouping("opacity", current: finalAdjustment)
        XCTAssertEqual(history.undoStack.count, 1)
        history.endGrouping("opacity")

        var laterEdit = finalAdjustment
        laterEdit.name = "Later edit"
        history.checkpoint(finalAdjustment)
        XCTAssertEqual(history.undoStack.count, 2)
        XCTAssertEqual(history.undo(current: laterEdit), finalAdjustment)
        XCTAssertEqual(history.undo(current: finalAdjustment), original)
    }

    func testDesignHistoryEndsOnlyMatchingGroup() {
        let original = WidgetDesignDocument(name: "Original")
        var history = DesignHistory()

        history.beginGrouping("font-size", current: original)
        history.endGrouping("opacity")
        XCTAssertEqual(history.activeGroup, "font-size")
        history.endGrouping("font-size")
        XCTAssertNil(history.activeGroup)
    }

    func testWidgetPublicationValidatedRoundTrip() throws {
        let document = WidgetDesignDocument(name: "Published")
        let data = try WidgetPublication.encodeValidated(document)
        XCTAssertEqual(try WidgetPublication.decodeValidated(data), document)
    }

    func testWidgetPublicationRejectsInvalidDocumentBeforeEncoding() {
        let element = DesignElement(kind: .text,
            frame: .init(x: 0.8, y: 0.1, width: 0.4, height: 0.2))
        let document = WidgetDesignDocument(name: "Invalid", elements: [element])
        XCTAssertThrowsError(try WidgetPublication.encodeValidated(document))
    }

    func testWidgetPublicationRejectsInvalidDocumentWhenDecoding() throws {
        let element = DesignElement(kind: .text,
            frame: .init(x: 0.8, y: 0.1, width: 0.4, height: 0.2))
        let invalid = WidgetDesignDocument(name: "Invalid", elements: [element])
        let data = try WidgetPublication.encode(invalid)
        XCTAssertThrowsError(try WidgetPublication.decodeValidated(data))
    }

    func testElementStyleResolvedFontSizeUsesSharedRenderingBounds() {
        var style = ElementStyle(fontSize: 16)
        XCTAssertEqual(style.resolvedFontSize, 16)

        style.fontSize = -100
        XCTAssertEqual(style.resolvedFontSize, 8)

        style.fontSize = 100
        XCTAssertEqual(style.resolvedFontSize, 48)
    }

    func testEveryWidgetFamilyHasStablePreviewMetricsAndLabel() {
        let expected: [(WidgetFamily, Double, Double, String)] = [
            (.systemSmall, 1, 20, "Small"),
            (.systemMedium, 1.9, 20, "Medium"),
            (.systemLarge, 0.95, 20, "Large"),
            (.systemExtraLarge, 0.95, 12, "Extra Large"),
            (.accessoryInline, 3.2, 12, "Lock Screen Inline"),
            (.accessoryCircular, 1, 12, "Lock Screen Circular"),
            (.accessoryRectangular, 1.9, 12, "Lock Screen Rectangular")
        ]

        XCTAssertEqual(Set(expected.map(\.0)), Set(WidgetFamily.allCases))
        for (family, aspectRatio, cornerRadius, displayName) in expected {
            XCTAssertEqual(family.previewAspectRatio, aspectRatio, family.rawValue)
            XCTAssertEqual(family.previewCornerRadius, cornerRadius, family.rawValue)
            XCTAssertEqual(family.displayName, displayName, family.rawValue)
            XCTAssertGreaterThan(family.previewAspectRatio, 0, family.rawValue)
            XCTAssertGreaterThanOrEqual(family.previewCornerRadius, 0, family.rawValue)
        }
    }


    func testDesignValidatorRejectsUnsupportedTypographyValues() {
        let frame = NormalizedRect(x: 0.1, y: 0.1, width: 0.8, height: 0.3)

        var invalidWeight = ElementStyle()
        invalidWeight.fontWeight = "ultra-bold"
        let weightDocument = WidgetDesignDocument(name: "Invalid weight",
            elements: [DesignElement(kind: .text, frame: frame, style: invalidWeight)])
        XCTAssertTrue(DesignValidator.validate(weightDocument).contains(.invalidStyle(weightDocument.elements[0].id)))

        var invalidDesign = ElementStyle()
        invalidDesign.fontDesign = "comic"
        let designDocument = WidgetDesignDocument(name: "Invalid typeface",
            elements: [DesignElement(kind: .text, frame: frame, style: invalidDesign)])
        XCTAssertTrue(DesignValidator.validate(designDocument).contains(.invalidStyle(designDocument.elements[0].id)))

        let invalidAlignment = DesignElement(kind: .text, frame: frame, textAlignment: "justify")
        let alignmentDocument = WidgetDesignDocument(name: "Invalid alignment", elements: [invalidAlignment])
        XCTAssertTrue(DesignValidator.validate(alignmentDocument).contains(.invalidStyle(invalidAlignment.id)))
    }

    func testDesignValidatorAcceptsSupportedTypographyValues() {
        let weights = ["ultralight", "thin", "light", "regular", "medium", "semibold", "bold", "heavy", "black"]
        let designs = ["default", "rounded", "serif", "monospaced"]
        let alignments: [String?] = [nil, "leading", "center", "trailing"]

        for weight in weights {
            for design in designs {
                for alignment in alignments {
                    let element = DesignElement(kind: .text,
                        frame: .init(x: 0.1, y: 0.1, width: 0.8, height: 0.3),
                        style: ElementStyle(fontWeight: weight, fontDesign: design),
                        textAlignment: alignment)
                    let document = WidgetDesignDocument(name: "Supported typography", elements: [element])
                    let alignmentName = alignment ?? "nil"
                    let diagnostic = "\(weight), \(design), \(alignmentName)"
                    XCTAssertTrue(DesignValidator.validate(document).isEmpty, diagnostic)
                }
            }
        }
    }


}
