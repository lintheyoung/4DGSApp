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

    func testBuildsOnePercentTicksWithMajorMarks() {
        let presentation = FocusDialPresentation(value: 0.8)

        XCTAssertEqual(presentation.valueText, "0.80")
        XCTAssertEqual(presentation.ticks.count, 101)
        XCTAssertTrue(presentation.ticks[0].isMajor)
        XCTAssertFalse(presentation.ticks[1].isMajor)
        XCTAssertTrue(presentation.ticks[10].isMajor)
        XCTAssertEqual(presentation.ticks[80].value, 0.8)
    }
}
