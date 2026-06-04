import Foundation

struct RecordingControlPresentation: Equatable {
    let title: String
    let systemImage: String
    let isEnabled: Bool

    init(state: RecordingState, canStartRecording: Bool) {
        switch state {
        case .recording:
            title = "Stop Recording"
            systemImage = "stop.circle"
            isEnabled = true
        case .preparing:
            title = "Preparing"
            systemImage = "hourglass"
            isEnabled = false
        case .stopping:
            title = "Stopping"
            systemImage = "hourglass"
            isEnabled = false
        case .idle, .completed, .failed:
            title = "Start Recording"
            systemImage = "record.circle"
            isEnabled = canStartRecording
        }
    }
}
