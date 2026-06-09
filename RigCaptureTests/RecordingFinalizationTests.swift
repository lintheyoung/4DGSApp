import XCTest
@testable import RigCapture

final class RecordingFinalizationTests: XCTestCase {
    func testFailureStopRequestDuringStopRecordsFailureWithoutStartingAnotherStop() {
        var state = RecordingFailureStopRequestState(
            finalizingFailure: nil,
            didBeginStopping: true,
            didRequestFailureStop: false
        )

        let shouldStartStop = state.requestFailureStop(component: "frames", message: "append failed")

        XCTAssertFalse(shouldStartStop)
        XCTAssertEqual(state.finalizingFailure, RecordingFinalizationFailure(component: "frames", message: "append failed"))
        XCTAssertFalse(state.didRequestFailureStop)
    }

    func testFinalizedManifestUsesCounterSnapshotForStatsAndFPS() {
        let startedAt = Date(timeIntervalSince1970: 100)
        let endedAt = Date(timeIntervalSince1970: 104)
        let manifest = makeManifest(startedAt: startedAt, targetFPS: 30)

        let finalized = RecordingFinalizer.finalizedManifest(
            manifest,
            endedAt: endedAt,
            durationSeconds: endedAt.timeIntervalSince(startedAt),
            counters: RecordingCountersSnapshot(frameCount: 120, droppedFrameEstimate: 3),
            imuSampleCount: 480,
            extraWarnings: ["video_finish_failed: synthetic"],
            failure: RecordingFinalizationFailure(component: "video", message: "synthetic")
        )

        XCTAssertEqual(finalized.status, "failed")
        XCTAssertEqual(finalized.failedComponent, "video")
        XCTAssertEqual(finalized.recordingStats.frameCount, 120)
        XCTAssertEqual(finalized.recordingStats.droppedFrameEstimate, 3)
        XCTAssertEqual(finalized.recordingStats.imuSampleCount, 480)
        XCTAssertEqual(finalized.recordingStats.durationSeconds, 4, accuracy: 0.0001)
        XCTAssertEqual(finalized.selectedFormat.actualFPSEstimate ?? 0, 30, accuracy: 0.0001)
        XCTAssertEqual(finalized.warnings, [
            "existing_warning",
            "video_finish_failed: synthetic",
            "failure: synthetic"
        ])
    }

    func testFinalizedManifestUsesFramePTSForActualFPS() {
        let startedAt = Date(timeIntervalSince1970: 100)
        let endedAt = Date(timeIntervalSince1970: 104)
        let manifest = makeManifest(startedAt: startedAt)

        let finalized = RecordingFinalizer.finalizedManifest(
            manifest,
            endedAt: endedAt,
            durationSeconds: endedAt.timeIntervalSince(startedAt),
            counters: RecordingCountersSnapshot(
                frameCount: 121,
                droppedFrameEstimate: 0,
                firstPTSSeconds: 50,
                lastPTSSeconds: 51
            ),
            imuSampleCount: 400,
            extraWarnings: [],
            failure: nil
        )

        XCTAssertEqual(finalized.selectedFormat.actualFPSEstimate ?? 0, 120, accuracy: 0.0001)
        XCTAssertFalse(finalized.warnings.contains { $0.hasPrefix("frame_rate_out_of_tolerance") })
    }

    func testFinalizedManifestWarnsWhenActualFPSIsOutsideTolerance() {
        let startedAt = Date(timeIntervalSince1970: 100)
        let endedAt = Date(timeIntervalSince1970: 104)
        let manifest = makeManifest(startedAt: startedAt)

        let finalized = RecordingFinalizer.finalizedManifest(
            manifest,
            endedAt: endedAt,
            durationSeconds: endedAt.timeIntervalSince(startedAt),
            counters: RecordingCountersSnapshot(
                frameCount: 201,
                droppedFrameEstimate: 0,
                firstPTSSeconds: 50,
                lastPTSSeconds: 51
            ),
            imuSampleCount: 400,
            extraWarnings: [],
            failure: nil
        )

        XCTAssertEqual(finalized.selectedFormat.actualFPSEstimate ?? 0, 200, accuracy: 0.0001)
        XCTAssertTrue(finalized.warnings.contains { $0.hasPrefix("frame_rate_out_of_tolerance") })
    }

    private func makeManifest(startedAt: Date, targetFPS: Double = 120) -> SessionManifest {
        SessionManifest(
            schemaVersion: 1,
            appVersion: "0.1.0",
            sessionID: "session_test",
            status: "recording",
            captureMode: "manual_high_fps",
            deviceLabel: "iphone_00",
            cameraID: "iphone_00",
            rigID: nil,
            sync: SessionManifest.Sync(status: "not_configured", source: "none", timeModelID: nil),
            startedAtWallTime: ISO8601DateFormatter().string(from: startedAt),
            endedAtWallTime: nil,
            selectedFormat: SessionManifest.SelectedFormat(
                cameraPosition: "back",
                lens: "wide",
                width: 1920,
                height: 1080,
                targetFPS: targetFPS,
                actualFPSEstimate: nil,
                selectionReason: "test"
            ),
            files: SessionManifest.Files(
                video: "video.mp4",
                audio: "audio.m4a",
                frames: "frames.jsonl",
                imu: "imu.jsonl",
                cameraParams: "camera_params.jsonl",
                deviceCapabilities: "device_capabilities.json",
                depthFrames: "depth_frames.jsonl"
            ),
            recordingStats: RecordingStats(durationSeconds: 0, frameCount: 0, droppedFrameEstimate: 0, imuSampleCount: 0),
            warnings: ["existing_warning"],
            failedComponent: nil
        )
    }
}
