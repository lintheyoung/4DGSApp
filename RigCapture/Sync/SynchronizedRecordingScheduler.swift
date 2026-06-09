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
    let scheduledStartPeerClockNs: UInt64
    let scheduledStopPeerClockNs: UInt64?
    let slotID: UInt64
    let durationSeconds: Int?

    enum CodingKeys: String, CodingKey {
        case scheduledStartPeerClockNs = "scheduled_start_peerclock_ns"
        case scheduledStopPeerClockNs = "scheduled_stop_peerclock_ns"
        case slotID = "slot_id"
        case durationSeconds = "duration_seconds"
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
            durationSeconds: duration.seconds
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
