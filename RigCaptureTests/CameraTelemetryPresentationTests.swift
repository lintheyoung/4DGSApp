import XCTest
@testable import RigCapture

final class CameraTelemetryPresentationTests: XCTestCase {
    func testFormatsCameraTelemetryForDisplay() {
        let record = CameraParamRecord.snapshot(
            tSeconds: 12.25,
            appliedISO: 123.6,
            appliedExposureDurationSeconds: 1.0 / 240.0,
            whiteBalanceTemperature: 5200.4,
            whiteBalanceTint: -1.26,
            lensPosition: 0.675,
            zoomFactor: 1.5
        )

        let presentation = CameraTelemetryPresentation(
            record: record,
            targetFPS: 120,
            frameCount: 1329,
            droppedFrameEstimate: 4
        )

        XCTAssertEqual(presentation.targetFPS, "120 fps")
        XCTAssertEqual(presentation.frames, "1329")
        XCTAssertEqual(presentation.droppedFrames, "4")
        XCTAssertEqual(presentation.iso, "124")
        XCTAssertEqual(presentation.exposure, "1/240 s")
        XCTAssertEqual(presentation.whiteBalance, "5200 K / -1.3")
        XCTAssertEqual(presentation.lensPosition, "0.68")
        XCTAssertEqual(presentation.zoom, "1.50x")
    }

    func testUsesPlaceholdersWhenCameraRecordIsUnavailable() {
        let presentation = CameraTelemetryPresentation(
            record: nil,
            targetFPS: nil,
            frameCount: 0,
            droppedFrameEstimate: 0
        )

        XCTAssertEqual(presentation.targetFPS, "--")
        XCTAssertEqual(presentation.frames, "0")
        XCTAssertEqual(presentation.droppedFrames, "0")
        XCTAssertEqual(presentation.iso, "--")
        XCTAssertEqual(presentation.exposure, "--")
        XCTAssertEqual(presentation.whiteBalance, "--")
        XCTAssertEqual(presentation.lensPosition, "--")
        XCTAssertEqual(presentation.zoom, "--")
    }
}
