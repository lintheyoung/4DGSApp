import Foundation
import UniformTypeIdentifiers

extension UTType {
    static let rigCaptureZipArchive = UTType(filenameExtension: "zip") ?? .data
}

struct ExportableSession: Identifiable, Equatable {
    let fileURL: URL

    var id: URL {
        fileURL
    }

    var filename: String {
        fileURL.lastPathComponent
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
