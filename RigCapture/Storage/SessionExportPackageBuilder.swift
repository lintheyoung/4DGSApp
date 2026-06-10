import Foundation
import ZIPFoundation

struct SessionExportPackageBuilder {
    private let fileManager: FileManager
    private let convenienceGenerator: SessionConvenienceFileGenerator

    init(
        fileManager: FileManager = .default,
        convenienceGenerator: SessionConvenienceFileGenerator = .init()
    ) {
        self.fileManager = fileManager
        self.convenienceGenerator = convenienceGenerator
    }

    func buildPackage(sourceSessionURL: URL, outputDirectoryURL: URL? = nil) throws -> URL {
        let sessionID = sourceSessionURL.lastPathComponent
        let exportRoot = outputDirectoryURL ?? fileManager.temporaryDirectory.appendingPathComponent(
            "RigCaptureExports",
            isDirectory: true
        )
        let stagingRoot = fileManager.temporaryDirectory
            .appendingPathComponent("RigCaptureExportStaging", isDirectory: true)
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        let stagedSessionURL = stagingRoot.appendingPathComponent(sessionID, isDirectory: true)
        let zipURL = exportRoot.appendingPathComponent(sessionID).appendingPathExtension("zip")

        try fileManager.createDirectory(at: exportRoot, withIntermediateDirectories: true)
        try fileManager.createDirectory(at: stagingRoot, withIntermediateDirectories: true)
        defer { try? fileManager.removeItem(at: stagingRoot) }

        try fileManager.copyItem(at: sourceSessionURL, to: stagedSessionURL)
        try convenienceGenerator.generate(sourceSessionURL: sourceSessionURL, outputSessionURL: stagedSessionURL)

        if fileManager.fileExists(atPath: zipURL.path) {
            try fileManager.removeItem(at: zipURL)
        }
        try fileManager.zipItem(at: stagedSessionURL, to: zipURL, shouldKeepParent: true, compressionMethod: .deflate)
        return zipURL
    }
}
