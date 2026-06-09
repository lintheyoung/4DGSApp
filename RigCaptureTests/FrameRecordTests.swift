import XCTest
@testable import RigCapture

final class FrameRecordTests: XCTestCase {
    func testLegacyFrameRecordOmitsSyncFieldsWhenNotScheduled() throws {
        let record = FrameRecord(
            frameID: 1,
            ptsSeconds: 0.008333,
            hostTimeSeconds: 123456.0084,
            durationSeconds: 0.008333
        )

        let data = try JSONEncoder().encode(record)
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])

        XCTAssertNil(object["peerclock_time_ns"])
        XCTAssertNil(object["scheduled_start_peerclock_ns"])
        XCTAssertNil(object["sync_time_from_start_seconds"])
    }

    func testScheduledFrameRecordEncodesSyncFields() throws {
        let record = FrameRecord(
            frameID: 12,
            ptsSeconds: 1.0,
            hostTimeSeconds: 123456.0,
            durationSeconds: 1.0 / 120.0,
            peerClockTimeNs: 111_500_000_000,
            scheduledStartPeerClockNs: 110_000_000_000,
            syncTimeFromStartSeconds: 1.5
        )

        let data = try JSONEncoder().encode(record)
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])

        XCTAssertEqual(object["peerclock_time_ns"] as? UInt64, 111_500_000_000)
        XCTAssertEqual(object["scheduled_start_peerclock_ns"] as? UInt64, 110_000_000_000)
        XCTAssertEqual(object["sync_time_from_start_seconds"] as? Double, 1.5)
    }
}
