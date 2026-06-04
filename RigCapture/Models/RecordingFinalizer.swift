import Foundation

struct RecordingCountersSnapshot: Equatable {
    let frameCount: Int
    let droppedFrameEstimate: Int
    let firstPTSSeconds: Double?
    let lastPTSSeconds: Double?

    init(
        frameCount: Int,
        droppedFrameEstimate: Int,
        firstPTSSeconds: Double? = nil,
        lastPTSSeconds: Double? = nil
    ) {
        self.frameCount = frameCount
        self.droppedFrameEstimate = droppedFrameEstimate
        self.firstPTSSeconds = firstPTSSeconds
        self.lastPTSSeconds = lastPTSSeconds
    }

    static let zero = RecordingCountersSnapshot(frameCount: 0, droppedFrameEstimate: 0)
}

struct RecordingFinalizationFailure: Equatable {
    let component: String
    let message: String
}

struct RecordingFailureStopRequestState: Equatable {
    var finalizingFailure: RecordingFinalizationFailure?
    var didBeginStopping: Bool
    var didRequestFailureStop: Bool

    mutating func recordFinalizationFailure(component: String, message: String) {
        guard finalizingFailure == nil else { return }
        finalizingFailure = RecordingFinalizationFailure(component: component, message: message)
    }

    mutating func requestFailureStop(component: String, message: String) -> Bool {
        recordFinalizationFailure(component: component, message: message)

        guard !didBeginStopping, !didRequestFailureStop else { return false }
        didRequestFailureStop = true
        return true
    }
}

enum RecordingFinalizer {
    private static let frameRateToleranceFPS = 0.5

    static func finalizedManifest(
        _ manifest: SessionManifest,
        endedAt: Date,
        durationSeconds: TimeInterval,
        counters: RecordingCountersSnapshot,
        imuSampleCount: Int,
        extraWarnings: [String],
        failure: RecordingFinalizationFailure?
    ) -> SessionManifest {
        var manifest = manifest
        manifest.endedAtWallTime = ISO8601DateFormatter().string(from: endedAt)
        manifest.selectedFormat.actualFPSEstimate = actualFPS(
            counters: counters,
            fallbackDurationSeconds: durationSeconds
        )
        manifest.recordingStats = RecordingStats(
            durationSeconds: durationSeconds,
            frameCount: counters.frameCount,
            droppedFrameEstimate: counters.droppedFrameEstimate,
            imuSampleCount: imuSampleCount
        )
        manifest.warnings.append(contentsOf: extraWarnings)
        appendFrameRateWarningIfNeeded(to: &manifest)

        if let failure {
            manifest.status = "failed"
            manifest.failedComponent = failure.component
            manifest.warnings.append("failure: \(failure.message)")
        } else {
            manifest.status = "completed"
            manifest.failedComponent = nil
        }

        return manifest
    }

    private static func actualFPS(
        counters: RecordingCountersSnapshot,
        fallbackDurationSeconds: TimeInterval
    ) -> Double? {
        if counters.frameCount > 1,
           let firstPTSSeconds = counters.firstPTSSeconds,
           let lastPTSSeconds = counters.lastPTSSeconds,
           lastPTSSeconds > firstPTSSeconds {
            return Double(counters.frameCount - 1) / (lastPTSSeconds - firstPTSSeconds)
        }

        return fallbackDurationSeconds > 0
            ? Double(counters.frameCount) / fallbackDurationSeconds
            : nil
    }

    private static func appendFrameRateWarningIfNeeded(to manifest: inout SessionManifest) {
        guard let actualFPS = manifest.selectedFormat.actualFPSEstimate else { return }

        let targetFPS = manifest.selectedFormat.targetFPS
        guard targetFPS.isFinite, actualFPS.isFinite else { return }
        guard abs(actualFPS - targetFPS) > frameRateToleranceFPS else { return }

        manifest.warnings.append(String(
            format: "frame_rate_out_of_tolerance: target=%.3f actual=%.3f tolerance=%.3f",
            targetFPS,
            actualFPS,
            frameRateToleranceFPS
        ))
    }
}
