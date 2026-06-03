import AVFoundation
import Foundation

enum AudioRecorderError: Error, Equatable {
    case alreadyStarted
    case recordFailed
}

extension AudioRecorderError: LocalizedError {
    var errorDescription: String? {
        switch self {
        case .alreadyStarted:
            return "Audio recorder is already started."
        case .recordFailed:
            return "Audio recorder failed to start recording."
        }
    }
}

final class AudioRecorder: NSObject, AVAudioRecorderDelegate {
    private var recorder: AVAudioRecorder?

    func start(url: URL) throws {
        guard recorder == nil else {
            throw AudioRecorderError.alreadyStarted
        }

        let session = AVAudioSession.sharedInstance()
        var didActivateSession = false
        var pendingRecorder: AVAudioRecorder?

        do {
            try session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker])
            try session.setActive(true)
            didActivateSession = true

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
            pendingRecorder = recorder
            recorder.delegate = self
            recorder.prepareToRecord()

            guard recorder.record() else {
                throw AudioRecorderError.recordFailed
            }

            self.recorder = recorder
        } catch {
            pendingRecorder?.stop()
            pendingRecorder = nil
            recorder = nil

            if FileManager.default.fileExists(atPath: url.path) {
                try? FileManager.default.removeItem(at: url)
            }

            if didActivateSession {
                try? session.setActive(false, options: [.notifyOthersOnDeactivation])
            }

            throw error
        }
    }

    func stop() {
        recorder?.stop()
        recorder = nil
    }
}
