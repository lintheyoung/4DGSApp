import XCTest
@testable import RigCapture

final class DiskSpaceMonitorTests: XCTestCase {
    func testDefaultMinimumFreeBytesIsFiveGB() {
        let monitor = DiskSpaceMonitor(freeBytesProvider: { 5_000_000_000 })

        XCTAssertEqual(monitor.minimumFreeBytes, 5_000_000_000)
        XCTAssertTrue(monitor.canStartRecording())
    }

    func testCanStartRecordingUsesConfiguredThreshold() {
        let enoughSpace = DiskSpaceMonitor(minimumFreeBytes: 100, freeBytesProvider: { 100 })
        let lowSpace = DiskSpaceMonitor(minimumFreeBytes: 100, freeBytesProvider: { 99 })

        XCTAssertTrue(enoughSpace.canStartRecording())
        XCTAssertFalse(lowSpace.canStartRecording())
    }
}
