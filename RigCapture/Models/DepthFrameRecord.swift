import Foundation

struct DepthFrameRecord: Codable, Equatable {
    let depthFrameID: Int
    let videoFrameID: Int
    let videoPTSSeconds: Double
    let depthPTSSeconds: Double
    let hostTimeSeconds: Double
    let width: Int?
    let height: Int?
    let depthDataType: String?
    let depthWasDropped: Bool
    let droppedReason: String?
    let calibrationAvailable: Bool
    let timeOffsetFromVideoSeconds: Double

    enum CodingKeys: String, CodingKey {
        case depthFrameID = "depth_frame_id"
        case videoFrameID = "video_frame_id"
        case videoPTSSeconds = "video_pts_seconds"
        case depthPTSSeconds = "depth_pts_seconds"
        case hostTimeSeconds = "host_time_seconds"
        case width
        case height
        case depthDataType = "depth_data_type"
        case depthWasDropped = "depth_was_dropped"
        case droppedReason = "dropped_reason"
        case calibrationAvailable = "calibration_available"
        case timeOffsetFromVideoSeconds = "time_offset_from_video_seconds"
    }
}
