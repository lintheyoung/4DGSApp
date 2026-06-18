import SwiftUI

struct DashboardStatusCard: View {
    let title: String
    let primaryText: String
    let secondaryText: String
    let symbolName: String
    let tint: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Image(systemName: symbolName)
                        .font(.headline)
                        .foregroundStyle(tint)
                        .frame(width: 22)

                    Text(title)
                        .font(.caption)
                        .fontWeight(.semibold)
                        .foregroundStyle(.secondary)

                    Spacer(minLength: 0)

                    Image(systemName: "chevron.right")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }

                Text(primaryText)
                    .font(.subheadline)
                    .fontWeight(.semibold)
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)

                Text(secondaryText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .minimumScaleFactor(0.75)
            }
            .frame(maxWidth: .infinity, minHeight: 96, alignment: .topLeading)
            .padding(12)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

struct DashboardSyncControlCard: View {
    let summary: CaptureDashboardSyncSummary
    @Binding var groupSettings: SyncGroupSettings
    @Binding var duration: SynchronizedRecordingDuration
    let isDisabled: Bool
    let action: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button(action: action) {
                HStack(spacing: 8) {
                    Image(systemName: summary.symbolName)
                        .font(.headline)
                        .foregroundStyle(.purple)
                        .frame(width: 22)

                    Text(summary.title)
                        .font(.caption)
                        .fontWeight(.semibold)
                        .foregroundStyle(.secondary)

                    Spacer(minLength: 0)

                    Image(systemName: "chevron.right")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }
            }
            .buttonStyle(.plain)

            Text(summary.primaryText)
                .font(.subheadline)
                .fontWeight(.semibold)
                .foregroundStyle(.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.75)

            Text(summary.secondaryText)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(2)
                .minimumScaleFactor(0.75)

            VStack(spacing: 8) {
                Picker("Role", selection: $groupSettings.role) {
                    ForEach(SyncCaptureRole.allCases) { role in
                        Label(role.compactTitle, systemImage: role.symbolName)
                            .tag(role)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .accessibilityLabel("Sync role")

                Picker("Duration", selection: $duration) {
                    ForEach(SynchronizedRecordingDuration.allCases) { duration in
                        Text(duration.title).tag(duration)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .accessibilityLabel("Sync duration")
            }
            .disabled(isDisabled)
        }
        .frame(maxWidth: .infinity, minHeight: 158, alignment: .topLeading)
        .padding(12)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

#Preview {
    HStack {
        DashboardStatusCard(
            title: "Camera",
            primaryText: "Back Wide",
            secondaryText: "1920x1080 - 120 fps",
            symbolName: "camera.fill",
            tint: .blue,
            action: {}
        )
        DashboardStatusCard(
            title: "Recording",
            primaryText: "Ready",
            secondaryText: "0 frames - 0 dropped",
            symbolName: "record.circle",
            tint: .red,
            action: {}
        )
    }
    .padding()
}
