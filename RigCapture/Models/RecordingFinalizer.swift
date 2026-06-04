import Foundation

struct RecordingCountersSnapshot: Equatable {
    let frameCount: Int
    let droppedFrameEstimate: Int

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
        manifest.selectedFormat.actualFPSEstimate = durationSeconds > 0
            ? Double(counters.frameCount) / durationSeconds
            : nil
        manifest.recordingStats = RecordingStats(
            durationSeconds: durationSeconds,
            frameCount: counters.frameCount,
            droppedFrameEstimate: counters.droppedFrameEstimate,
            imuSampleCount: imuSampleCount
        )
        manifest.warnings.append(contentsOf: extraWarnings)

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
}
