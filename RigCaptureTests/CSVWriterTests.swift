import XCTest
@testable import RigCapture

final class CSVWriterTests: XCTestCase {
    func testWritesHeaderAndRowsWithEscaping() throws {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
            .appendingPathExtension("csv")
        defer { try? FileManager.default.removeItem(at: url) }

        try CSVWriter.write(
            headers: ["frame_id", "note"],
            rows: [["0", "plain"], ["1", "with comma, and quote \"value\""]],
            to: url
        )

        let csv = try String(contentsOf: url, encoding: .utf8)
        XCTAssertEqual(
            csv,
            "frame_id,note\n0,plain\n1,\"with comma, and quote \"\"value\"\"\"\n"
        )
    }

    func testWritesHeaderOnlyForEmptyRows() throws {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
            .appendingPathExtension("csv")
        defer { try? FileManager.default.removeItem(at: url) }

        try CSVWriter.write(headers: ["kind", "t_seconds"], rows: [], to: url)

        let csv = try String(contentsOf: url, encoding: .utf8)
        XCTAssertEqual(csv, "kind,t_seconds\n")
    }
}
