import Foundation

struct SynchronizedRecordingPresentation: Equatable {
    let snapshot: SyncClockSnapshot
    let schedule: SynchronizedRecordingSchedule?
    let nowNs: UInt64
    let groupSettings: SyncGroupSettings
    let peers: [PeerClockPeerSummary]
    let rigMembers: [RigPresenceMemberSummary]

    init(
        snapshot: SyncClockSnapshot,
        schedule: SynchronizedRecordingSchedule?,
        nowNs: UInt64,
        groupSettings: SyncGroupSettings = .default,
        peers: [PeerClockPeerSummary] = [],
        rigMembers: [RigPresenceMemberSummary] = []
    ) {
        self.snapshot = snapshot
        self.schedule = schedule
        self.nowNs = nowNs
        self.groupSettings = groupSettings
        self.peers = peers
        self.rigMembers = rigMembers
    }

    var canArm: Bool {
        groupSettings.canArmSynchronizedRecording &&
            snapshot.status == .synced &&
            snapshot.peerCount > 0
    }

    var statusText: String {
        if snapshot.status == .synced && snapshot.peerCount == 0 {
            return "Waiting for Peer"
        }

        switch snapshot.status {
        case .localOnly:
            return "Local Only"
        case .discovering:
            return "Discovering"
        case .syncing:
            return "Syncing"
        case .synced:
            return "Synced"
        case .error:
            return "Error"
        }
    }

    var coordinatorText: String {
        snapshot.coordinatorPeerID ?? "--"
    }

    var localPeerText: String {
        snapshot.localPeerID ?? "--"
    }

    var peerCountText: String {
        "\(snapshot.peerCount)"
    }

    var rigMemberCountText: String {
        "\(rigMembers.count)"
    }

    var offsetText: String {
        guard let offsetMs = snapshot.offsetMs else { return "--" }
        return String(format: "%+.2f ms", offsetMs)
    }

    var rttText: String {
        guard let rttMs = snapshot.rttMs else { return "--" }
        return String(format: "%.2f ms", rttMs)
    }

    var confidenceText: String {
        guard let confidence = snapshot.confidence else { return "--" }
        return String(format: "%.0f%%", confidence * 100)
    }

    var slotText: String {
        guard let schedule else { return "--" }
        return "\(schedule.slotID)"
    }

    var countdownText: String {
        guard let schedule else { return "--" }
        let remainingNs = Int64(schedule.scheduledStartPeerClockNs) - Int64(nowNs)
        let remainingSeconds = max(0, Double(remainingNs) / 1_000_000_000)
        return String(format: "%.2f s", remainingSeconds)
    }
}
