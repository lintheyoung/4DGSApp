import Foundation

struct TorchCueStep: Equatable {
    let isOn: Bool
    let durationMilliseconds: Int
}

struct TorchCuePattern: Equatable {
    let steps: [TorchCueStep]

    var totalDurationMilliseconds: Int {
        steps.reduce(0) { $0 + $1.durationMilliseconds }
    }

    var totalDurationNs: UInt64 {
        UInt64(totalDurationMilliseconds) * 1_000_000
    }

    static func threeFlashes(
        onMilliseconds: Int = 120,
        offMilliseconds: Int = 180
    ) -> TorchCuePattern {
        var steps: [TorchCueStep] = []
        for _ in 0..<3 {
            steps.append(TorchCueStep(isOn: true, durationMilliseconds: onMilliseconds))
            steps.append(TorchCueStep(isOn: false, durationMilliseconds: offMilliseconds))
        }
        return TorchCuePattern(steps: steps)
    }
}

enum TorchCueTiming {
    static func delayNs(
        nowNs: UInt64,
        scheduledStartNs: UInt64,
        pattern: TorchCuePattern,
        safetyMarginNs: UInt64 = 100_000_000
    ) -> UInt64? {
        guard scheduledStartNs > nowNs else { return nil }

        let timeUntilStartNs = scheduledStartNs - nowNs
        let requiredLeadNs = pattern.totalDurationNs + safetyMarginNs
        guard timeUntilStartNs > requiredLeadNs else { return nil }

        return timeUntilStartNs - requiredLeadNs
    }
}
