import Foundation

struct RecordingStats: Codable, Equatable {
    var durationSeconds: Double
    var frameCount: Int
    var droppedFrameEstimate: Int
    var imuSampleCount: Int

    enum CodingKeys: String, CodingKey {
        case durationSeconds = "duration_seconds"
        case frameCount = "frame_count"
        case droppedFrameEstimate = "dropped_frame_estimate"
        case imuSampleCount = "imu_sample_count"
    }
}
