import XCTest
@testable import RigCapture

final class SynchronizedRecordingPresentationTests: XCTestCase {
    func testSyncedSnapshotEnablesArmControl() {
        let presentation = SynchronizedRecordingPresentation(
            snapshot: SyncClockSnapshot(
                source: "peerclock",
                status: .synced,
                localPeerID: "local",
                coordinatorPeerID: "coord",
                isCoordinator: false,
                offsetMs: 1,
                rttMs: 5,
                confidence: 0.5,
                capturedAtPeerClockNs: 100,
                peerCount: 1
            ),
            schedule: nil,
            nowNs: 100
        )

        XCTAssertTrue(presentation.canArm)
        XCTAssertEqual(presentation.statusText, "Synced")
        XCTAssertEqual(presentation.coordinatorText, "coord")
        XCTAssertEqual(presentation.rttText, "5.00 ms")
    }

    func testParticipantRoleDisablesArmControl() {
        let presentation = SynchronizedRecordingPresentation(
            snapshot: SyncClockSnapshot(
                source: "peerclock",
                status: .synced,
                localPeerID: "local",
                coordinatorPeerID: "coord",
                isCoordinator: false,
                offsetMs: 1,
                rttMs: 5,
                confidence: 0.5,
                capturedAtPeerClockNs: 100,
                peerCount: 1
            ),
            schedule: nil,
            nowNs: 100,
            groupSettings: SyncGroupSettings(groupID: "rig-01", role: .participant)
        )

        XCTAssertFalse(presentation.canArm)
    }

    func testLocalOnlySnapshotDisablesArmControl() {
        let presentation = SynchronizedRecordingPresentation(
            snapshot: LocalHostClockProvider(now: { 100 }).snapshot(),
            schedule: nil,
            nowNs: 100
        )

        XCTAssertFalse(presentation.canArm)
        XCTAssertEqual(presentation.statusText, "Local Only")
    }

    func testSyncedSelfCoordinatorWithoutPeersDisablesArmControl() {
        let presentation = SynchronizedRecordingPresentation(
            snapshot: SyncClockSnapshot(
                source: "peerclock",
                status: .synced,
                localPeerID: "local",
                coordinatorPeerID: "local",
                isCoordinator: true,
                offsetMs: 0,
                rttMs: 0,
                confidence: 1,
                capturedAtPeerClockNs: 100,
                peerCount: 0
            ),
            schedule: nil,
            nowNs: 100
        )

        XCTAssertFalse(presentation.canArm)
        XCTAssertEqual(presentation.statusText, "Waiting for Peer")
        XCTAssertEqual(presentation.peerCountText, "0")
    }

    func testCountdownUsesScheduleStartTime() {
        let schedule = SynchronizedRecordingSchedule(
            scheduledStartPeerClockNs: 110_000_000_000,
            scheduledStopPeerClockNs: 120_000_000_000,
            slotID: 11,
            durationSeconds: 10,
            minimumLeadSeconds: 5,
            slotIntervalSeconds: 10
        )
        let presentation = SynchronizedRecordingPresentation(
            snapshot: SyncClockSnapshot(
                source: "peerclock",
                status: .synced,
                localPeerID: "local",
                coordinatorPeerID: "coord",
                isCoordinator: false,
                offsetMs: 1,
                rttMs: 5,
                confidence: 0.5,
                capturedAtPeerClockNs: 105_500_000_000,
                peerCount: 1
            ),
            schedule: schedule,
            nowNs: 105_500_000_000
        )

        XCTAssertEqual(presentation.slotText, "11")
        XCTAssertEqual(presentation.countdownText, "4.50 s")
    }
}
