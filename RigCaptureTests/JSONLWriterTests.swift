import XCTest
@testable import RigCapture

final class JSONLWriterTests: XCTestCase {
    func testWriterAppendsOneJSONObjectPerLine() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let file = directory.appendingPathComponent("frames.jsonl")
        let writer = try JSONLWriter(url: file)

        try writer.append(FrameRecord(frameID: 0, ptsSeconds: 0, hostTimeSeconds: 10, durationSeconds: 0.008333))
        try writer.append(FrameRecord(frameID: 1, ptsSeconds: 0.008333, hostTimeSeconds: 10.008333, durationSeconds: 0.008333))
        try writer.close()

        let contents = try String(contentsOf: file, encoding: .utf8)
        let lines = contents.split(separator: "\n")
        XCTAssertEqual(lines.count, 2)
        XCTAssertTrue(lines[0].contains("\"frame_id\":0"))
        XCTAssertTrue(lines[1].contains("\"frame_id\":1"))
    }
}
