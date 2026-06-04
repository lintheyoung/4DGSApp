import SwiftUI

struct CameraTelemetryView: View {
    let presentation: CameraTelemetryPresentation

    var body: some View {
        Section("Camera Parameters") {
            LabeledContent("Target FPS", value: presentation.targetFPS)
            LabeledContent("Frames", value: presentation.frames)
            LabeledContent("Dropped estimate", value: presentation.droppedFrames)
            LabeledContent("ISO", value: presentation.iso)
            LabeledContent("Shutter", value: presentation.exposure)
            LabeledContent("White Balance", value: presentation.whiteBalance)
            LabeledContent("Lens Position", value: presentation.lensPosition)
            LabeledContent("Zoom", value: presentation.zoom)
        }
    }
}

#Preview {
    List {
        CameraTelemetryView(
            presentation: CameraTelemetryPresentation(
                record: .snapshot(
                    tSeconds: 0,
                    appliedISO: 100,
                    appliedExposureDurationSeconds: 1.0 / 240.0,
                    whiteBalanceTemperature: 5200,
                    whiteBalanceTint: 0,
                    lensPosition: 0.5,
                    zoomFactor: 1
                ),
                targetFPS: 120,
                frameCount: 240,
                droppedFrameEstimate: 0
            )
        )
    }
}
