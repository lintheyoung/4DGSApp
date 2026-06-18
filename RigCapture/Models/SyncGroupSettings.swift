import Foundation

enum SyncCaptureRole: String, CaseIterable, Identifiable, Codable, Equatable {
    case controller
    case participant

    var id: String { rawValue }

    var title: String {
        switch self {
        case .controller:
            return "Controller"
        case .participant:
            return "Participant"
        }
    }

    var compactTitle: String {
        switch self {
        case .controller:
            return "Lead"
        case .participant:
            return "Follow"
        }
    }

    var symbolName: String {
        switch self {
        case .controller:
            return "target"
        case .participant:
            return "iphone"
        }
    }

    var helpText: String {
        switch self {
        case .controller:
            return "Can arm synchronized recording for this group."
        case .participant:
            return "Follows synchronized recording commands from this group."
        }
    }
}

struct SyncGroupSettings: Codable, Equatable {
    static let defaultGroupID = "rig-01"
    static let `default` = SyncGroupSettings(groupID: defaultGroupID, role: .controller)

    var groupID: String
    var role: SyncCaptureRole

    var normalizedGroupID: String {
        Self.normalizedGroupID(groupID)
    }

    var canArmSynchronizedRecording: Bool {
        role == .controller
    }

    var canFollowRemoteRecordingCommand: Bool {
        role == .participant
    }

    func matches(commandGroupID: String?) -> Bool {
        guard let commandGroupID else {
            return normalizedGroupID == Self.defaultGroupID
        }

        return normalizedGroupID == Self.normalizedGroupID(commandGroupID)
    }

    static func normalizedGroupID(_ value: String) -> String {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return defaultGroupID
        }

        return trimmed.lowercased()
    }
}

struct PeerClockPeerSummary: Identifiable, Equatable {
    let id: String
    let displayName: String
    let connectionStateText: String
    let isCoordinator: Bool
    let roundTripMs: Double?
    let confidence: Double?

    var titleText: String {
        displayName.isEmpty ? id : displayName
    }

    var detailText: String {
        var parts = [connectionStateText]
        if isCoordinator {
            parts.append("clock coordinator")
        }
        if let roundTripMs {
            parts.append(String(format: "RTT %.2f ms", roundTripMs))
        }
        if let confidence {
            parts.append(String(format: "%.0f%%", confidence * 100))
        }
        return parts.joined(separator: " - ")
    }
}

struct RigPresencePayload: Codable, Equatable {
    let schemaVersion: Int
    let senderPeerID: String
    let groupID: String
    let role: SyncCaptureRole
    let isReady: Bool
    let durationSeconds: Int?
    let issuedAtPeerClockNs: UInt64

    init(
        senderPeerID: String,
        groupID: String,
        role: SyncCaptureRole,
        isReady: Bool,
        durationSeconds: Int?,
        issuedAtPeerClockNs: UInt64,
        schemaVersion: Int = 1
    ) {
        self.schemaVersion = schemaVersion
        self.senderPeerID = senderPeerID
        self.groupID = SyncGroupSettings.normalizedGroupID(groupID)
        self.role = role
        self.isReady = isReady
        self.durationSeconds = durationSeconds
        self.issuedAtPeerClockNs = issuedAtPeerClockNs
    }

    enum CodingKeys: String, CodingKey {
        case schemaVersion = "schema_version"
        case senderPeerID = "sender_peer_id"
        case groupID = "group_id"
        case role
        case isReady = "is_ready"
        case durationSeconds = "duration_seconds"
        case issuedAtPeerClockNs = "issued_at_peerclock_ns"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = try container.decode(Int.self, forKey: .schemaVersion)
        senderPeerID = try container.decode(String.self, forKey: .senderPeerID)
        groupID = SyncGroupSettings.normalizedGroupID(try container.decode(String.self, forKey: .groupID))
        role = try container.decode(SyncCaptureRole.self, forKey: .role)
        isReady = try container.decode(Bool.self, forKey: .isReady)
        durationSeconds = try container.decodeIfPresent(Int.self, forKey: .durationSeconds)
        issuedAtPeerClockNs = try container.decode(UInt64.self, forKey: .issuedAtPeerClockNs)
    }
}

enum RigPresenceCommandCodec {
    static let commandType = "com.rigcapture.sync.presence.v1"

    static func encode(_ payload: RigPresencePayload) throws -> Data {
        try JSONEncoder().encode(payload)
    }

    static func decode(type: String, payload: Data) throws -> RigPresencePayload? {
        guard type == commandType else {
            return nil
        }

        return try JSONDecoder().decode(RigPresencePayload.self, from: payload)
    }
}

struct RigPresenceMemberSummary: Identifiable, Equatable {
    let id: String
    let groupID: String
    let role: SyncCaptureRole
    let isReady: Bool
    let durationSeconds: Int?
    let issuedAtPeerClockNs: UInt64
    let lastSeenPeerClockNs: UInt64

    init(payload: RigPresencePayload, receivedAtPeerClockNs: UInt64) {
        id = payload.senderPeerID
        groupID = payload.groupID
        role = payload.role
        isReady = payload.isReady
        durationSeconds = payload.durationSeconds
        issuedAtPeerClockNs = payload.issuedAtPeerClockNs
        lastSeenPeerClockNs = receivedAtPeerClockNs
    }

    var roleText: String {
        role.title
    }

    var readinessText: String {
        isReady ? "ready" : "not ready"
    }

    var durationText: String {
        guard let durationSeconds else {
            return "Manual"
        }

        return "\(durationSeconds)s"
    }

    var detailText: String {
        "\(roleText) - \(readinessText) - \(durationText)"
    }
}

struct RigPresenceDirectory: Equatable {
    private var membersByPeerID: [String: RigPresenceMemberSummary] = [:]

    mutating func upsert(_ payload: RigPresencePayload, receivedAtPeerClockNs: UInt64) {
        membersByPeerID[payload.senderPeerID] = RigPresenceMemberSummary(
            payload: payload,
            receivedAtPeerClockNs: receivedAtPeerClockNs
        )
    }

    mutating func removeAll() {
        membersByPeerID.removeAll()
    }

    func members(
        matching settings: SyncGroupSettings,
        nowPeerClockNs: UInt64,
        staleAfterNs: UInt64
    ) -> [RigPresenceMemberSummary] {
        let groupID = settings.normalizedGroupID
        return membersByPeerID.values
            .filter { member in
                guard member.groupID == groupID else {
                    return false
                }

                guard nowPeerClockNs >= member.lastSeenPeerClockNs else {
                    return true
                }

                return nowPeerClockNs - member.lastSeenPeerClockNs <= staleAfterNs
            }
            .sorted { lhs, rhs in
                if lhs.role != rhs.role {
                    return lhs.role == .controller
                }

                return lhs.id < rhs.id
            }
    }
}
