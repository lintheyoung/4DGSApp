import XCTest
@testable import RigCapture

final class RecordingWarmupGateTests: XCTestCase {
    func testDiscardsSamplesUntilWarmupDurationElapses() {
        var gate = RecordingWarmupGate(warmupDurationSeconds: 0.5)

        XCTAssertFalse(gate.shouldRecordFrame(ptsSeconds: 10.0))
        XCTAssertFalse(gate.shouldRecordFrame(ptsSeconds: 10.25))
        XCTAssertFalse(gate.shouldRecordFrame(ptsSeconds: 10.499))
        XCTAssertTrue(gate.shouldRecordFrame(ptsSeconds: 10.5))
        XCTAssertTrue(gate.shouldRecordFrame(ptsSeconds: 10.508333))

        XCTAssertEqual(gate.discardedFrameCount, 3)
        XCTAssertEqual(gate.discardedDurationSeconds, 0.5, accuracy: 0.0001)
        XCTAssertTrue(gate.isComplete)
    }

    func testDisabledWarmupAcceptsFirstSample() {
        var gate = RecordingWarmupGate(warmupDurationSeconds: 0)

        XCTAssertTrue(gate.shouldRecordFrame(ptsSeconds: 5.0))
        XCTAssertEqual(gate.discardedFrameCount, 0)
        XCTAssertEqual(gate.discardedDurationSeconds, 0)
        XCTAssertTrue(gate.isComplete)
    }

    func testResetStartsANewWarmupWindow() {
        var gate = RecordingWarmupGate(warmupDurationSeconds: 0.5)

        XCTAssertFalse(gate.shouldRecordFrame(ptsSeconds: 1.0))
        XCTAssertTrue(gate.shouldRecordFrame(ptsSeconds: 1.5))

        gate.reset()

        XCTAssertFalse(gate.shouldRecordFrame(ptsSeconds: 20.0))
        XCTAssertTrue(gate.shouldRecordFrame(ptsSeconds: 20.5))
        XCTAssertEqual(gate.discardedFrameCount, 1)
        XCTAssertEqual(gate.discardedDurationSeconds, 0.5, accuracy: 0.0001)
    }

    func testDiscardsStaleBufferedFrameAfterWarmup() {
        var gate = RecordingWarmupGate(warmupDurationSeconds: 0.5, maxPTSHostLagSeconds: 0.1)

        XCTAssertFalse(gate.shouldRecordFrame(ptsSeconds: 100.0, hostTimeSeconds: 100.01))
        XCTAssertFalse(gate.shouldRecordFrame(ptsSeconds: 100.508, hostTimeSeconds: 100.818))
        XCTAssertTrue(gate.shouldRecordFrame(ptsSeconds: 100.800, hostTimeSeconds: 100.820))

        XCTAssertEqual(gate.discardedFrameCount, 2)
        XCTAssertEqual(gate.discardedDurationSeconds, 0.8, accuracy: 0.0001)
        XCTAssertTrue(gate.isComplete)
    }

    func testFirstEligibleFrameStartsOutputsAndIsDiscarded() {
        var gate = RecordingWarmupGate(warmupDurationSeconds: 0.5, maxPTSHostLagSeconds: 0.1)

        XCTAssertEqual(
            gate.recordingDecision(ptsSeconds: 10.0, hostTimeSeconds: 10.02, outputsStarted: false),
            .discard
        )
        XCTAssertEqual(
            gate.recordingDecision(ptsSeconds: 10.5, hostTimeSeconds: 10.52, outputsStarted: false),
            .startOutputsAndDiscard
        )
        XCTAssertEqual(
            gate.recordingDecision(ptsSeconds: 10.508333, hostTimeSeconds: 10.53, outputsStarted: true),
            .record
        )

        XCTAssertEqual(gate.discardedFrameCount, 2)
        XCTAssertEqual(gate.discardedDurationSeconds, 0.5, accuracy: 0.0001)
        XCTAssertTrue(gate.isComplete)
    }

    func testDisabledWarmupStartsOutputsAndRecordsFirstSample() {
        var gate = RecordingWarmupGate(warmupDurationSeconds: 0)

        XCTAssertEqual(
            gate.recordingDecision(ptsSeconds: 10.0, hostTimeSeconds: 10.02, outputsStarted: false),
            .startOutputsAndRecord
        )

        XCTAssertEqual(gate.discardedFrameCount, 0)
        XCTAssertEqual(gate.discardedDurationSeconds, 0)
        XCTAssertTrue(gate.isComplete)
    }
}
