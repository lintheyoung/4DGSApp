import Foundation
import SwiftUI
import UniformTypeIdentifiers

struct ExportableSession: Transferable {
    let directoryURL: URL

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .folder) { session in
            SentTransferredFile(session.directoryURL)
        }
    }
}

struct FileExportManager {
    func exportableSession(directoryURL: URL) -> ExportableSession {
        ExportableSession(directoryURL: directoryURL)
    }
}
