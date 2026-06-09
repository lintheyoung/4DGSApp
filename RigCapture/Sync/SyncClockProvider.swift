import Foundation

enum SyncClockStatus: String, Codable, Equatable {
    case localOnly = "local_only"
    case discovering
    case syncing
    case synced
    case error
}

struct SyncClockSnapshot: Codable, Equatable {
    let source: String
    let status: SyncClockStatus
    let localPeerID: String?
    let coordinatorPeerID: String?
    let isCoordinator: Bool
    let offsetMs: Double?
    let rttMs: Double?
    let confidence: Double?
    let capturedAtPeerClockNs: UInt64
    let peerCount: Int

    init(
        source: String,
        status: SyncClockStatus,
        localPeerID: String?,
        coordinatorPeerID: String?,
        isCoordinator: Bool,
        offsetMs: Double?,
        rttMs: Double?,
        confidence: Double?,
        capturedAtPeerClockNs: UInt64,
        peerCount: Int = 0
    ) {
        self.source = source
        self.status = status
        self.localPeerID = localPeerID
        self.coordinatorPeerID = coordinatorPeerID
        self.isCoordinator = isCoordinator
        self.offsetMs = offsetMs
        self.rttMs = rttMs
        self.confidence = confidence
        self.capturedAtPeerClockNs = capturedAtPeerClockNs
        self.peerCount = peerCount
    }

    enum CodingKeys: String, CodingKey {
        case source
        case status
        case localPeerID = "local_peer_id"
        case coordinatorPeerID = "coordinator_peer_id"
        case isCoordinator = "is_coordinator"
        case offsetMs = "offset_ms"
        case rttMs = "rtt_ms"
        case confidence
        case capturedAtPeerClockNs = "captured_at_peerclock_ns"
        case peerCount = "peer_count"
    }
}

protocol SyncClockProvider: AnyObject {
    var nowNs: UInt64 { get }
    func snapshot() -> SyncClockSnapshot
}

final class LocalHostClockProvider: SyncClockProvider {
    private let nowProvider: () -> UInt64

    init(now: @escaping () -> UInt64 = LocalHostClockProvider.defaultNowNs) {
        nowProvider = now
    }

    var nowNs: UInt64 {
        nowProvider()
    }

    func snapshot() -> SyncClockSnapshot {
        SyncClockSnapshot(
            source: "local_host",
            status: .localOnly,
            localPeerID: nil,
            coordinatorPeerID: nil,
            isCoordinator: false,
            offsetMs: nil,
            rttMs: nil,
            confidence: nil,
            capturedAtPeerClockNs: nowNs,
            peerCount: 0
        )
    }

    private static func defaultNowNs() -> UInt64 {
        UInt64((ProcessInfo.processInfo.systemUptime * 1_000_000_000).rounded())
    }
}
