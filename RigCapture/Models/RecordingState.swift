import Foundation

enum RecordingState: Equatable {
    case idle
    case preparing
    case recording(startedAt: Date)
    case stopping
    case completed(sessionURL: URL)
    case failed(component: String, message: String)
}
