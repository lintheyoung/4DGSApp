import AVFoundation
import Foundation

final class VideoFileWriter {
    private var assetWriter: AVAssetWriter?
    private var videoInput: AVAssetWriterInput?
    private var didStartSession = false

    func start(url: URL, width: Int, height: Int) throws {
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
            throw NSError(
                domain: "VideoFileWriter",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: "cannot add video input"]
            )
        }

        writer.add(input)

        assetWriter = writer
        videoInput = input
        didStartSession = false
    }

    func append(sampleBuffer: CMSampleBuffer) {
        guard let writer = assetWriter, let input = videoInput, writer.status != .failed else {
            return
        }

        let presentationTime = CMSampleBufferGetPresentationTimeStamp(sampleBuffer)

        if writer.status == .unknown {
            guard writer.startWriting() else {
                return
            }
            writer.startSession(atSourceTime: presentationTime)
            didStartSession = true
        }

        guard didStartSession, input.isReadyForMoreMediaData else {
            return
        }

        input.append(sampleBuffer)
    }

    func finish(completion: @escaping () -> Void) {
        guard let writer = assetWriter, let input = videoInput else {
            completion()
            return
        }

        input.markAsFinished()
        writer.finishWriting {
            completion()
        }
    }
}
