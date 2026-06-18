import AVFoundation
import SwiftUI

struct CaptureDashboardView: View {
    let captureSession: AVCaptureSession
    let readinessText: String
    let canStartRecording: Bool
    let cameraSummary: CaptureDashboardCameraSummary
    let syncSummary: CaptureDashboardSyncSummary
    let recordingSummary: CaptureDashboardRecordingSummary
    let manualSummary: CaptureDashboardManualSummary
    let focusControl: CaptureDashboardFocusControlPresentation
    let primaryAction: CaptureDashboardPrimaryActionPresentation
    let isPreviewVisible: Bool
    let syncControlsDisabled: Bool
    @Binding var syncGroupSettings: SyncGroupSettings
    @Binding var syncDuration: SynchronizedRecordingDuration
    @Binding var usesManualFocus: Bool
    @Binding var manualLensPosition: Double
    let lockCurrentFocusAction: (() -> Void)?
    let requestAccessAction: (() -> Void)?
    let scanAction: () -> Void
    let primaryActionHandler: () -> Void
    let exportAction: () -> Void
    let cameraCardAction: () -> Void
    let syncCardAction: () -> Void
    let recordingCardAction: () -> Void
    let manualCardAction: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                header
                preview
                focusControlView
                cardGrid
                actionArea
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
        }
        .background(Color(.systemGroupedBackground))
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text("RigCapture")
                    .font(.largeTitle)
                    .fontWeight(.bold)

                HStack(spacing: 6) {
                    Image(systemName: canStartRecording ? "checkmark.circle.fill" : "exclamationmark.circle")
                        .foregroundStyle(canStartRecording ? .green : .secondary)
                    Text(readinessText)
                        .font(.subheadline)
                        .foregroundStyle(canStartRecording ? .green : .secondary)
                        .lineLimit(2)
                }
            }

            Spacer(minLength: 0)

            HStack(spacing: 8) {
                Button(action: scanAction) {
                    Image(systemName: "camera.viewfinder")
                        .font(.headline)
                        .frame(width: 28, height: 28)
                }
                .buttonStyle(.bordered)

                if let requestAccessAction {
                    Button(action: requestAccessAction) {
                        Image(systemName: "lock.open")
                            .font(.headline)
                            .frame(width: 28, height: 28)
                    }
                    .buttonStyle(.bordered)
                }
            }
        }
    }

    @ViewBuilder
    private var preview: some View {
        if isPreviewVisible {
            CameraPreviewView(session: captureSession)
                .aspectRatio(16.0 / 9.0, contentMode: .fit)
                .frame(maxWidth: .infinity)
                .background(Color.black)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        } else {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.black)
                .aspectRatio(16.0 / 9.0, contentMode: .fit)
                .overlay {
                    Text("Preview hidden")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
        }
    }

    private var focusControlView: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: "scope")
                    .font(.headline)
                    .foregroundStyle(.orange)
                    .frame(width: 22)

                VStack(alignment: .leading, spacing: 2) {
                    Text(focusControl.title)
                        .font(.caption)
                        .fontWeight(.semibold)
                        .foregroundStyle(.secondary)

                    Text(focusControl.valueText)
                        .font(.subheadline.monospacedDigit())
                        .fontWeight(.semibold)
                }

                Spacer(minLength: 0)

                Text(focusControl.statusText)
                    .font(.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(usesManualFocus ? .orange : .secondary)

                if usesManualFocus {
                    Toggle("Manual Focus", isOn: $usesManualFocus)
                        .labelsHidden()
                } else {
                    Button("Lock Current") {
                        lockCurrentFocusAction?()
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .disabled(lockCurrentFocusAction == nil)
                }
            }

            FocusDialView(value: $manualLensPosition)
                .disabled(!usesManualFocus)
                .opacity(usesManualFocus ? 1 : 0.42)

            Text(focusControl.hintText)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(12)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private var cardGrid: some View {
        LazyVGrid(
            columns: [
                GridItem(.flexible(), spacing: 10),
                GridItem(.flexible(), spacing: 10)
            ],
            spacing: 10
        ) {
            DashboardStatusCard(
                title: cameraSummary.title,
                primaryText: cameraSummary.primaryText,
                secondaryText: cameraSummary.secondaryText,
                symbolName: cameraSummary.symbolName,
                tint: .blue,
                action: cameraCardAction
            )
            DashboardSyncControlCard(
                summary: syncSummary,
                groupSettings: $syncGroupSettings,
                duration: $syncDuration,
                isDisabled: syncControlsDisabled,
                action: syncCardAction
            )
            DashboardStatusCard(
                title: recordingSummary.title,
                primaryText: recordingSummary.primaryText,
                secondaryText: recordingSummary.secondaryText,
                symbolName: recordingSummary.symbolName,
                tint: recordingSummary.canExport ? .green : .red,
                action: recordingCardAction
            )
            DashboardStatusCard(
                title: manualSummary.title,
                primaryText: manualSummary.primaryText,
                secondaryText: manualSummary.secondaryText,
                symbolName: manualSummary.symbolName,
                tint: .orange,
                action: manualCardAction
            )
        }
    }

    private var actionArea: some View {
        VStack(spacing: 10) {
            Button(action: primaryActionHandler) {
                Label(primaryAction.title, systemImage: primaryAction.systemImage)
                    .font(.headline)
                    .frame(maxWidth: .infinity, minHeight: 54)
            }
            .buttonStyle(.borderedProminent)
            .disabled(!primaryAction.isEnabled)

            if recordingSummary.canExport {
                Button(action: exportAction) {
                    Label("Export Session", systemImage: "square.and.arrow.up")
                        .font(.headline)
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.bordered)
            }
        }
    }
}
