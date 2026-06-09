import Foundation

enum ScheduledCaptureDecision: Equatable {
    case waitForStart
    case record
    case stop
}

struct ScheduledSampleTiming: Equatable {
    let callbackPeerClockTimeNs: UInt64
    let samplePTSSeconds: Double
    let hostTimeSeconds: Double

    var estimatedSamplePeerClockTimeNs: UInt64 {
        guard samplePTSSeconds.isFinite, hostTimeSeconds.isFinite else {
            return callbackPeerClockTimeNs
        }

        let callbackLagSeconds = max(0, hostTimeSeconds - samplePTSSeconds)
        guard callbackLagSeconds.isFinite, callbackLagSeconds > 0 else {
            return callbackPeerClockTimeNs
        }

        let callbackLagNs = UInt64((callbackLagSeconds * 1_000_000_000).rounded())
        guard callbackPeerClockTimeNs > callbackLagNs else {
            return 0
        }

        return callbackPeerClockTimeNs - callbackLagNs
    }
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

    func decision(forSampleTiming timing: ScheduledSampleTiming) -> ScheduledCaptureDecision {
        decision(forPeerClockTimeNs: timing.estimatedSamplePeerClockTimeNs)
    }

    func elapsedSeconds(forPeerClockTimeNs peerClockTimeNs: UInt64) -> Double {
        guard peerClockTimeNs >= schedule.scheduledStartPeerClockNs else {
            return 0
        }

        let elapsedNs = peerClockTimeNs - schedule.scheduledStartPeerClockNs
        return Double(elapsedNs) / 1_000_000_000
    }

    func elapsedSeconds(forSampleTiming timing: ScheduledSampleTiming) -> Double {
        elapsedSeconds(forPeerClockTimeNs: timing.estimatedSamplePeerClockTimeNs)
    }
}
