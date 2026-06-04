import XCTest
@testable import RigCapture

final class RecordingControlPresentationTests: XCTestCase {
    func testIdleReadyPresentationShowsStartRecordingControl() {
        let presentation = RecordingControlPresentation(
            state: .idle,
            canStartRecording: true
        )

        XCTAssertTrue(presentation.isEnabled)
        XCTAssertEqual(presentation.title, "Start Recording")
        XCTAssertEqual(presentation.systemImage, "record.circle")
    }

    func testRecordingPresentationShowsStopRecordingControl() {
        let presentation = RecordingControlPresentation(
            state: .recording(startedAt: Date(timeIntervalSince1970: 0)),
            canStartRecording: false
        )

        XCTAssertTrue(presentation.isEnabled)
        XCTAssertEqual(presentation.title, "Stop Recording")
        XCTAssertEqual(presentation.systemImage, "stop.circle")
    }

    func testPreparingPresentationDisablesControl() {
        let presentation = RecordingControlPresentation(
            state: .preparing,
            canStartRecording: true
        )

        XCTAssertFalse(presentation.isEnabled)
        XCTAssertEqual(presentation.title, "Preparing")
        XCTAssertEqual(presentation.systemImage, "hourglass")
    }
}
