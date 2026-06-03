import XCTest
@testable import RigCapture

final class MotionLoggerTests: XCTestCase {
    func testRepeatedStartThrowsWithoutTruncatingCurrentFile() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let file = directory.appendingPathComponent("imu.jsonl")
        let logger = MotionLogger()

        try logger.start(url: file)
        try "preserve-current-file\n".write(to: file, atomically: true, encoding: .utf8)

        XCTAssertThrowsError(try logger.start(url: file)) { error in
            XCTAssertEqual(error as? MotionLoggerError, .alreadyStarted)
        }

        try logger.stop()

        let contents = try String(contentsOf: file, encoding: .utf8)
        XCTAssertEqual(contents, "preserve-current-file\n")
    }
}
