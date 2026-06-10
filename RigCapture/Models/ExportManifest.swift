import Foundation

struct ExportManifest: Codable, Equatable {
    struct Files: Codable, Equatable {
        let video: String
        let audio: String
        let framesJSONL: String
        let framesCSV: String
        let imuJSONL: String
        let cameraParamsJSONL: String
        let cameraParamsCSV: String
        let depthFramesJSONL: String
        let deviceCapabilities: String
        let sessionManifest: String
        let readme: String

        enum CodingKeys: String, CodingKey {
            case video
            case audio
            case framesJSONL = "frames_jsonl"
            case framesCSV = "frames_csv"
            case imuJSONL = "imu_jsonl"
            case cameraParamsJSONL = "camera_params_jsonl"
            case cameraParamsCSV = "camera_params_csv"
            case depthFramesJSONL = "depth_frames_jsonl"
            case deviceCapabilities = "device_capabilities"
            case sessionManifest = "session_manifest"
            case readme
        }
    }

    struct Video: Codable, Equatable {
        let width: Int
        let height: Int
        let targetFPS: Double
        let actualFPSEstimate: Double?
        let frameCount: Int

        enum CodingKeys: String, CodingKey {
            case width
            case height
            case targetFPS = "target_fps"
            case actualFPSEstimate = "actual_fps_estimate"
            case frameCount = "frame_count"
        }
    }

    struct Audio: Codable, Equatable {
        let file: String
        let formatHint: String

        enum CodingKeys: String, CodingKey {
            case file
            case formatHint = "format_hint"
        }
    }

    struct Telemetry: Codable, Equatable {
        let imuSampleCount: Int
        let cameraParamSampleCount: Int

        enum CodingKeys: String, CodingKey {
            case imuSampleCount = "imu_sample_count"
            case cameraParamSampleCount = "camera_param_sample_count"
        }
    }

    struct Sync: Codable, Equatable {
        let status: String
        let timeAxis: String
        let scheduledStartPeerClockNs: UInt64?
        let scheduledStopPeerClockNs: UInt64?
        let slotID: UInt64?
        let durationSeconds: Int?
        let primaryFrameTimeColumn: String

        enum CodingKeys: String, CodingKey {
            case status
            case timeAxis = "time_axis"
            case scheduledStartPeerClockNs = "scheduled_start_peerclock_ns"
            case scheduledStopPeerClockNs = "scheduled_stop_peerclock_ns"
            case slotID = "slot_id"
            case durationSeconds = "duration_seconds"
            case primaryFrameTimeColumn = "primary_frame_time_column"
        }
    }

    struct RecommendedPostprocess: Codable, Equatable {
        let dropInitialSeconds: Double
        let useSyncTimeFromStartSeconds: Bool

        enum CodingKeys: String, CodingKey {
            case dropInitialSeconds = "drop_initial_seconds"
            case useSyncTimeFromStartSeconds = "use_sync_time_from_start_seconds"
        }
    }

    let schemaVersion: Int
    let exportCreatedAtWallTime: String
    let sessionID: String
    let sourceSessionManifest: String
    let files: Files
    let video: Video
    let audio: Audio
    let telemetry: Telemetry
    let sync: Sync
    let recommendedPostprocess: RecommendedPostprocess
    let warnings: [String]

    enum CodingKeys: String, CodingKey {
        case schemaVersion = "schema_version"
        case exportCreatedAtWallTime = "export_created_at_wall_time"
        case sessionID = "session_id"
        case sourceSessionManifest = "source_session_manifest"
        case files
        case video
        case audio
        case telemetry
        case sync
        case recommendedPostprocess = "recommended_postprocess"
        case warnings
    }
}
