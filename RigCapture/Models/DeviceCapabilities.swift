import Foundation

struct DeviceCapabilities: Codable, Equatable {
    let schemaVersion: Int
    let deviceName: String
    let systemVersion: String
    let formats: [CaptureFormatOption]
    let microphoneAvailable: Bool
    let motionAvailable: Bool
    let freeDiskBytes: Int64

    enum CodingKeys: String, CodingKey {
        case schemaVersion = "schema_version"
        case deviceName = "device_name"
        case systemVersion = "system_version"
        case formats
        case microphoneAvailable = "microphone_available"
        case motionAvailable = "motion_available"
        case freeDiskBytes = "free_disk_bytes"
    }
}
