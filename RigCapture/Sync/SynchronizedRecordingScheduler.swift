import Foundation

enum SynchronizedRecordingDuration: Equatable, Hashable, Identifiable {
    case seconds(Int)
    case manual

    static let allCases: [SynchronizedRecordingDuration] = [
        .seconds(5),
        .seconds(10),
        .seconds(20),
        .manual
    ]

    var id: String {
        switch self {
        case let .seconds(seconds):
            return "\(seconds)s"
        case .manual:
            return "manual"
        }
    }

    var seconds: Int? {
        switch self {
        case let .seconds(seconds):
            return seconds
        case .manual:
            return nil
        }
    }

    var title: String {
        switch self {
        case let .seconds(seconds):
            return "\(seconds)s"
        case .manual:
            return "Manual"
        }
    }
}

struct SynchronizedRecordingSchedule: Codable, Equatable {
    let mode: String
    let minimumLeadSeconds: Double
    let slotIntervalSeconds: Double
    let scheduledStartPeerClockNs: UInt64
    let scheduledStopPeerClockNs: UInt64?
    let slotID: UInt64
    let durationSeconds: Int?

    init(
        scheduledStartPeerClockNs: UInt64,
        scheduledStopPeerClockNs: UInt64?,
        slotID: UInt64,
        durationSeconds: Int?,
        mode: String = "shared_slot",
        minimumLeadSeconds: Double = 0,
        slotIntervalSeconds: Double = 0
    ) {
        self.mode = mode
        self.minimumLeadSeconds = minimumLeadSeconds
        self.slotIntervalSeconds = slotIntervalSeconds
        self.scheduledStartPeerClockNs = scheduledStartPeerClockNs
        self.scheduledStopPeerClockNs = scheduledStopPeerClockNs
        self.slotID = slotID
        self.durationSeconds = durationSeconds
    }

    enum CodingKeys: String, CodingKey {
        case mode
        case minimumLeadSeconds = "minimum_lead_seconds"
        case slotIntervalSeconds = "slot_interval_seconds"
        case scheduledStartPeerClockNs = "scheduled_start_peerclock_ns"
        case scheduledStopPeerClockNs = "scheduled_stop_peerclock_ns"
        case slotID = "slot_id"
        case durationSeconds = "duration_seconds"
    }
}

struct SynchronizedRecordingRequest: Equatable {
    let schedule: SynchronizedRecordingSchedule
    let clockSnapshot: SyncClockSnapshot
}

struct SynchronizedRecordingCommandPayload: Codable, Equatable {
    let schemaVersion: Int
    let commandID: UUID
    let issuedAtPeerClockNs: UInt64
    let schedule: SynchronizedRecordingSchedule
    let groupID: String?
    let senderRole: SyncCaptureRole?

    init(
        commandID: UUID,
        issuedAtPeerClockNs: UInt64,
        schedule: SynchronizedRecordingSchedule,
        groupID: String? = nil,
        senderRole: SyncCaptureRole? = nil,
        schemaVersion: Int = 1
    ) {
        self.schemaVersion = schemaVersion
        self.commandID = commandID
        self.issuedAtPeerClockNs = issuedAtPeerClockNs
        self.schedule = schedule
        self.groupID = groupID
        self.senderRole = senderRole
    }

    enum CodingKeys: String, CodingKey {
        case schemaVersion = "schema_version"
        case commandID = "command_id"
        case issuedAtPeerClockNs = "issued_at_peerclock_ns"
        case schedule
        case groupID = "group_id"
        case senderRole = "sender_role"
    }
}

enum SynchronizedRecordingCommandCodec {
    static let commandType = "com.rigcapture.sync.record.schedule.v1"

    static func encode(_ payload: SynchronizedRecordingCommandPayload) throws -> Data {
        try JSONEncoder().encode(payload)
    }

    static func decode(type: String, payload: Data) throws -> SynchronizedRecordingCommandPayload? {
        guard type == commandType else {
            return nil
        }

        return try JSONDecoder().decode(SynchronizedRecordingCommandPayload.self, from: payload)
    }
}

enum SynchronizedOutputPrewarm {
    static func targetPeerClockNs(
        for schedule: SynchronizedRecordingSchedule,
        leadSeconds: Double
    ) -> UInt64 {
        guard leadSeconds.isFinite, leadSeconds > 0 else {
            return schedule.scheduledStartPeerClockNs
        }

        let leadNs = UInt64((leadSeconds * 1_000_000_000).rounded())
        guard schedule.scheduledStartPeerClockNs > leadNs else {
            return 0
        }

        return schedule.scheduledStartPeerClockNs - leadNs
    }

    static func delayNs(
        nowNs: UInt64,
        schedule: SynchronizedRecordingSchedule,
        leadSeconds: Double
    ) -> UInt64 {
        let targetNs = targetPeerClockNs(for: schedule, leadSeconds: leadSeconds)
        guard targetNs > nowNs else {
            return 0
        }

        return targetNs - nowNs
    }
}

struct SynchronizedRecordingScheduler {
    let minimumLeadSeconds: Double
    let slotIntervalSeconds: Double

    init(minimumLeadSeconds: Double = 5, slotIntervalSeconds: Double = 10) {
        precondition(minimumLeadSeconds >= 0)
        precondition(slotIntervalSeconds > 0)
        self.minimumLeadSeconds = minimumLeadSeconds
        self.slotIntervalSeconds = slotIntervalSeconds
    }

    func schedule(
        nowNs: UInt64,
        duration: SynchronizedRecordingDuration
    ) -> SynchronizedRecordingSchedule {
        let leadNs = nanoseconds(fromSeconds: minimumLeadSeconds)
        let slotNs = nanoseconds(fromSeconds: slotIntervalSeconds)
        let earliestStartNs = nowNs.addingReportingOverflow(leadNs).partialValue
        let slotID = roundedUpSlotID(for: earliestStartNs, slotNs: slotNs)
        let startNs = slotID.multipliedReportingOverflow(by: slotNs).partialValue

        let stopNs = duration.seconds.map { seconds -> UInt64 in
            startNs.addingReportingOverflow(UInt64(seconds) * 1_000_000_000).partialValue
        }

        return SynchronizedRecordingSchedule(
            scheduledStartPeerClockNs: startNs,
            scheduledStopPeerClockNs: stopNs,
            slotID: slotID,
            durationSeconds: duration.seconds,
            mode: "shared_slot",
            minimumLeadSeconds: minimumLeadSeconds,
            slotIntervalSeconds: slotIntervalSeconds
        )
    }

    private func nanoseconds(fromSeconds seconds: Double) -> UInt64 {
        UInt64((seconds * 1_000_000_000).rounded())
    }

    private func roundedUpSlotID(for timestampNs: UInt64, slotNs: UInt64) -> UInt64 {
        let quotient = timestampNs / slotNs
        let remainder = timestampNs % slotNs
        return remainder == 0 ? quotient : quotient + 1
    }
}
