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

    func testManualCaptureSettingsBuildsCaptureConfigWithRequestedParameters() {
        let selectedFormat = CaptureFormatOption(
            cameraPosition: "back",
            lens: "wide",
            width: 1920,
            height: 1080,
            minFPS: 1,
            maxFPS: 120,
            supportsCustomExposure: true,
            supportsWhiteBalanceLock: true,
            supportsFocusLock: true
        )
        let settings = ManualCaptureSettings(
            exposureMode: .preset(1.0 / 240.0),
            isoMode: .manual(320),
            whiteBalanceMode: .manual(temperature: 5200, tint: 4),
            focusMode: .manual(0.42),
            zoomFactor: 1.7,
            autoParameterSettleEnabled: false
        )

        let config = settings.captureConfig(selectedFormat: selectedFormat, targetFPS: 120)

        XCTAssertEqual(config.selectedFormat, selectedFormat)
        XCTAssertEqual(config.targetFPS, 120)
        XCTAssertEqual(config.requestedExposureDurationSeconds, 1.0 / 240.0)
        XCTAssertEqual(config.requestedISO, 320)
        XCTAssertEqual(config.requestedWhiteBalanceTemperature, 5200)
        XCTAssertEqual(config.requestedWhiteBalanceTint, 4)
        XCTAssertEqual(config.requestedLensPosition, 0.42)
        XCTAssertEqual(config.zoomFactor, 1.7)
        XCTAssertEqual(config.autoParameterSettleDurationSeconds, 0)
    }

    func testManualCaptureSettingsKeepsAutoValuesNilWhenModesAreAutomatic() {
        let selectedFormat = CaptureFormatOption(
            cameraPosition: "front",
            lens: "true_depth",
            width: 1920,
            height: 1080,
            minFPS: 1,
            maxFPS: 120,
            supportsCustomExposure: true,
            supportsWhiteBalanceLock: true,
            supportsFocusLock: true
        )

        let config = ManualCaptureSettings.default.captureConfig(
            selectedFormat: selectedFormat,
            targetFPS: 120
        )

        XCTAssertNil(config.requestedExposureDurationSeconds)
        XCTAssertNil(config.requestedISO)
        XCTAssertNil(config.requestedWhiteBalanceTemperature)
        XCTAssertNil(config.requestedWhiteBalanceTint)
        XCTAssertNil(config.requestedLensPosition)
        XCTAssertEqual(config.zoomFactor, 1)
        XCTAssertEqual(config.autoParameterSettleDurationSeconds, 1.5)
    }

    func testExposurePresetsMapToManualCaptureSettings() {
        XCTAssertEqual(ExposurePreset.auto.title, "Auto")
        XCTAssertNil(ExposurePreset.auto.durationSeconds)
        XCTAssertEqual(ExposurePreset.oneTwoFortieth.title, "1/240 s")
        XCTAssertEqual(ExposurePreset.oneTwoFortieth.durationSeconds, 1.0 / 240.0)
        XCTAssertEqual(ExposurePreset.oneOneThousandth.durationSeconds, 1.0 / 1000.0)
    }

    func testExposurePresetsIncludeFineGrained120FPSOptions() {
        XCTAssertEqual(
            ExposurePreset.allCases.map(\.title),
            [
                "Auto",
                "1/60 s",
                "1/80 s",
                "1/96 s",
                "1/100 s",
                "1/120 s",
                "1/160 s",
                "1/180 s",
                "1/200 s",
                "1/240 s",
                "1/320 s",
                "1/360 s",
                "1/480 s",
                "1/640 s",
                "1/800 s",
                "1/960 s",
                "1/1000 s",
                "1/2000 s",
                "1/4000 s"
            ]
        )
        XCTAssertEqual(ExposurePreset.oneOneEightieth.durationSeconds, 1.0 / 180.0)
        XCTAssertEqual(ExposurePreset.oneFourThousandth.durationSeconds, 1.0 / 4000.0)
    }
}
