import SwiftUI

struct CameraDashboardSheet: View {
    @Binding var selectedCaptureMode: CaptureModePreset
    @Binding var isPreviewVisible: Bool
    let capabilities: DeviceCapabilities?
    let selection: CaptureFormatSelection?
    let freeDiskBytes: Int64?
    let minimumFreeBytes: Int64
    let permissionStatus: PermissionStatus
    let isDisabled: Bool

    var body: some View {
        NavigationStack {
            List {
                CaptureModePickerView(selectedMode: $selectedCaptureMode)
                    .disabled(isDisabled)

                Section("Live Preview") {
                    Toggle("Show Preview", isOn: $isPreviewVisible)
                }

                CaptureConfigView(selection: selection)

                DeviceStatusView(
                    capabilities: capabilities,
                    selection: selection,
                    freeDiskBytes: freeDiskBytes,
                    minimumFreeBytes: minimumFreeBytes
                )

                PermissionStatusView(status: permissionStatus)
            }
            .navigationTitle("Camera")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}

struct SyncDashboardSheet: View {
    let presentation: SynchronizedRecordingPresentation
    @Binding var groupSettings: SyncGroupSettings
    @Binding var duration: SynchronizedRecordingDuration
    let isArmed: Bool
    let isBusy: Bool
    let armAction: () -> Void
    let cancelAction: () -> Void

    var body: some View {
        NavigationStack {
            List {
                SynchronizedRecordingView(
                    presentation: presentation,
                    groupSettings: $groupSettings,
                    duration: $duration,
                    isArmed: isArmed,
                    isBusy: isBusy,
                    armAction: armAction,
                    cancelAction: cancelAction
                )
            }
            .navigationTitle("Sync")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}

struct RecordingDashboardSheet: View {
    let state: RecordingState
    let frameCount: Int
    let droppedFrameEstimate: Int
    let readinessText: String

    var body: some View {
        NavigationStack {
            List {
                RecordingView(
                    state: state,
                    frameCount: frameCount,
                    droppedFrameEstimate: droppedFrameEstimate
                )

                Section("Readiness") {
                    Text(readinessText)
                        .foregroundStyle(.secondary)
                }

                ExportView(state: state)
            }
            .navigationTitle("Recording")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}

struct ManualDashboardSheet: View {
    @Binding var exposurePreset: ExposurePreset
    @Binding var usesManualISO: Bool
    @Binding var manualISO: Double
    @Binding var usesManualWhiteBalance: Bool
    @Binding var manualWhiteBalanceTemperature: Double
    @Binding var manualWhiteBalanceTint: Double
    @Binding var usesManualFocus: Bool
    @Binding var manualLensPosition: Double
    @Binding var manualZoomFactor: Double
    @Binding var autoParameterSettleEnabled: Bool
    let telemetryPresentation: CameraTelemetryPresentation
    let observedLensPosition: Double?
    let lockCurrentFocusAction: (() -> Void)?
    let isDisabled: Bool

    var body: some View {
        NavigationStack {
            List {
                CameraTelemetryView(presentation: telemetryPresentation)

                ManualCaptureControlsView(
                    exposurePreset: $exposurePreset,
                    usesManualISO: $usesManualISO,
                    manualISO: $manualISO,
                    usesManualWhiteBalance: $usesManualWhiteBalance,
                    manualWhiteBalanceTemperature: $manualWhiteBalanceTemperature,
                    manualWhiteBalanceTint: $manualWhiteBalanceTint,
                    usesManualFocus: $usesManualFocus,
                    manualLensPosition: $manualLensPosition,
                    manualZoomFactor: $manualZoomFactor,
                    autoParameterSettleEnabled: $autoParameterSettleEnabled,
                    observedLensPosition: observedLensPosition,
                    lockCurrentFocusAction: lockCurrentFocusAction
                )
                .disabled(isDisabled)
            }
            .navigationTitle("Manual")
            .navigationBarTitleDisplayMode(.inline)
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }
}
