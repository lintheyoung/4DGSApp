import Foundation

struct DiskSpaceMonitor {
    let minimumFreeBytes: Int64

    private let volumeURL: URL
    private let freeBytesProvider: (() -> Int64)?

    init(
        minimumFreeBytes: Int64 = 5_000_000_000,
        volumeURL: URL? = nil,
        freeBytesProvider: (() -> Int64)? = nil
    ) {
        self.minimumFreeBytes = minimumFreeBytes
        self.volumeURL = volumeURL ?? Self.defaultVolumeURL()
        self.freeBytesProvider = freeBytesProvider
    }

    func freeBytes() -> Int64 {
        if let freeBytesProvider {
            return freeBytesProvider()
        }

        do {
            let values = try volumeURL.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
            return values.volumeAvailableCapacityForImportantUsage ?? 0
        } catch {
            return 0
        }
    }

    func canStartRecording() -> Bool {
        freeBytes() >= minimumFreeBytes
    }

    private static func defaultVolumeURL() -> URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory())
    }
}
