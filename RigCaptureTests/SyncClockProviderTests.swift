import XCTest
@testable import RigCapture

final class SyncClockProviderTests: XCTestCase {
    func testLocalHostClockProviderReportsLocalOnlySnapshot() {
        let provider = LocalHostClockProvider(now: { 123_456_789 })

        let snapshot = provider.snapshot()

        XCTAssertEqual(snapshot.source, "local_host")
        XCTAssertEqual(snapshot.status, .localOnly)
        XCTAssertNil(snapshot.localPeerID)
        XCTAssertNil(snapshot.coordinatorPeerID)
        XCTAssertFalse(snapshot.isCoordinator)
        XCTAssertNil(snapshot.offsetMs)
        XCTAssertNil(snapshot.rttMs)
        XCTAssertNil(snapshot.confidence)
        XCTAssertEqual(snapshot.capturedAtPeerClockNs, 123_456_789)
    }

    func testSyncClockSnapshotEncodesSnakeCaseKeys() throws {
        let snapshot = SyncClockSnapshot(
            source: "peerclock",
            status: .synced,
            localPeerID: "local",
            coordinatorPeerID: "coord",
            isCoordinator: false,
            offsetMs: 1.25,
            rttMs: 5.5,
            confidence: 0.75,
            capturedAtPeerClockNs: 999
        )

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let data = try encoder.encode(snapshot)
        let json = String(data: data, encoding: .utf8)!

        XCTAssertTrue(json.contains("\"captured_at_peerclock_ns\":999"))
        XCTAssertTrue(json.contains("\"coordinator_peer_id\":\"coord\""))
        XCTAssertTrue(json.contains("\"is_coordinator\":false"))
        XCTAssertTrue(json.contains("\"local_peer_id\":\"local\""))
        XCTAssertTrue(json.contains("\"offset_ms\":1.25"))
        XCTAssertTrue(json.contains("\"rtt_ms\":5.5"))
        XCTAssertTrue(json.contains("\"status\":\"synced\""))
    }
}
