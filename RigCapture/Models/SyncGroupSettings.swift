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
