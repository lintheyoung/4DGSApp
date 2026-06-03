import AVFoundation
import Foundation

enum AudioRecorderError: Error, Equatable {
    case recordFailed
}

extension AudioRecorderError: LocalizedError {
    var errorDescription: String? {
        switch self {
        case .recordFailed:
            return "Audio recorder failed to start recording."
        }
    }
}

final class AudioRecorder: NSObject, AVAudioRecorderDelegate {
    private var recorder: AVAudioRecorder?

    func start(url: URL) throws {
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker])
        try session.setActive(true)

        if FileManager.default.fileExists(atPath: url.path) {
            try FileManager.default.removeItem(at: url)
        }

        let settings: [String: Any] = [
            AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
            AVSampleRateKey: 44_100,
            AVNumberOfChannelsKey: 1,
            AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue
        ]

        let recorder = try AVAudioRecorder(url: url, settings: settings)
        recorder.delegate = self
        recorder.prepareToRecord()

        guard recorder.record() else {
            throw AudioRecorderError.recordFailed
        }

        self.recorder = recorder
    }

    func stop() {
        recorder?.stop()
        recorder = nil
    }
}
