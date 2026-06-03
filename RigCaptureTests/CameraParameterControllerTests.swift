import XCTest
@testable import RigCapture

final class CameraParameterControllerTests: XCTestCase {
    func testFiniteClampClampsWithinValidRange() {
        XCTAssertEqual(CameraParameterControllerHelpers.finiteClamp(12, min: 0, max: 10, fallback: 5), 10)
        XCTAssertEqual(CameraParameterControllerHelpers.finiteClamp(-2, min: 0, max: 10, fallback: 5), 0)
        XCTAssertEqual(CameraParameterControllerHelpers.finiteClamp(7, min: 0, max: 10, fallback: 5), 7)
    }

    func testFiniteClampUsesFallbackForNonFiniteInputsAndInvalidRanges() {
        XCTAssertEqual(CameraParameterControllerHelpers.finiteClamp(.nan, min: 0, max: 10, fallback: 5), 5)
        XCTAssertEqual(CameraParameterControllerHelpers.finiteClamp(.infinity, min: 0, max: 10, fallback: 5), 5)
        XCTAssertEqual(CameraParameterControllerHelpers.finiteClamp(7, min: 10, max: 0, fallback: 5), 5)
    }
}
