import XCTest
@testable import RigCapture

final class ScheduledCaptureGateTests: XCTestCase {
    func testWaitsUntilScheduledStart() {
        let gate = ScheduledCaptureGate(
            schedule: SynchronizedRecordingSchedule(
                scheduledStartPeerClockNs: 10_000_000_000,
                scheduledStopPeerClockNs: 15_000_000_000,
                slotID: 1,
                durationSeconds: 5
            )
        )

        XCTAssertEqual(gate.decision(forPeerClockTimeNs: 9_999_999_999), .waitForStart)
        XCTAssertEqual(gate.decision(forPeerClockTimeNs: 10_000_000_000), .record)
    }

    func testStopsAtScheduledStop() {
        let gate = ScheduledCaptureGate(
            schedule: SynchronizedRecordingSchedule(
                scheduledStartPeerClockNs: 10_000_000_000,
                scheduledStopPeerClockNs: 15_000_000_000,
                slotID: 1,
                durationSeconds: 5
            )
        )

        XCTAssertEqual(gate.decision(forPeerClockTimeNs: 14_999_999_999), .record)
        XCTAssertEqual(gate.decision(forPeerClockTimeNs: 15_000_000_000), .stop)
    }

    func testManualScheduleKeepsRecordingAfterStart() {
        let gate = ScheduledCaptureGate(
            schedule: SynchronizedRecordingSchedule(
                scheduledStartPeerClockNs: 10_000_000_000,
                scheduledStopPeerClockNs: nil,
                slotID: 1,
                durationSeconds: nil
            )
        )

        XCTAssertEqual(gate.decision(forPeerClockTimeNs: 99_000_000_000), .record)
    }

    func testComputesElapsedSecondsFromScheduledStart() {
        let gate = ScheduledCaptureGate(
            schedule: SynchronizedRecordingSchedule(
                scheduledStartPeerClockNs: 10_000_000_000,
                scheduledStopPeerClockNs: 15_000_000_000,
                slotID: 1,
                durationSeconds: 5
            )
        )

        XCTAssertEqual(gate.elapsedSeconds(forPeerClockTimeNs: 12_500_000_000), 2.5)
    }

    func testEstimatesSamplePeerClockTimeFromCallbackLag() {
        let timing = ScheduledSampleTiming(
            callbackPeerClockTimeNs: 10_030_000_000,
            samplePTSSeconds: 100.0,
            hostTimeSeconds: 100.020
        )

        XCTAssertEqual(timing.estimatedSamplePeerClockTimeNs, 10_010_000_000)
    }

    func testUsesSampleTimeForStartDecisionInsteadOfCallbackTime() {
        let gate = ScheduledCaptureGate(
            schedule: SynchronizedRecordingSchedule(
                scheduledStartPeerClockNs: 10_000_000_000,
                scheduledStopPeerClockNs: 15_000_000_000,
                slotID: 1,
                durationSeconds: 5
            )
        )
        let timing = ScheduledSampleTiming(
            callbackPeerClockTimeNs: 10_010_000_000,
            samplePTSSeconds: 100.0,
            hostTimeSeconds: 100.020
        )

        XCTAssertEqual(gate.decision(forSampleTiming: timing), .waitForStart)
        XCTAssertEqual(gate.elapsedSeconds(forSampleTiming: timing), 0)
    }

    func testUsesSampleTimeForElapsedSeconds() {
        let gate = ScheduledCaptureGate(
            schedule: SynchronizedRecordingSchedule(
                scheduledStartPeerClockNs: 10_000_000_000,
                scheduledStopPeerClockNs: 15_000_000_000,
                slotID: 1,
                durationSeconds: 5
            )
        )
        let timing = ScheduledSampleTiming(
            callbackPeerClockTimeNs: 10_080_000_000,
            samplePTSSeconds: 100.0,
            hostTimeSeconds: 100.020
        )

        XCTAssertEqual(gate.decision(forSampleTiming: timing), .record)
        XCTAssertEqual(gate.elapsedSeconds(forSampleTiming: timing), 0.060, accuracy: 0.000001)
    }
}
