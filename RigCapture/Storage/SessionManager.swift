import Foundation

struct CaptureSessionFiles {
    let directoryURL: URL
    let manifestURL: URL
    let deviceCapabilitiesURL: URL
    let videoURL: URL
    let audioURL: URL
    let framesURL: URL
    let imuURL: URL
    let cameraParamsURL: URL
    let depthFramesURL: URL
    var manifest: SessionManifest
}

final class SessionManager {
    private let rootDirectory: URL
    private let encoder: JSONEncoder

    init(rootDirectory: URL? = nil) {
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        self.rootDirectory = rootDirectory ?? documents.appendingPathComponent("RigCaptureSessions")
        encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
    }

    func createSession(
        deviceLabel: String,
        selectedFormat: CaptureFormatOption,
        targetFPS: Double,
        selectionReason: String
    ) throws -> CaptureSessionFiles {
        try FileManager.default.createDirectory(at: rootDirectory, withIntermediateDirectories: true)

        let sessionID = makeSessionID()
        let directory = rootDirectory.appendingPathComponent(sessionID)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

        let files = SessionManifest.Files(
            video: "video.mp4",
            audio: "audio.m4a",
            frames: "frames.jsonl",
            imu: "imu.jsonl",
            cameraParams: "camera_params.jsonl",
            deviceCapabilities: "device_capabilities.json",
            depthFrames: "depth_frames.jsonl"
        )
        let selectedManifestFormat = SessionManifest.SelectedFormat(
            cameraPosition: selectedFormat.cameraPosition,
            lens: selectedFormat.lens,
            width: selectedFormat.width,
            height: selectedFormat.height,
            targetFPS: targetFPS,
            actualFPSEstimate: nil,
            selectionReason: selectionReason
        )
        let manifest = SessionManifest(
            schemaVersion: 1,
            appVersion: "0.1.0",
            sessionID: sessionID,
            status: "recording",
            captureMode: "manual_high_fps",
            deviceLabel: deviceLabel,
            cameraID: deviceLabel,
            rigID: nil,
            sync: SessionManifest.Sync(status: "not_configured", source: "none", timeModelID: nil),
            startedAtWallTime: ISO8601DateFormatter().string(from: Date()),
            endedAtWallTime: nil,
            selectedFormat: selectedManifestFormat,
            files: files,
            recordingStats: RecordingStats(durationSeconds: 0, frameCount: 0, droppedFrameEstimate: 0, imuSampleCount: 0),
            warnings: [],
            failedComponent: nil
        )

        return CaptureSessionFiles(
            directoryURL: directory,
            manifestURL: directory.appendingPathComponent("session.json"),
            deviceCapabilitiesURL: directory.appendingPathComponent(files.deviceCapabilities),
            videoURL: directory.appendingPathComponent(files.video),
            audioURL: directory.appendingPathComponent(files.audio),
            framesURL: directory.appendingPathComponent(files.frames),
            imuURL: directory.appendingPathComponent(files.imu),
            cameraParamsURL: directory.appendingPathComponent(files.cameraParams),
            depthFramesURL: directory.appendingPathComponent(files.depthFrames),
            manifest: manifest
        )
    }

    func writeManifest(_ manifest: SessionManifest, to url: URL) throws {
        let data = try encoder.encode(manifest)
        try data.write(to: url, options: [.atomic])
    }

    private func makeSessionID() -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy_MM_dd_HHmmss"
        let timestamp = formatter.string(from: Date())
        let shortID = UUID().uuidString.prefix(4).lowercased()
        return "session_\(timestamp)_\(shortID)"
    }
}
