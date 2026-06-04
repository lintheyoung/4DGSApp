import Foundation

enum RecordingWarmupDecision: Equatable {
    case discard
    case startOutputsAndDiscard
    case record
}

struct RecordingWarmupGate {
    let warmupDurationSeconds: Double
    let maxPTSHostLagSeconds: Double
    private(set) var discardedFrameCount = 0
    private(set) var discardedDurationSeconds = 0.0
    private(set) var isComplete = false

    private var firstPTSSeconds: Double?

    init(warmupDurationSeconds: Double, maxPTSHostLagSeconds: Double = 0.1) {
        self.warmupDurationSeconds = max(0, warmupDurationSeconds)
        self.maxPTSHostLagSeconds = max(0, maxPTSHostLagSeconds)
    }

    mutating func shouldRecordFrame(ptsSeconds: Double, hostTimeSeconds: Double? = nil) -> Bool {
        recordingDecision(
            ptsSeconds: ptsSeconds,
            hostTimeSeconds: hostTimeSeconds,
            outputsStarted: true
        ) == .record
    }

    mutating func recordingDecision(
        ptsSeconds: Double,
        hostTimeSeconds: Double? = nil,
        outputsStarted: Bool
    ) -> RecordingWarmupDecision {
        guard ptsSeconds.isFinite else {
            return .discard
        }

        guard warmupDurationSeconds > 0 else {
            isComplete = true
            guard outputsStarted else {
                discardedFrameCount += 1
                discardedDurationSeconds = 0
                return .startOutputsAndDiscard
            }
            return .record
        }

        guard !isComplete else {
            return outputsStarted ? .record : .startOutputsAndDiscard
        }

        guard let firstPTSSeconds else {
            self.firstPTSSeconds = ptsSeconds
            discardedFrameCount += 1
            discardedDurationSeconds = 0
            return .discard
        }

        let elapsed = max(0, ptsSeconds - firstPTSSeconds)
        guard elapsed >= warmupDurationSeconds else {
            discardedFrameCount += 1
            discardedDurationSeconds = elapsed
            return .discard
        }

        if let hostTimeSeconds {
            guard hostTimeSeconds.isFinite else {
                discardedFrameCount += 1
                discardedDurationSeconds = elapsed
                return .discard
            }

            let ptsHostLag = hostTimeSeconds - ptsSeconds
            if ptsHostLag > maxPTSHostLagSeconds {
                discardedFrameCount += 1
                discardedDurationSeconds = elapsed
                return .discard
            }
        }

        guard outputsStarted else {
            discardedFrameCount += 1
            discardedDurationSeconds = elapsed
            isComplete = true
            return .startOutputsAndDiscard
        }

        discardedDurationSeconds = elapsed
        isComplete = true
        return .record
    }

    mutating func reset() {
        firstPTSSeconds = nil
        discardedFrameCount = 0
        discardedDurationSeconds = 0
        isComplete = false
    }
}
