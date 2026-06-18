import XCTest
@testable import RigCapture

final class CaptureDashboardPresentationTests: XCTestCase {
    func testCameraSummaryUsesSelectedFormat() {
        let selection = CaptureFormatSelection(
            format: CaptureFormatOption(
                cameraPosition: "back",
                lens: "wide",
                width: 1920,
                height: 1080,
                minFPS: 1,
                maxFPS: 120,
                supportsCustomExposure: true,
                supportsWhiteBalanceLock: true,
                supportsFocusLock: true
            ),
            targetFPS: 120,
            reason: "best_available_120fps_format"
        )

        let summary = CaptureDashboardCameraSummary(selection: selection)

        XCTAssertEqual(summary.title, "Camera")
        XCTAssertEqual(summary.primaryText, "Back Wide")
        XCTAssertEqual(summary.secondaryText, "1920x1080 - 120 fps")
        XCTAssertEqual(summary.symbolName, "camera.fill")
    }

    func testCameraSummaryShowsMissingFormat() {
        let summary = CaptureDashboardCameraSummary(selection: nil)

        XCTAssertEqual(summary.primaryText, "No format")
        XCTAssertEqual(summary.secondaryText, "Scan device")
        XCTAssertEqual(summary.symbolName, "camera.fill")
    }

    func testManualSummaryFormatsRequestedSettings() {
        let summary = CaptureDashboardManualSummary(
            exposurePreset: .oneThreeTwentieth,
            usesManualISO: true,
            manualISO: 100,
            usesManualWhiteBalance: true,
            manualWhiteBalanceTemperature: 5200,
            manualWhiteBalanceTint: 0,
            usesManualFocus: true,
            manualLensPosition: 0.8,
            manualZoomFactor: 1.25
        )

        XCTAssertEqual(summary.primaryText, "1/320 s - ISO 100")
        XCTAssertEqual(summary.secondaryText, "WB 5200K - Focus 0.80 - 1.25x")
        XCTAssertEqual(summary.symbolName, "slider.horizontal.3")
    }

    func testManualSummaryFormatsAutoAndLockedSettings() {
        let summary = CaptureDashboardManualSummary(
            exposurePreset: .auto,
            usesManualISO: false,
            manualISO: 100,
            usesManualWhiteBalance: false,
            manualWhiteBalanceTemperature: 5200,
            manualWhiteBalanceTint: 0,
            usesManualFocus: false,
            manualLensPosition: 1,
            manualZoomFactor: 1
        )

        XCTAssertEqual(summary.primaryText, "Auto shutter - Auto ISO")
        XCTAssertEqual(summary.secondaryText, "WB lock - Focus lock - 1.00x")
    }

    func testFocusControlPresentationShowsLockedState() {
        let presentation = CaptureDashboardFocusControlPresentation(
            usesManualFocus: false,
            manualLensPosition: 0.8,
            observedLensPosition: 0.42
        )

        XCTAssertEqual(presentation.title, "Focus")
        XCTAssertEqual(presentation.statusText, "Auto")
        XCTAssertEqual(presentation.valueText, "Auto Lens 0.42")
        XCTAssertEqual(presentation.hintText, "Tap Lock Current to hold this focus, then fine tune with the dial.")
    }

    func testFocusControlPresentationShowsWaitingAutofocusValue() {
        let presentation = CaptureDashboardFocusControlPresentation(
            usesManualFocus: false,
            manualLensPosition: 0.8,
            observedLensPosition: nil
        )

        XCTAssertEqual(presentation.statusText, "Auto")
        XCTAssertEqual(presentation.valueText, "Auto Lens --")
        XCTAssertEqual(presentation.hintText, "Waiting for preview focus telemetry.")
    }

    func testFocusControlPresentationShowsManualState() {
        let presentation = CaptureDashboardFocusControlPresentation(
            usesManualFocus: true,
            manualLensPosition: 0.804,
            observedLensPosition: 0.42
        )

        XCTAssertEqual(presentation.title, "Focus")
        XCTAssertEqual(presentation.statusText, "Manual")
        XCTAssertEqual(presentation.valueText, "Lens 0.80")
        XCTAssertEqual(presentation.hintText, "Drag the dial while watching preview.")
    }

    func testRecordingSummaryShowsCompletedExportAvailability() {
        let summary = CaptureDashboardRecordingSummary(
            state: .completed(sessionURL: URL(fileURLWithPath: "/tmp/session")),
            frameCount: 1198,
            droppedFrameEstimate: 1
        )

        XCTAssertEqual(summary.primaryText, "Completed")
        XCTAssertEqual(summary.secondaryText, "1198 frames - 1 dropped")
        XCTAssertTrue(summary.canExport)
        XCTAssertEqual(summary.symbolName, "checkmark.circle.fill")
    }

    func testRecordingSummaryShowsFailureDetails() {
        let summary = CaptureDashboardRecordingSummary(
            state: .failed(component: "video", message: "writer failed"),
            frameCount: 10,
            droppedFrameEstimate: 0
        )

        XCTAssertEqual(summary.primaryText, "Failed: video")
        XCTAssertEqual(summary.secondaryText, "writer failed")
        XCTAssertFalse(summary.canExport)
        XCTAssertEqual(summary.symbolName, "exclamationmark.triangle.fill")
    }

    func testSyncSummaryShowsCountdownWhenArmed() {
        let schedule = SynchronizedRecordingSchedule(
            scheduledStartPeerClockNs: 110_000_000_000,
            scheduledStopPeerClockNs: 120_000_000_000,
            slotID: 11,
            durationSeconds: 10,
            minimumLeadSeconds: 5,
            slotIntervalSeconds: 10
        )
        let presentation = SynchronizedRecordingPresentation(
            snapshot: SyncClockSnapshot(
                source: "peerclock",
                status: .synced,
                localPeerID: "local",
                coordinatorPeerID: "coord",
                isCoordinator: false,
                offsetMs: 0.5,
                rttMs: 6.25,
                confidence: 0.75,
                capturedAtPeerClockNs: 105_500_000_000,
                peerCount: 1
            ),
            schedule: schedule,
            nowNs: 105_500_000_000
        )

        let summary = CaptureDashboardSyncSummary(presentation: presentation)

        XCTAssertEqual(summary.primaryText, "Synced - 1 peer")
        XCTAssertEqual(summary.secondaryText, "Countdown 4.50 s - RTT 6.25 ms")
        XCTAssertEqual(summary.symbolName, "timer")
    }

    func testSyncSummaryExposesRoleAndDurationForDashboardControls() {
        let presentation = SynchronizedRecordingPresentation(
            snapshot: SyncClockSnapshot(
                source: "peerclock",
                status: .synced,
                localPeerID: "local",
                coordinatorPeerID: "coord",
                isCoordinator: false,
                offsetMs: 0.5,
                rttMs: 6.25,
                confidence: 0.75,
                capturedAtPeerClockNs: 105_500_000_000,
                peerCount: 1
            ),
            schedule: nil,
            nowNs: 105_500_000_000
        )

        let summary = CaptureDashboardSyncSummary(
            presentation: presentation,
            groupSettings: SyncGroupSettings(groupID: "rig-01", role: .participant),
            duration: .seconds(20)
        )

        XCTAssertEqual(summary.roleText, "Participant")
        XCTAssertEqual(summary.durationText, "20s")
    }

    func testSyncSummaryPrefersRigPresenceMemberCountWhenAvailable() {
        let presentation = SynchronizedRecordingPresentation(
            snapshot: SyncClockSnapshot(
                source: "peerclock",
                status: .synced,
                localPeerID: "local",
                coordinatorPeerID: "coord",
                isCoordinator: false,
                offsetMs: 0.5,
                rttMs: 6.25,
                confidence: 0.75,
                capturedAtPeerClockNs: 105_500_000_000,
                peerCount: 3
            ),
            schedule: nil,
            nowNs: 105_500_000_000,
            rigMembers: [
                RigPresenceMemberSummary(
                    payload: RigPresencePayload(
                        senderPeerID: "peer-a",
                        groupID: "rig-01",
                        role: .participant,
                        isReady: true,
                        durationSeconds: 10,
                        issuedAtPeerClockNs: 105_000_000_000
                    ),
                    receivedAtPeerClockNs: 105_000_000_000
                )
            ]
        )

        let summary = CaptureDashboardSyncSummary(presentation: presentation)

        XCTAssertEqual(summary.primaryText, "Synced - 1 rig peer")
    }

    func testPrimaryActionPrefersSynchronizedRecordingWhenAvailable() {
        let action = CaptureDashboardPrimaryActionPresentation(
            recordingControl: RecordingControlPresentation(
                state: .idle,
                canStartRecording: true
            ),
            syncCanArm: true
        )

        XCTAssertEqual(action.mode, .armSynchronizedRecording)
        XCTAssertEqual(action.title, "Start Sync Recording")
        XCTAssertEqual(action.systemImage, "timer")
        XCTAssertTrue(action.isEnabled)
    }

    func testPrimaryActionFallsBackToLocalRecordingWhenSyncUnavailable() {
        let action = CaptureDashboardPrimaryActionPresentation(
            recordingControl: RecordingControlPresentation(
                state: .idle,
                canStartRecording: true
            ),
            syncCanArm: false
        )

        XCTAssertEqual(action.mode, .startLocalRecording)
        XCTAssertEqual(action.title, "Start Recording")
        XCTAssertEqual(action.systemImage, "record.circle")
        XCTAssertTrue(action.isEnabled)
    }

    func testPrimaryActionKeepsStopRecordingPriority() {
        let action = CaptureDashboardPrimaryActionPresentation(
            recordingControl: RecordingControlPresentation(
                state: .recording(startedAt: Date(timeIntervalSince1970: 0)),
                canStartRecording: false
            ),
            syncCanArm: true
        )

        XCTAssertEqual(action.mode, .stopRecording)
        XCTAssertEqual(action.title, "Stop Recording")
        XCTAssertEqual(action.systemImage, "stop.circle")
        XCTAssertTrue(action.isEnabled)
    }

    func testPrimaryActionRemainsDisabledWhenReadinessFails() {
        let action = CaptureDashboardPrimaryActionPresentation(
            recordingControl: RecordingControlPresentation(
                state: .idle,
                canStartRecording: false
            ),
            syncCanArm: true
        )

        XCTAssertEqual(action.mode, .disabled)
        XCTAssertEqual(action.title, "Start Recording")
        XCTAssertFalse(action.isEnabled)
    }
}
