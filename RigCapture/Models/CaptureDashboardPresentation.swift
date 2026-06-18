import Foundation

struct CaptureDashboardCameraSummary: Equatable {
    let title = "Camera"
    let primaryText: String
    let secondaryText: String
    let symbolName = "camera.fill"

    init(selection: CaptureFormatSelection?) {
        guard let selection else {
            primaryText = "No format"
            secondaryText = "Scan device"
            return
        }

        let format = selection.format
        primaryText = "\(Self.capitalized(format.cameraPosition)) \(Self.capitalized(format.lens))"
        secondaryText = "\(format.width)x\(format.height) - \(Self.formattedFPS(selection.targetFPS)) fps"
    }

    private static func formattedFPS(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(0...1)))
    }

    private static func capitalized(_ value: String) -> String {
        value
            .replacingOccurrences(of: "_", with: " ")
            .split(separator: " ")
            .map { $0.prefix(1).uppercased() + $0.dropFirst() }
            .joined(separator: " ")
    }
}

struct CaptureDashboardManualSummary: Equatable {
    let title = "Manual"
    let primaryText: String
    let secondaryText: String
    let symbolName = "slider.horizontal.3"

    init(
        exposurePreset: ExposurePreset,
        usesManualISO: Bool,
        manualISO: Double,
        usesManualWhiteBalance: Bool,
        manualWhiteBalanceTemperature: Double,
        manualWhiteBalanceTint: Double,
        usesManualFocus: Bool,
        manualLensPosition: Double,
        manualZoomFactor: Double
    ) {
        let shutterText = exposurePreset == .auto ? "Auto shutter" : exposurePreset.title
        let isoText = usesManualISO ? "ISO \(Self.formattedInteger(manualISO))" : "Auto ISO"
        let whiteBalanceText = usesManualWhiteBalance
            ? "WB \(Self.formattedInteger(manualWhiteBalanceTemperature))K"
            : "WB lock"
        let focusText = usesManualFocus
            ? "Focus \(manualLensPosition.formatted(.number.precision(.fractionLength(2))))"
            : "Focus lock"
        let zoomText = "\(manualZoomFactor.formatted(.number.precision(.fractionLength(2))))x"

        primaryText = "\(shutterText) - \(isoText)"
        secondaryText = "\(whiteBalanceText) - \(focusText) - \(zoomText)"
    }

    private static func formattedInteger(_ value: Double) -> String {
        value.formatted(
            .number
                .grouping(.never)
                .precision(.fractionLength(0))
        )
    }
}

struct CaptureDashboardFocusControlPresentation: Equatable {
    let title = "Focus"
    let statusText: String
    let valueText: String
    let hintText: String

    init(usesManualFocus: Bool, manualLensPosition: Double, observedLensPosition: Double?) {
        if usesManualFocus {
            statusText = "Manual"
            valueText = "Lens \(FocusDialValue.formatted(manualLensPosition))"
            hintText = "Drag the dial while watching preview."
        } else if let observedLensPosition {
            statusText = "Auto"
            valueText = "Auto Lens \(FocusDialValue.formatted(observedLensPosition))"
            hintText = "Tap Lock Current to hold this focus, then fine tune with the dial."
        } else {
            statusText = "Auto"
            valueText = "Auto Lens --"
            hintText = "Waiting for preview focus telemetry."
        }
    }
}

struct CaptureDashboardRecordingSummary: Equatable {
    let title = "Recording"
    let primaryText: String
    let secondaryText: String
    let symbolName: String
    let canExport: Bool

    init(state: RecordingState, frameCount: Int, droppedFrameEstimate: Int) {
        canExport = {
            if case .completed = state {
                return true
            }
            return false
        }()

        switch state {
        case .idle:
            primaryText = "Idle"
            symbolName = "record.circle"
        case .preparing:
            primaryText = "Preparing"
            symbolName = "hourglass"
        case .recording:
            primaryText = "Recording"
            symbolName = "record.circle.fill"
        case .stopping:
            primaryText = "Stopping"
            symbolName = "hourglass"
        case .completed:
            primaryText = "Completed"
            symbolName = "checkmark.circle.fill"
        case .failed(let component, let message):
            primaryText = "Failed: \(component)"
            secondaryText = message
            symbolName = "exclamationmark.triangle.fill"
            return
        }

        secondaryText = "\(frameCount) frames - \(droppedFrameEstimate) dropped"
    }
}

struct CaptureDashboardSyncSummary: Equatable {
    let title = "Sync"
    let primaryText: String
    let secondaryText: String
    let roleText: String
    let durationText: String
    let symbolName: String

    init(
        presentation: SynchronizedRecordingPresentation,
        groupSettings: SyncGroupSettings = .default,
        duration: SynchronizedRecordingDuration = .seconds(10)
    ) {
        if presentation.rigMembers.isEmpty {
            let peerLabel = presentation.peerCountText == "1" ? "peer" : "peers"
            primaryText = "\(presentation.statusText) - \(presentation.peerCountText) \(peerLabel)"
        } else {
            let peerLabel = presentation.rigMembers.count == 1 ? "rig peer" : "rig peers"
            primaryText = "\(presentation.statusText) - \(presentation.rigMemberCountText) \(peerLabel)"
        }
        roleText = groupSettings.role.title
        durationText = duration.title

        if presentation.slotText != "--" {
            secondaryText = "Countdown \(presentation.countdownText) - RTT \(presentation.rttText)"
            symbolName = "timer"
        } else {
            secondaryText = "RTT \(presentation.rttText) - \(presentation.confidenceText)"
            symbolName = presentation.canArm ? "point.3.connected.trianglepath.dotted" : "antenna.radiowaves.left.and.right"
        }
    }
}

enum CaptureDashboardPrimaryActionMode: Equatable {
    case armSynchronizedRecording
    case startLocalRecording
    case stopRecording
    case disabled
}

struct CaptureDashboardPrimaryActionPresentation: Equatable {
    let title: String
    let systemImage: String
    let isEnabled: Bool
    let mode: CaptureDashboardPrimaryActionMode

    init(recordingControl: RecordingControlPresentation, syncCanArm: Bool) {
        if recordingControl.title == "Stop Recording" {
            title = recordingControl.title
            systemImage = recordingControl.systemImage
            isEnabled = recordingControl.isEnabled
            mode = .stopRecording
            return
        }

        guard recordingControl.isEnabled else {
            title = recordingControl.title
            systemImage = recordingControl.systemImage
            isEnabled = false
            mode = .disabled
            return
        }

        if syncCanArm {
            title = "Start Sync Recording"
            systemImage = "timer"
            isEnabled = true
            mode = .armSynchronizedRecording
        } else {
            title = recordingControl.title
            systemImage = recordingControl.systemImage
            isEnabled = true
            mode = .startLocalRecording
        }
    }
}
