import SwiftUI

struct DeviceStatusView: View {
    let capabilities: DeviceCapabilities?
    let selection: CaptureFormatSelection?
    let freeDiskBytes: Int64?
    let minimumFreeBytes: Int64

    var body: some View {
        Section {
            LabeledContent("Device", value: capabilities?.deviceName ?? "Not scanned")
            LabeledContent("System", value: capabilities?.systemVersion ?? "Not scanned")
            LabeledContent("Formats", value: formatCountText)
            LabeledContent("Free Space", value: freeSpaceText)
            LabeledContent("Recommended", value: recommendedFormatText)
            LabeledContent("Reason", value: reasonText)
        } header: {
            Text("Device Status")
        } footer: {
            Text(diskStatusText)
        }
    }

    private var formatCountText: String {
        guard let capabilities else {
            return "Not scanned"
        }

        return "\(capabilities.formats.count)"
    }

    private var freeSpaceText: String {
        guard let freeDiskBytes else {
            return "Not scanned"
        }

        return ByteCountFormatter.string(fromByteCount: freeDiskBytes, countStyle: .file)
    }

    private var recommendedFormatText: String {
        guard let selection else {
            return capabilities == nil ? "Not scanned" : "None"
        }

        let format = selection.format
        return "\(format.lens) \(format.width)x\(format.height) @ \(formattedFPS(selection.targetFPS)) fps"
    }

    private var reasonText: String {
        guard capabilities != nil else {
            return "Not scanned"
        }

        return selection?.reason ?? "No usable format found"
    }

    private var diskStatusText: String {
        guard let freeDiskBytes else {
            return "Scan the device before recording readiness is evaluated."
        }

        if freeDiskBytes >= minimumFreeBytes {
            return "Storage is above the 5 GB recording threshold."
        }

        let minimum = ByteCountFormatter.string(fromByteCount: minimumFreeBytes, countStyle: .file)
        return "Free space is below the \(minimum) recording threshold."
    }

    private func formattedFPS(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(0...1)))
    }
}

#Preview {
    List {
        DeviceStatusView(
            capabilities: nil,
            selection: nil,
            freeDiskBytes: nil,
            minimumFreeBytes: 5_000_000_000
        )
    }
}
