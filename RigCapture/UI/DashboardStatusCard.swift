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
