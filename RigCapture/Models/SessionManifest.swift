import Foundation

struct SessionManifest: Codable, Equatable {
    struct SelectedFormat: Codable, Equatable {
        let cameraPosition: String
        let lens: String
        let width: Int
        let height: Int
        let targetFPS: Double
        var actualFPSEstimate: Double?
        let selectionReason: String

        enum CodingKeys: String, CodingKey {
            case cameraPosition = "camera_position"
            case lens
            case width
            case height
            case targetFPS = "target_fps"
            case actualFPSEstimate = "actual_fps_estimate"
            case selectionReason = "selection_reason"
        }
    }

    struct Files: Codable, Equatable {
        let video: String
        let audio: String
        let frames: String
        let imu: String
        let cameraParams: String
        let deviceCapabilities: String

        enum CodingKeys: String, CodingKey {
            case video
            case audio
            case frames
            case imu
            case cameraParams = "camera_params"
            case deviceCapabilities = "device_capabilities"
        }
    }

    let schemaVersion: Int
    let appVersion: String
    let sessionID: String
    var status: String
    let captureMode: String
    let deviceLabel: String
    let startedAtWallTime: String
    var endedAtWallTime: String?
    var selectedFormat: SelectedFormat
    let files: Files
    var recordingStats: RecordingStats
    var warnings: [String]
    var failedComponent: String?

    enum CodingKeys: String, CodingKey {
        case schemaVersion = "schema_version"
        case appVersion = "app_version"
        case sessionID = "session_id"
        case status
        case captureMode = "capture_mode"
        case deviceLabel = "device_label"
        case startedAtWallTime = "started_at_wall_time"
        case endedAtWallTime = "ended_at_wall_time"
        case selectedFormat = "selected_format"
        case files
        case recordingStats = "recording_stats"
        case warnings
        case failedComponent = "failed_component"
    }
}
