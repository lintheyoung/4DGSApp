import SwiftUI

struct RecordingView: View {
    let state: RecordingState
    let frameCount: Int
    let droppedFrameEstimate: Int

    var body: some View {
        Section("Recording") {
            LabeledContent("State", value: stateText)
            LabeledContent("Frames", value: "\(frameCount)")
            LabeledContent("Dropped estimate", value: "\(droppedFrameEstimate)")
        }
    }

    private var stateText: String {
        switch state {
        case .idle:
            return "Idle"
        case .preparing:
            return "Preparing"
        case .recording:
            return "Recording"
        case .stopping:
            return "Stopping"
        case .completed:
            return "Completed"
        case .failed(let component, let message):
            return "\(component): \(message)"
        }
    }
}

#Preview {
    List {
        RecordingView(state: .idle, frameCount: 0, droppedFrameEstimate: 0)
    }
}
