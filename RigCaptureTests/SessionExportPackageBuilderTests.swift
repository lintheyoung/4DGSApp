import XCTest
import ZIPFoundation
@testable import RigCapture

final class SessionExportPackageBuilderTests: XCTestCase {
    func testBuildsZipWithTopLevelSessionFolderAndDoesNotMutateSource() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let source = root.appendingPathComponent("session_zip_test")
        let output = root.appendingPathComponent("exports")
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: source, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)

        try writeMinimalCompletedSession(to: source)
        let before = try Set(FileManager.default.contentsOfDirectory(atPath: source.path))

        let zipURL = try SessionExportPackageBuilder().buildPackage(sourceSessionURL: source, outputDirectoryURL: output)

        XCTAssertEqual(zipURL.lastPathComponent, "session_zip_test.zip")
        let after = try Set(FileManager.default.contentsOfDirectory(atPath: source.path))
        XCTAssertEqual(after, before)
        XCTAssertFalse(after.contains("frames.csv"))
        XCTAssertFalse(after.contains("export_manifest.json"))

        guard let archive = Archive(url: zipURL, accessMode: .read) else {
            return XCTFail("Expected readable zip archive")
        }
        let paths = Set(archive.map { $0.path })
        XCTAssertTrue(paths.contains("session_zip_test/video.mp4"))
        XCTAssertTrue(paths.contains("session_zip_test/audio.m4a"))
        XCTAssertTrue(paths.contains("session_zip_test/frames.jsonl"))
        XCTAssertTrue(paths.contains("session_zip_test/imu.jsonl"))
        XCTAssertTrue(paths.contains("session_zip_test/camera_params.jsonl"))
        XCTAssertTrue(paths.contains("session_zip_test/depth_frames.jsonl"))
        XCTAssertTrue(paths.contains("session_zip_test/device_capabilities.json"))
        XCTAssertTrue(paths.contains("session_zip_test/session.json"))
        XCTAssertTrue(paths.contains("session_zip_test/export_manifest.json"))
        XCTAssertTrue(paths.contains("session_zip_test/frames.csv"))
        XCTAssertTrue(paths.contains("session_zip_test/camera_params.csv"))
        XCTAssertTrue(paths.contains("session_zip_test/README.md"))
    }

    private func writeMinimalCompletedSession(to source: URL) throws {
        try Data("video".utf8).write(to: source.appendingPathComponent("video.mp4"))
        try Data("audio".utf8).write(to: source.appendingPathComponent("audio.m4a"))
        try Data("{}".utf8).write(to: source.appendingPathComponent("device_capabilities.json"))
        try Data().write(to: source.appendingPathComponent("depth_frames.jsonl"))
        try """
        {"frame_id":0,"pts_seconds":1,"host_time_seconds":2,"duration_seconds":0,"peerclock_time_ns":10,"scheduled_start_peerclock_ns":10,"sync_time_from_start_seconds":0}
        """.write(to: source.appendingPathComponent("frames.jsonl"), atomically: true, encoding: .utf8)
        try """
        {"t_seconds":1,"gyro":[0,0,0],"accel":[0,0,0],"gravity":[0,0,-1],"quat":[1,0,0,0]}
        """.write(to: source.appendingPathComponent("imu.jsonl"), atomically: true, encoding: .utf8)
        try """
        {"kind":"initial","t_seconds":0,"applied_iso":100,"applied_exposure_duration_seconds":0.003125,"white_balance_temperature":5200,"white_balance_tint":0,"lens_position":0.8,"zoom_factor":1}
        """.write(to: source.appendingPathComponent("camera_params.jsonl"), atomically: true, encoding: .utf8)

        let manifest = SessionManifest(
            schemaVersion: 1,
            appVersion: "0.1.0",
            sessionID: "session_zip_test",
            status: "completed",
            captureMode: "manual_high_fps",
            deviceLabel: "iphone_00",
            cameraID: "iphone_00",
            rigID: nil,
            sync: .notConfigured,
            startedAtWallTime: "2026-06-10T08:27:47Z",
            endedAtWallTime: "2026-06-10T08:28:10Z",
            selectedFormat: .init(
                cameraPosition: "back",
                lens: "wide",
                width: 1920,
                height: 1080,
                targetFPS: 120,
                actualFPSEstimate: 120,
                selectionReason: "test"
            ),
            files: .init(
                video: "video.mp4",
                audio: "audio.m4a",
                frames: "frames.jsonl",
                imu: "imu.jsonl",
                cameraParams: "camera_params.jsonl",
                deviceCapabilities: "device_capabilities.json",
                depthFrames: "depth_frames.jsonl"
            ),
            recordingStats: .init(durationSeconds: 1, frameCount: 1, droppedFrameEstimate: 0, imuSampleCount: 1),
            warnings: [],
            failedComponent: nil
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(manifest).write(to: source.appendingPathComponent("session.json"))
    }
}
