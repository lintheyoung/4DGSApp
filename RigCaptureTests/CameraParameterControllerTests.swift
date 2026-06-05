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

final class CaptureConfigDefaultsTests: XCTestCase {
    func testManualHighFPSDefaultSettlesAutoParametersBeforeLocking() {
        let selectedFormat = CaptureFormatOption(
            cameraPosition: "front",
            lens: "wide",
            width: 1920,
            height: 1080,
            minFPS: 1,
            maxFPS: 120,
            supportsCustomExposure: true,
            supportsWhiteBalanceLock: true,
            supportsFocusLock: true
        )

        let config = CaptureConfig.manualHighFPSDefault(
            selectedFormat: selectedFormat,
            targetFPS: 120
        )

        XCTAssertEqual(config.selectedFormat, selectedFormat)
        XCTAssertEqual(config.targetFPS, 120)
        XCTAssertNil(config.requestedISO)
        XCTAssertNil(config.requestedExposureDurationSeconds)
        XCTAssertEqual(config.autoParameterSettleDurationSeconds, 1.5)
        XCTAssertNil(config.requestedWhiteBalanceTemperature)
        XCTAssertNil(config.requestedWhiteBalanceTint)
        XCTAssertNil(config.requestedLensPosition)
        XCTAssertEqual(config.zoomFactor, 1.0)
    }
}
