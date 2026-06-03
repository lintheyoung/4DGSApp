import Foundation

struct FrameRecord: Codable, Equatable {
    let frameID: Int
    let ptsSeconds: Double
    let hostTimeSeconds: Double
    let durationSeconds: Double

    enum CodingKeys: String, CodingKey {
        case frameID = "frame_id"
        case ptsSeconds = "pts_seconds"
        case hostTimeSeconds = "host_time_seconds"
        case durationSeconds = "duration_seconds"
    }
}
