import SwiftUI

struct SynchronizedRecordingView: View {
    let presentation: SynchronizedRecordingPresentation
    @Binding var groupSettings: SyncGroupSettings
    @Binding var duration: SynchronizedRecordingDuration
    let isArmed: Bool
    let isBusy: Bool
    let armAction: () -> Void
    let cancelAction: () -> Void

    var body: some View {
        Section("Rig Group") {
            TextField("Group ID", text: $groupSettings.groupID)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .disabled(isArmed || isBusy)

            Picker("Role", selection: $groupSettings.role) {
                ForEach(SyncCaptureRole.allCases) { role in
                    Label(role.compactTitle, systemImage: role.symbolName)
                        .tag(role)
                }
            }
            .pickerStyle(.segmented)
            .disabled(isArmed || isBusy)

            Text(groupSettings.role.helpText)
                .font(.footnote)
                .foregroundStyle(.secondary)
        }

        Section("PeerClock") {
            LabeledContent("Sync", value: presentation.statusText)
            LabeledContent("Coordinator", value: presentation.coordinatorText)
            LabeledContent("Local Peer", value: presentation.localPeerText)
            LabeledContent("Peers", value: presentation.peerCountText)
            LabeledContent("Offset", value: presentation.offsetText)
            LabeledContent("RTT", value: presentation.rttText)
            LabeledContent("Confidence", value: presentation.confidenceText)
        }

        Section("Rig Members") {
            if presentation.rigMembers.isEmpty {
                Text("No same-group RigCapture peers yet")
                    .foregroundStyle(.secondary)
            } else {
                ForEach(presentation.rigMembers) { member in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(member.roleText)
                                .font(.headline)
                            Spacer()
                            Text(member.id)
                                .font(.caption.monospaced())
                                .foregroundStyle(.secondary)
                        }
                        Text(member.detailText)
                            .font(.caption)
                            .foregroundStyle(member.isReady ? .green : .secondary)
                    }
                    .padding(.vertical, 2)
                }
            }
        }

        Section("Peers") {
            if presentation.peers.isEmpty {
                Text("No peers discovered")
                    .foregroundStyle(.secondary)
            } else {
                ForEach(presentation.peers) { peer in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(peer.titleText)
                                .font(.headline)
                            Spacer()
                            Text(peer.id)
                                .font(.caption.monospaced())
                                .foregroundStyle(.secondary)
                        }
                        Text(peer.detailText)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 2)
                }
            }
        }

        Section("Sync Recording") {
            Picker("Duration", selection: $duration) {
                ForEach(SynchronizedRecordingDuration.allCases) { duration in
                    Text(duration.title).tag(duration)
                }
            }
            .disabled(isArmed || isBusy)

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

                if !groupSettings.canArmSynchronizedRecording {
                    Text("Switch this device to Controller to arm synchronized recording.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }
}

#Preview {
    @Previewable @State var duration = SynchronizedRecordingDuration.seconds(10)
    @Previewable @State var groupSettings = SyncGroupSettings.default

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
            groupSettings: $groupSettings,
            duration: $duration,
            isArmed: true,
            isBusy: false,
            armAction: {},
            cancelAction: {}
        )
    }
}
