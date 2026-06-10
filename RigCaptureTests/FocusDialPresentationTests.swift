import XCTest
@testable import RigCapture

final class FocusDialPresentationTests: XCTestCase {
    func testSnapsAndClampsLensPositionValues() {
        XCTAssertEqual(FocusDialValue.snapped(-0.2), 0)
        XCTAssertEqual(FocusDialValue.snapped(0.804), 0.8)
        XCTAssertEqual(FocusDialValue.snapped(1.2), 1)
    }

    func testFormatsLensPositionWithTwoDecimals() {
        XCTAssertEqual(FocusDialValue.formatted(0.8), "0.80")
        XCTAssertEqual(FocusDialValue.formatted(1), "1.00")
    }

    func testMapsLensPositionValuesToWheelIndexes() {
        XCTAssertEqual(FocusDialValue.index(for: -0.2), 0)
        XCTAssertEqual(FocusDialValue.index(for: 0.804), 80)
        XCTAssertEqual(FocusDialValue.index(for: 1.2), 100)
        XCTAssertEqual(FocusDialValue.value(for: 80), 0.8, accuracy: 0.000001)
    }

    func testBuildsOnePercentWheelOptionsInAscendingLensOrder() {
        let presentation = FocusDialPresentation(value: 0.804)

        XCTAssertEqual(presentation.valueText, "0.80")
        XCTAssertEqual(presentation.selectionIndex, 80)
        XCTAssertEqual(presentation.options.count, 101)
        XCTAssertEqual(presentation.options[0].label, "0.00")
        XCTAssertEqual(presentation.options[80].label, "0.80")
        XCTAssertEqual(presentation.options[100].label, "1.00")
    }
}
