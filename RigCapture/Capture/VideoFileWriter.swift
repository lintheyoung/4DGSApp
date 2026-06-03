import AVFoundation
import Foundation

enum VideoFileWriterError: Error, Equatable {
    case alreadyActive
    case notStarted
    case cannotAddVideoInput
    case startWritingFailed(String?)
    case writerFailed(String?)
    case writerCancelled
    case appendFailed(String?)
    case finishAlreadyInProgress
}

extension VideoFileWriterError: LocalizedError {
    var errorDescription: String? {
        switch self {
        case .alreadyActive:
            return "Video writer is already active."
        case .notStarted:
            return "Video writer has not been started."
        case .cannotAddVideoInput:
            return "Cannot add video input to asset writer."
        case .startWritingFailed(let reason):
            return "Failed to start video writing: \(reason ?? "unknown reason")."
        case .writerFailed(let reason):
            return "Video writer failed: \(reason ?? "unknown reason")."
        case .writerCancelled:
            return "Video writer was cancelled."
        case .appendFailed(let reason):
            return "Failed to append video sample: \(reason ?? "unknown reason")."
        case .finishAlreadyInProgress:
            return "Video writer finish is already in progress."
        }
    }
}

final class VideoFileWriter {
    private var assetWriter: AVAssetWriter?
    private var videoInput: AVAssetWriterInput?
    private var didStartSession = false
    private var isFinishing = false

    func start(url: URL, width: Int, height: Int) throws {
        guard assetWriter == nil else {
            throw VideoFileWriterError.alreadyActive
        }

        if FileManager.default.fileExists(atPath: url.path) {
            try FileManager.default.removeItem(at: url)
        }

        let writer = try AVAssetWriter(outputURL: url, fileType: .mp4)
        let settings: [String: Any] = [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: width,
            AVVideoHeightKey: height
        ]
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: settings)
        input.expectsMediaDataInRealTime = true

        guard writer.canAdd(input) else {
            throw VideoFileWriterError.cannotAddVideoInput
        }

        writer.add(input)

        assetWriter = writer
        videoInput = input
        didStartSession = false
        isFinishing = false
    }

    func append(sampleBuffer: CMSampleBuffer) throws {
        guard let writer = assetWriter, let input = videoInput else {
            throw VideoFileWriterError.notStarted
        }

        let presentationTime = CMSampleBufferGetPresentationTimeStamp(sampleBuffer)

        switch writer.status {
        case .unknown:
            break
        case .writing:
            break
        case .failed:
            throw VideoFileWriterError.writerFailed(writer.error?.localizedDescription)
        case .cancelled:
            throw VideoFileWriterError.writerCancelled
        case .completed:
            throw VideoFileWriterError.appendFailed("writer already completed")
        @unknown default:
            throw VideoFileWriterError.appendFailed("unknown writer status")
        }

        if writer.status == .unknown {
            guard writer.startWriting() else {
                throw VideoFileWriterError.startWritingFailed(writer.error?.localizedDescription)
            }
            writer.startSession(atSourceTime: presentationTime)
            didStartSession = true
        }

        guard didStartSession, input.isReadyForMoreMediaData else {
            return
        }

        guard input.append(sampleBuffer) else {
            if writer.status == .failed {
                throw VideoFileWriterError.writerFailed(writer.error?.localizedDescription)
            }
            throw VideoFileWriterError.appendFailed(writer.error?.localizedDescription)
        }
    }

    func finish(completion: @escaping (Result<Void, Error>) -> Void) {
        guard let writer = assetWriter, let input = videoInput else {
            completion(.success(()))
            return
        }

        guard !isFinishing else {
            completion(.failure(VideoFileWriterError.finishAlreadyInProgress))
            return
        }

        isFinishing = true
        input.markAsFinished()

        if writer.status == .unknown {
            writer.cancelWriting()
            clearState()
            completion(.success(()))
            return
        }

        writer.finishWriting {
            let result: Result<Void, Error>
            switch writer.status {
            case .completed:
                result = .success(())
            case .failed:
                result = .failure(VideoFileWriterError.writerFailed(writer.error?.localizedDescription))
            case .cancelled:
                result = .failure(VideoFileWriterError.writerCancelled)
            default:
                result = .failure(VideoFileWriterError.appendFailed(writer.error?.localizedDescription))
            }

            self.clearState()
            completion(result)
        }
    }

    private func clearState() {
        assetWriter = nil
        videoInput = nil
        didStartSession = false
        isFinishing = false
    }
}
