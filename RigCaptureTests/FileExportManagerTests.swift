import XCTest
@testable import RigCapture

final class FileExportManagerTests: XCTestCase {
    func testExportableSessionStoresPreparedZipFileURL() {
        let url = URL(fileURLWithPath: "/tmp/session_export.zip")

        let exportable = ExportableSession(fileURL: url)

        XCTAssertEqual(exportable.fileURL, url)
    }
}
