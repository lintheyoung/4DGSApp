import Foundation
import SwiftUI
import UniformTypeIdentifiers

extension UTType {
    static let rigCaptureZipArchive = UTType(filenameExtension: "zip") ?? .data
}

struct ExportableSession: Transferable {
    let fileURL: URL

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .rigCaptureZipArchive) { session in
            SentTransferredFile(session.fileURL)
        }
    }
}

struct FileExportManager {
    private let packageBuilder: SessionExportPackageBuilder

    init(packageBuilder: SessionExportPackageBuilder = .init()) {
        self.packageBuilder = packageBuilder
    }

    func prepareExportableSession(directoryURL: URL) throws -> ExportableSession {
        let zipURL = try packageBuilder.buildPackage(sourceSessionURL: directoryURL)
        return ExportableSession(fileURL: zipURL)
    }
}
