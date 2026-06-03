import Foundation

final class JSONLWriter {
    private let handle: FileHandle
    private let encoder: JSONEncoder
    private var isClosed = false

    init(url: URL) throws {
        FileManager.default.createFile(atPath: url.path, contents: nil)
        handle = try FileHandle(forWritingTo: url)
        encoder = JSONEncoder()
        encoder.outputFormatting = [.withoutEscapingSlashes]
    }

    func append<T: Encodable>(_ value: T) throws {
        guard !isClosed else {
            throw NSError(domain: "JSONLWriter", code: 1, userInfo: [NSLocalizedDescriptionKey: "writer is closed"])
        }

        let data = try encoder.encode(value)
        try handle.write(contentsOf: data)
        try handle.write(contentsOf: Data([0x0A]))
    }

    func close() throws {
        guard !isClosed else { return }

        try handle.synchronize()
        try handle.close()
        isClosed = true
    }

    deinit {
        try? close()
    }
}
