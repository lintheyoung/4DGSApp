import SwiftUI
import UIKit

struct ExportView: View {
    let state: RecordingState
    @State private var isPreparingExport = false
    @State private var exportErrorMessage: String?
    private let exportManager = FileExportManager()
    private let exportPresenter = SessionExportPresenter()

    var body: some View {
        Section("Export") {
            if case .completed(let sessionURL) = state {
                Button {
                    prepareExport(sessionURL: sessionURL)
                } label: {
                    if isPreparingExport {
                        Label("Preparing ZIP", systemImage: "archivebox")
                    } else {
                        Label("Export Session ZIP", systemImage: "square.and.arrow.up")
                    }
                }
                .disabled(isPreparingExport)

                if let exportErrorMessage {
                    Text(exportErrorMessage)
                        .font(.footnote)
                        .foregroundStyle(.red)
                }

                if isPreparingExport {
                    ProgressView()
                }
            } else {
                Text("Complete a recording to export the session.")
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func prepareExport(sessionURL: URL) {
        isPreparingExport = true
        exportErrorMessage = nil
        let exportManager = exportManager
        let exportPresenter = exportPresenter

        Task.detached(priority: .utility) {
            do {
                let exportableSession = try exportManager.prepareExportableSession(directoryURL: sessionURL)
                await MainActor.run {
                    self.isPreparingExport = false
                    exportPresenter.present(fileURL: exportableSession.fileURL) { result in
                        if case .failure(let error) = result {
                            self.exportErrorMessage = error.localizedDescription
                        }
                    }
                }
            } catch {
                await MainActor.run {
                    self.isPreparingExport = false
                    self.exportErrorMessage = error.localizedDescription
                }
            }
        }
    }
}

enum SessionExportPresentationError: LocalizedError, Equatable {
    case missingPresenter

    var errorDescription: String? {
        switch self {
        case .missingPresenter:
            "Unable to find a window for presenting the export sheet."
        }
    }
}

@MainActor
struct SessionExportPresenter {
    private let topViewControllerProvider: @MainActor () -> UIViewController?

    init(topViewControllerProvider: @escaping @MainActor () -> UIViewController? = SessionExportPresenter.defaultTopViewController) {
        self.topViewControllerProvider = topViewControllerProvider
    }

    func present(fileURL: URL, onCompletion: @escaping (Result<Void, Error>) -> Void) {
        guard let presenter = topViewControllerProvider() else {
            onCompletion(.failure(SessionExportPresentationError.missingPresenter))
            return
        }

        let controller = UIActivityViewController(activityItems: [fileURL], applicationActivities: nil)
        controller.completionWithItemsHandler = { _, _, _, error in
            DispatchQueue.main.async {
                if let error {
                    onCompletion(.failure(error))
                } else {
                    onCompletion(.success(()))
                }
            }
        }

        if let popover = controller.popoverPresentationController {
            popover.sourceView = presenter.view
            popover.sourceRect = CGRect(
                x: presenter.view.bounds.midX,
                y: presenter.view.bounds.midY,
                width: 1,
                height: 1
            )
            popover.permittedArrowDirections = []
        }

        presenter.present(controller, animated: true)
    }

    private static func defaultTopViewController() -> UIViewController? {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .first(where: \.isKeyWindow)?
            .rootViewController?
            .rigCaptureTopPresentedViewController()
    }
}

private extension UIViewController {
    func rigCaptureTopPresentedViewController() -> UIViewController {
        if let presentedViewController {
            return presentedViewController.rigCaptureTopPresentedViewController()
        }

        if let navigationController = self as? UINavigationController,
           let visibleViewController = navigationController.visibleViewController {
            return visibleViewController.rigCaptureTopPresentedViewController()
        }

        if let tabBarController = self as? UITabBarController,
           let selectedViewController = tabBarController.selectedViewController {
            return selectedViewController.rigCaptureTopPresentedViewController()
        }

        return self
    }
}

#Preview {
    List {
        ExportView(state: .idle)
    }
}
