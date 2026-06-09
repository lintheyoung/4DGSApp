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
        let depthFrames: String

        enum CodingKeys: String, CodingKey {
            case video
            case audio
            case frames
            case imu
            case cameraParams = "camera_params"
            case deviceCapabilities = "device_capabilities"
            case depthFrames = "depth_frames"
        }
    }

    struct Sync: Codable, Equatable {
        let status: String
        let source: String
        let timeModelID: String?

        enum CodingKeys: String, CodingKey {
            case status
            case source
            case timeModelID = "time_model_id"
        }

        func encode(to encoder: Encoder) throws {
            var container = encoder.container(keyedBy: CodingKeys.self)
            try container.encode(status, forKey: .status)
            try container.encode(source, forKey: .source)
            if let timeModelID {
                try container.encode(timeModelID, forKey: .timeModelID)
            } else {
                try container.encodeNil(forKey: .timeModelID)
            }
        }
    }

    let schemaVersion: Int
    let appVersion: String
    let sessionID: String
    var status: String
    let captureMode: String
    let deviceLabel: String
    let cameraID: String
    let rigID: String?
    let sync: Sync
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
        case cameraID = "camera_id"
        case rigID = "rig_id"
        case sync
        case startedAtWallTime = "started_at_wall_time"
        case endedAtWallTime = "ended_at_wall_time"
        case selectedFormat = "selected_format"
        case files
        case recordingStats = "recording_stats"
        case warnings
        case failedComponent = "failed_component"
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(schemaVersion, forKey: .schemaVersion)
        try container.encode(appVersion, forKey: .appVersion)
        try container.encode(sessionID, forKey: .sessionID)
        try container.encode(status, forKey: .status)
        try container.encode(captureMode, forKey: .captureMode)
        try container.encode(deviceLabel, forKey: .deviceLabel)
        try container.encode(cameraID, forKey: .cameraID)
        if let rigID {
            try container.encode(rigID, forKey: .rigID)
        } else {
            try container.encodeNil(forKey: .rigID)
        }
        try container.encode(sync, forKey: .sync)
        try container.encode(startedAtWallTime, forKey: .startedAtWallTime)
        if let endedAtWallTime {
            try container.encode(endedAtWallTime, forKey: .endedAtWallTime)
        } else {
            try container.encodeNil(forKey: .endedAtWallTime)
        }
        try container.encode(selectedFormat, forKey: .selectedFormat)
        try container.encode(files, forKey: .files)
        try container.encode(recordingStats, forKey: .recordingStats)
        try container.encode(warnings, forKey: .warnings)
        if let failedComponent {
            try container.encode(failedComponent, forKey: .failedComponent)
        } else {
            try container.encodeNil(forKey: .failedComponent)
        }
    }
}
