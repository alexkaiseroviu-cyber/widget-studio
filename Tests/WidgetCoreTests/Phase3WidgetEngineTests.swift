import XCTest
@testable import WidgetCore

final class Phase3WidgetEngineTests: XCTestCase {
    func testPublicationRoundTripPreservesDocument() throws {
        let document = WidgetDesignDocument(
            name: "Phase 3 Test",
            elements: [
                DesignElement(kind: .text, frame: .init(x: 0.1, y: 0.1, width: 0.8, height: 0.2),
                              content: "Native widget", style: ElementStyle(fontSize: 18))
            ]
        )
        let encoded = try WidgetPublication.encodeValidated(document)
        let decoded = try WidgetPublication.decodeValidated(encoded)
        XCTAssertEqual(decoded.id, document.id)
        XCTAssertEqual(decoded.name, document.name)
        XCTAssertEqual(decoded.elements.count, 1)
        XCTAssertEqual(decoded.elements[0].content, "Native widget")
    }

    func testAllSevenFamiliesAreSupported() {
        let families = WidgetFamily.allCases
        XCTAssertEqual(families.count, 7)
        XCTAssertTrue(families.contains(.systemSmall))
        XCTAssertTrue(families.contains(.systemMedium))
        XCTAssertTrue(families.contains(.systemLarge))
        XCTAssertTrue(families.contains(.systemExtraLarge))
        XCTAssertTrue(families.contains(.accessoryInline))
        XCTAssertTrue(families.contains(.accessoryCircular))
        XCTAssertTrue(families.contains(.accessoryRectangular))
    }

    func testMissingDocumentDecodesSafely() throws {
        let invalid = Data("not a document".utf8)
        XCTAssertThrowsError(try WidgetPublication.decodeValidated(invalid))
    }

    func testDeepLinkURLFormat() {
        let id = UUID()
        let urlString = "widgetstudio://design/\(id.uuidString)"
        let url = URL(string: urlString)
        XCTAssertNotNil(url)
        XCTAssertEqual(url?.scheme, "widgetstudio")
        XCTAssertEqual(url?.host, "design")
        XCTAssertEqual(url?.pathComponents.last, id.uuidString)
    }
}
