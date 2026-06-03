import XCTest
@testable import RigCapture

final class CaptureFormatSelectorTests: XCTestCase {
    func testPrefers120FPSOver4K60() {
        let selection = CaptureFormatSelector().selectBestFormat(from: [
            format(width: 3840, height: 2160, maxFPS: 60),
            format(width: 1920, height: 1080, maxFPS: 120)
        ])

        XCTAssertEqual(selection?.format.width, 1920)
        XCTAssertEqual(selection?.format.height, 1080)
        XCTAssertEqual(selection?.targetFPS, 120)
        XCTAssertEqual(selection?.reason, "best_available_120fps_format")
    }

    func testFallsBackTo4K60When120Unavailable() {
        let selection = CaptureFormatSelector().selectBestFormat(from: [
            format(width: 1920, height: 1080, maxFPS: 30),
            format(width: 3840, height: 2160, maxFPS: 60)
        ])

        XCTAssertEqual(selection?.format.width, 3840)
        XCTAssertEqual(selection?.format.height, 2160)
        XCTAssertEqual(selection?.targetFPS, 60)
        XCTAssertEqual(selection?.reason, "fallback_4k60_format")
    }

    func testIgnoresSub1080HighFPSWhen1080OrBetterExists() {
        let selection = CaptureFormatSelector().selectBestFormat(from: [
            format(width: 1280, height: 720, maxFPS: 240),
            format(width: 1920, height: 1080, maxFPS: 120)
        ])

        XCTAssertEqual(selection?.format.width, 1920)
        XCTAssertEqual(selection?.format.height, 1080)
        XCTAssertEqual(selection?.targetFPS, 120)
        XCTAssertEqual(selection?.reason, "best_available_120fps_format")
    }

    private func format(
        cameraPosition: String = "back",
        lens: String = "wide",
        width: Int,
        height: Int,
        minFPS: Double = 30,
        maxFPS: Double
    ) -> CaptureFormatOption {
        CaptureFormatOption(
            cameraPosition: cameraPosition,
            lens: lens,
            width: width,
            height: height,
            minFPS: minFPS,
            maxFPS: maxFPS,
            supportsCustomExposure: true,
            supportsWhiteBalanceLock: true,
            supportsFocusLock: true
        )
    }
}
