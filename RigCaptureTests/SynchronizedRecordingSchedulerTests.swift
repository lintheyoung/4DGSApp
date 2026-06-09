import XCTest
@testable import RigCapture

final class SynchronizedRecordingSchedulerTests: XCTestCase {
    func testComputesNextSharedSlotAfterMinimumLead() {
        let scheduler = SynchronizedRecordingScheduler(
            minimumLeadSeconds: 5,
            slotIntervalSeconds: 10
        )

        let schedule = scheduler.schedule(
            nowNs: 101_200_000_000,
            duration: .seconds(10)
        )

        XCTAssertEqual(schedule.scheduledStartPeerClockNs, 110_000_000_000)
        XCTAssertEqual(schedule.scheduledStopPeerClockNs, 120_000_000_000)
        XCTAssertEqual(schedule.slotID, 11)
        XCTAssertEqual(schedule.durationSeconds, 10)
        XCTAssertEqual(schedule.mode, "shared_slot")
        XCTAssertEqual(schedule.minimumLeadSeconds, 5)
        XCTAssertEqual(schedule.slotIntervalSeconds, 10)
    }

    func testDifferentTapTimesInsideSameWindowChooseSameSlot() {
        let scheduler = SynchronizedRecordingScheduler(
            minimumLeadSeconds: 5,
            slotIntervalSeconds: 10
        )

        let early = scheduler.schedule(nowNs: 101_200_000_000, duration: .seconds(5))
        let late = scheduler.schedule(nowNs: 104_900_000_000, duration: .seconds(5))

        XCTAssertEqual(early.scheduledStartPeerClockNs, 110_000_000_000)
        XCTAssertEqual(late.scheduledStartPeerClockNs, 110_000_000_000)
        XCTAssertEqual(early.slotID, late.slotID)
    }

    func testLateTapMovesToNextSlotWhenLeadCannotBeMet() {
        let scheduler = SynchronizedRecordingScheduler(
            minimumLeadSeconds: 5,
            slotIntervalSeconds: 10
        )

        let schedule = scheduler.schedule(nowNs: 105_100_000_000, duration: .seconds(5))

        XCTAssertEqual(schedule.scheduledStartPeerClockNs, 120_000_000_000)
        XCTAssertEqual(schedule.scheduledStopPeerClockNs, 125_000_000_000)
        XCTAssertEqual(schedule.slotID, 12)
    }

    func testManualDurationHasNoScheduledStop() {
        let scheduler = SynchronizedRecordingScheduler(
            minimumLeadSeconds: 5,
            slotIntervalSeconds: 10
        )

        let schedule = scheduler.schedule(nowNs: 101_200_000_000, duration: .manual)

        XCTAssertEqual(schedule.scheduledStartPeerClockNs, 110_000_000_000)
        XCTAssertNil(schedule.scheduledStopPeerClockNs)
        XCTAssertNil(schedule.durationSeconds)
    }

    func testSynchronizedRecordingCommandPayloadRoundTrips() throws {
        let payload = SynchronizedRecordingCommandPayload(
            commandID: UUID(uuidString: "11111111-2222-3333-4444-555555555555")!,
            issuedAtPeerClockNs: 101_000_000_000,
            schedule: SynchronizedRecordingSchedule(
                scheduledStartPeerClockNs: 120_000_000_000,
                scheduledStopPeerClockNs: 130_000_000_000,
                slotID: 12,
                durationSeconds: 10,
                minimumLeadSeconds: 10,
                slotIntervalSeconds: 10
            )
        )

        let encoded = try SynchronizedRecordingCommandCodec.encode(payload)
        let decoded = try SynchronizedRecordingCommandCodec.decode(
            type: SynchronizedRecordingCommandCodec.commandType,
            payload: encoded
        )

        XCTAssertEqual(decoded, payload)
    }

    func testSynchronizedRecordingCommandIgnoresUnknownCommandType() throws {
        let payload = SynchronizedRecordingCommandPayload(
            commandID: UUID(uuidString: "11111111-2222-3333-4444-555555555555")!,
            issuedAtPeerClockNs: 101_000_000_000,
            schedule: SynchronizedRecordingSchedule(
                scheduledStartPeerClockNs: 120_000_000_000,
                scheduledStopPeerClockNs: 130_000_000_000,
                slotID: 12,
                durationSeconds: 10
            )
        )

        let encoded = try SynchronizedRecordingCommandCodec.encode(payload)
        let decoded = try SynchronizedRecordingCommandCodec.decode(
            type: "com.rigcapture.other",
            payload: encoded
        )

        XCTAssertNil(decoded)
    }
}
