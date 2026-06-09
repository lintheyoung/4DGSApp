import Foundation

enum ScheduledCaptureDecision: Equatable {
    case waitForStart
    case record
    case stop
}

struct ScheduledCaptureGate: Equatable {
    let schedule: SynchronizedRecordingSchedule

    func decision(forPeerClockTimeNs peerClockTimeNs: UInt64) -> ScheduledCaptureDecision {
        guard peerClockTimeNs >= schedule.scheduledStartPeerClockNs else {
            return .waitForStart
        }

        if let stopNs = schedule.scheduledStopPeerClockNs,
           peerClockTimeNs >= stopNs {
            return .stop
        }

        return .record
    }

    func elapsedSeconds(forPeerClockTimeNs peerClockTimeNs: UInt64) -> Double {
        guard peerClockTimeNs >= schedule.scheduledStartPeerClockNs else {
            return 0
        }

        let elapsedNs = peerClockTimeNs - schedule.scheduledStartPeerClockNs
        return Double(elapsedNs) / 1_000_000_000
    }
}
