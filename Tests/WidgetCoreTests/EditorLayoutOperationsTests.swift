import XCTest
@testable import WidgetCore

final class EditorLayoutOperationsTests: XCTestCase {
    func testAlignLeftPreservesSizeAndUnselectedElements() {
        let a = element(x: 0.1, y: 0.2, width: 0.2, height: 0.2)
        let b = element(x: 0.5, y: 0.4, width: 0.3, height: 0.1)
        let untouched = element(x: 0.7, y: 0.7, width: 0.1, height: 0.1)

        let result = EditorLayoutOperations.align([a, b, untouched], ids: [a.id, b.id], to: .left)

        XCTAssertEqual(result[0].frame.x, 0.1, accuracy: 0.0001)
        XCTAssertEqual(result[1].frame.x, 0.1, accuracy: 0.0001)
        XCTAssertEqual(result[1].frame.width, b.frame.width, accuracy: 0.0001)
        XCTAssertEqual(result[2], untouched)
    }

    func testAlignCentersUseAverageCenterAndClampToCanvas() {
        let a = element(x: 0.05, y: 0.1, width: 0.2, height: 0.2)
        let b = element(x: 0.8, y: 0.6, width: 0.3, height: 0.2)

        let result = EditorLayoutOperations.align([a, b], ids: [a.id, b.id], to: .horizontalCenter)

        XCTAssertEqual(result[0].frame.x + result[0].frame.width / 2, 0.575, accuracy: 0.0001)
        XCTAssertLessThanOrEqual(result[1].frame.x + result[1].frame.width, 1)
    }

    func testDistributeHorizontallyCreatesEqualGaps() {
        let a = element(x: 0.1, y: 0.1, width: 0.1, height: 0.1)
        let b = element(x: 0.4, y: 0.2, width: 0.2, height: 0.1)
        let c = element(x: 0.8, y: 0.3, width: 0.1, height: 0.1)

        let result = EditorLayoutOperations.distribute([c, a, b], ids: [a.id, b.id, c.id], along: .horizontal)
            .sorted { $0.frame.x < $1.frame.x }
        let gapOne = result[1].frame.x - (result[0].frame.x + result[0].frame.width)
        let gapTwo = result[2].frame.x - (result[1].frame.x + result[1].frame.width)

        XCTAssertEqual(gapOne, gapTwo, accuracy: 0.0001)
    }

    func testCenterAlignmentKeepsAllElementsAlignedWhenBoundingCenterWouldOverflow() {
        let wide = element(x: 0.02, y: 0.1, width: 0.8, height: 0.2)
        let narrow = element(x: 0.94, y: 0.5, width: 0.08, height: 0.2)

        let horizontal = EditorLayoutOperations.align(
            [wide, narrow], ids: [wide.id, narrow.id], to: .horizontalCenter
        )
        let wideCenter = horizontal[0].frame.x + horizontal[0].frame.width / 2
        let narrowCenter = horizontal[1].frame.x + horizontal[1].frame.width / 2
        XCTAssertEqual(wideCenter, narrowCenter, accuracy: 0.0001)
        XCTAssertLessThanOrEqual(horizontal[0].frame.x + horizontal[0].frame.width, 1)
        XCTAssertLessThanOrEqual(horizontal[1].frame.x + horizontal[1].frame.width, 1)

        let verticalWide = element(x: 0.1, y: 0.02, width: 0.2, height: 0.8)
        let verticalNarrow = element(x: 0.5, y: 0.94, width: 0.2, height: 0.08)
        let vertical = EditorLayoutOperations.align(
            [verticalWide, verticalNarrow],
            ids: [verticalWide.id, verticalNarrow.id],
            to: .verticalCenter
        )
        let wideVerticalCenter = vertical[0].frame.y + vertical[0].frame.height / 2
        let narrowVerticalCenter = vertical[1].frame.y + vertical[1].frame.height / 2
        XCTAssertEqual(wideVerticalCenter, narrowVerticalCenter, accuracy: 0.0001)
        XCTAssertLessThanOrEqual(vertical[0].frame.y + vertical[0].frame.height, 1)
        XCTAssertLessThanOrEqual(vertical[1].frame.y + vertical[1].frame.height, 1)
    }

    func testDistributionRequiresThreeElements() {
        let a = element(x: 0.1, y: 0.1, width: 0.1, height: 0.1)
        let b = element(x: 0.6, y: 0.1, width: 0.1, height: 0.1)

        XCTAssertEqual(
            EditorLayoutOperations.distribute([a, b], ids: [a.id, b.id], along: .horizontal),
            [a, b]
        )
    }

    func testAlignmentRequiresTwoElements() {
        let a = element(x: 0.3, y: 0.3, width: 0.2, height: 0.2)
        XCTAssertEqual(
            EditorLayoutOperations.align([a], ids: [a.id], to: .right),
            [a]
        )
    }

    private func element(x: Double, y: Double, width: Double, height: Double) -> DesignElement {
        DesignElement(
            kind: .shape,
            frame: .init(x: x, y: y, width: width, height: height)
        )
    }
}
