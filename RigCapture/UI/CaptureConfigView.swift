import SwiftUI

struct CaptureConfigView: View {
    let selection: CaptureFormatSelection?

    var body: some View {
        Section {
            if let selection {
                let format = selection.format

                LabeledContent("Camera", value: "\(format.cameraPosition) \(format.lens)")
                LabeledContent("Resolution", value: "\(format.width)x\(format.height)")
                LabeledContent("Target FPS", value: formattedFPS(selection.targetFPS))
                LabeledContent("FPS Range", value: "\(formattedFPS(format.minFPS))-\(formattedFPS(format.maxFPS))")
                LabeledContent("Exposure", value: format.supportsCustomExposure ? "Custom supported" : "Auto only")
                LabeledContent("White Balance", value: format.supportsWhiteBalanceLock ? "Lock supported" : "Auto only")
                LabeledContent("Focus", value: format.supportsFocusLock ? "Lock supported" : "Auto only")
                LabeledContent("Output", value: "video.mp4 + JSONL telemetry")
            } else {
                LabeledContent("Camera", value: "Not selected")
                LabeledContent("Output", value: "Session folder pending")
            }
        } header: {
            Text("Capture Configuration")
        } footer: {
            Text("v0.1 records video, audio, frame timestamps, IMU samples, camera parameter snapshots, and session metadata.")
        }
    }

    private func formattedFPS(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(0...1)))
    }
}

#Preview {
    List {
        CaptureConfigView(selection: nil)
    }
}
