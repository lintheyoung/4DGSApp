import Foundation

struct FrameRecord: Codable, Equatable {
    let frameID: Int
    let ptsSeconds: Double
    let hostTimeSeconds: Double
    let durationSeconds: Double
    let peerClockTimeNs: UInt64?
    let scheduledStartPeerClockNs: UInt64?
    let syncTimeFromStartSeconds: Double?

    init(
        frameID: Int,
        ptsSeconds: Double,
        hostTimeSeconds: Double,
        durationSeconds: Double,
        peerClockTimeNs: UInt64? = nil,
        scheduledStartPeerClockNs: UInt64? = nil,
        syncTimeFromStartSeconds: Double? = nil
    ) {
        self.frameID = frameID
        self.ptsSeconds = ptsSeconds
        self.hostTimeSeconds = hostTimeSeconds
        self.durationSeconds = durationSeconds
        self.peerClockTimeNs = peerClockTimeNs
        self.scheduledStartPeerClockNs = scheduledStartPeerClockNs
        self.syncTimeFromStartSeconds = syncTimeFromStartSeconds
    }

    enum CodingKeys: String, CodingKey {
        case frameID = "frame_id"
        case ptsSeconds = "pts_seconds"
        case hostTimeSeconds = "host_time_seconds"
        case durationSeconds = "duration_seconds"
        case peerClockTimeNs = "peerclock_time_ns"
        case scheduledStartPeerClockNs = "scheduled_start_peerclock_ns"
        case syncTimeFromStartSeconds = "sync_time_from_start_seconds"
    }
}
