import XCTest
import UIKit
@testable import RigCapture

final class FileExportManagerTests: XCTestCase {
    func testExportableSessionStoresPreparedZipFileURL() {
        let url = URL(fileURLWithPath: "/tmp/session_export.zip")

        let exportable = ExportableSession(fileURL: url)

        XCTAssertEqual(exportable.fileURL, url)
    }

    func testExportableSessionExposesStableZipFilename() {
        let url = URL(fileURLWithPath: "/tmp/session_export.zip")

        let exportable = ExportableSession(fileURL: url)

        XCTAssertEqual(exportable.id, url)
        XCTAssertEqual(exportable.filename, "session_export.zip")
    }

    @MainActor
    func testSessionExportPresenterPresentsActivityControllerWithoutCompletingImmediately() {
        let presentingController = CapturingViewController()
        let presenter = SessionExportPresenter(topViewControllerProvider: { presentingController })
        var completionCalled = false

        presenter.present(fileURL: URL(fileURLWithPath: "/tmp/session_export.zip")) { _ in
            completionCalled = true
        }

        XCTAssertTrue(presentingController.presentedController is UIActivityViewController)
        XCTAssertFalse(completionCalled)
    }

    @MainActor
    func testSessionExportPresenterReportsMissingPresenter() {
        let presenter = SessionExportPresenter(topViewControllerProvider: { nil })
        var receivedError: SessionExportPresentationError?

        presenter.present(fileURL: URL(fileURLWithPath: "/tmp/session_export.zip")) { result in
            if case .failure(let error as SessionExportPresentationError) = result {
                receivedError = error
            }
        }

        XCTAssertEqual(receivedError, .missingPresenter)
    }
}

private final class CapturingViewController: UIViewController {
    var presentedController: UIViewController?

    override func present(
        _ viewControllerToPresent: UIViewController,
        animated flag: Bool,
        completion: (() -> Void)? = nil
    ) {
        presentedController = viewControllerToPresent
        completion?()
    }
}
