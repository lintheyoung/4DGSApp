import SwiftUI

struct SynchronizedRecordingView: View {
    let presentation: SynchronizedRecordingPresentation
    @Binding var duration: SynchronizedRecordingDuration
    let isArmed: Bool
    let isBusy: Bool
    let armAction: () -> Void
    let cancelAction: () -> Void

    var body: some View {
        Section("Sync Recording") {
            Picker("Duration", selection: $duration) {
                ForEach(SynchronizedRecordingDuration.allCases) { duration in
                    Text(duration.title).tag(duration)
                }
            }
            .disabled(isArmed || isBusy)

            LabeledContent("Sync", value: presentation.statusText)
            LabeledContent("Coordinator", value: presentation.coordinatorText)
            LabeledContent("Local Peer", value: presentation.localPeerText)
            LabeledContent("Peers", value: presentation.peerCountText)
            LabeledContent("Offset", value: presentation.offsetText)
            LabeledContent("RTT", value: presentation.rttText)
            LabeledContent("Confidence", value: presentation.confidenceText)
            LabeledContent("Slot", value: presentation.slotText)
            LabeledContent("Countdown", value: presentation.countdownText)

            if isArmed {
                Button(role: .destructive) {
                    cancelAction()
                } label: {
                    Label("Cancel Sync Recording", systemImage: "xmark.circle")
                        .font(.headline)
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
            } else {
                Button {
                    armAction()
                } label: {
                    Label("Arm Sync Recording", systemImage: "timer")
                        .font(.headline)
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.borderedProminent)
                .disabled(!presentation.canArm || isBusy)
            }
        }
    }
}

#Preview {
    @Previewable @State var duration = SynchronizedRecordingDuration.seconds(10)

    List {
        SynchronizedRecordingView(
            presentation: SynchronizedRecordingPresentation(
                snapshot: SyncClockSnapshot(
                    source: "peerclock",
                    status: .synced,
                    localPeerID: "local",
                    coordinatorPeerID: "coord",
                    isCoordinator: false,
                    offsetMs: 0.25,
                    rttMs: 4.5,
                    confidence: 0.8,
                    capturedAtPeerClockNs: 105_500_000_000,
                    peerCount: 1
                ),
                schedule: SynchronizedRecordingSchedule(
                    scheduledStartPeerClockNs: 110_000_000_000,
                    scheduledStopPeerClockNs: 120_000_000_000,
                    slotID: 11,
                    durationSeconds: 10
                ),
                nowNs: 105_500_000_000
            ),
            duration: $duration,
            isArmed: true,
            isBusy: false,
            armAction: {},
            cancelAction: {}
        )
    }
}
