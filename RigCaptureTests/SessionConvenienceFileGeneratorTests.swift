import XCTest
@testable import RigCapture

final class SessionConvenienceFileGeneratorTests: XCTestCase {
    func testGeneratesExportManifestFramesCSVCameraParamsCSVAndReadme() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let source = root.appendingPathComponent("source")
        let output = root.appendingPathComponent("session_test")
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: source, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)

        let session = makeSessionManifest()
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(session).write(to: source.appendingPathComponent("session.json"))
        try """
        {"frame_id":0,"pts_seconds":10.0,"host_time_seconds":11.0,"duration_seconds":0.008333,"peerclock_time_ns":1000000000,"scheduled_start_peerclock_ns":999000000,"sync_time_from_start_seconds":0.001}
        {"frame_id":1,"pts_seconds":10.008333,"host_time_seconds":11.008333,"duration_seconds":0.008333,"peerclock_time_ns":1008333000,"scheduled_start_peerclock_ns":999000000,"sync_time_from_start_seconds":0.009333}
        """.write(to: source.appendingPathComponent("frames.jsonl"), atomically: true, encoding: .utf8)
        try """
        {"kind":"initial","t_seconds":0,"requested_iso":100,"applied_iso":100,"requested_exposure_duration_seconds":0.003125,"applied_exposure_duration_seconds":0.003125,"white_balance_temperature":5200,"white_balance_tint":0,"lens_position":0.8,"zoom_factor":1,"focus_mode":"locked","exposure_mode":"custom","white_balance_mode":"locked"}
        """.write(to: source.appendingPathComponent("camera_params.jsonl"), atomically: true, encoding: .utf8)

        try SessionConvenienceFileGenerator().generate(sourceSessionURL: source, outputSessionURL: output)

        let manifestData = try Data(contentsOf: output.appendingPathComponent("export_manifest.json"))
        let manifest = try JSONDecoder().decode(ExportManifest.self, from: manifestData)
        XCTAssertEqual(manifest.sessionID, "session_test")
        XCTAssertEqual(manifest.video.width, 1920)
        XCTAssertEqual(manifest.video.height, 1080)
        XCTAssertEqual(manifest.video.targetFPS, 120)
        XCTAssertEqual(manifest.video.frameCount, 2)
        XCTAssertEqual(manifest.sync.status, "peerclock_synced")
        XCTAssertEqual(manifest.sync.primaryFrameTimeColumn, "sync_time_from_start_seconds")
        XCTAssertEqual(manifest.recommendedPostprocess.dropInitialSeconds, 0.2)

        let framesCSV = try String(contentsOf: output.appendingPathComponent("frames.csv"), encoding: .utf8)
        XCTAssertTrue(framesCSV.contains("frame_id,pts_seconds,host_time_seconds,duration_seconds,peerclock_time_ns,scheduled_start_peerclock_ns,sync_time_from_start_seconds"))
        XCTAssertTrue(framesCSV.contains("0,10.0,11.0,0.008333,1000000000,999000000,0.001"))

        let cameraCSV = try String(contentsOf: output.appendingPathComponent("camera_params.csv"), encoding: .utf8)
        XCTAssertTrue(cameraCSV.contains("kind,t_seconds,requested_iso,applied_iso,requested_exposure_duration_seconds,applied_exposure_duration_seconds,white_balance_temperature,white_balance_tint,lens_position,zoom_factor,focus_mode,exposure_mode,white_balance_mode"))
        XCTAssertTrue(cameraCSV.contains("initial,0.0,100.0,100.0,0.003125,0.003125,5200.0,0.0,0.8,1.0,locked,custom,locked"))

        let readme = try String(contentsOf: output.appendingPathComponent("README.md"), encoding: .utf8)
        XCTAssertTrue(readme.contains("sync_time_from_start_seconds"))
        XCTAssertTrue(readme.contains("drop the first 0.2 seconds"))
        XCTAssertTrue(readme.contains("| Layer | File | Contents |"))
        XCTAssertTrue(readme.contains("| Raw data | `video.mp4` |"))
        XCTAssertTrue(readme.contains("| Post-processing | `frames.csv` |"))
    }

    func testEmptyJSONLFilesGenerateHeaderOnlyCSVs() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let source = root.appendingPathComponent("source")
        let output = root.appendingPathComponent("session_empty")
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: source, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(makeSessionManifest()).write(to: source.appendingPathComponent("session.json"))
        try "".write(to: source.appendingPathComponent("frames.jsonl"), atomically: true, encoding: .utf8)
        try "".write(to: source.appendingPathComponent("camera_params.jsonl"), atomically: true, encoding: .utf8)

        try SessionConvenienceFileGenerator().generate(sourceSessionURL: source, outputSessionURL: output)

        XCTAssertEqual(
            try String(contentsOf: output.appendingPathComponent("frames.csv"), encoding: .utf8),
            "frame_id,pts_seconds,host_time_seconds,duration_seconds,peerclock_time_ns,scheduled_start_peerclock_ns,sync_time_from_start_seconds\n"
        )
        XCTAssertEqual(
            try String(contentsOf: output.appendingPathComponent("camera_params.csv"), encoding: .utf8),
            "kind,t_seconds,requested_iso,applied_iso,requested_exposure_duration_seconds,applied_exposure_duration_seconds,white_balance_temperature,white_balance_tint,lens_position,zoom_factor,focus_mode,exposure_mode,white_balance_mode\n"
        )
    }

    private func makeSessionManifest() -> SessionManifest {
        SessionManifest(
            schemaVersion: 1,
            appVersion: "0.1.0",
            sessionID: "session_test",
            status: "completed",
            captureMode: "manual_high_fps",
            deviceLabel: "iphone_00",
            cameraID: "iphone_00",
            rigID: nil,
            sync: .peerClockScheduled(
                clock: SyncClockSnapshot(
                    source: "peerclock",
                    status: .synced,
                    localPeerID: "local",
                    coordinatorPeerID: "coordinator",
                    isCoordinator: false,
                    offsetMs: 1.2,
                    rttMs: 3.4,
                    confidence: 0.9,
                    capturedAtPeerClockNs: 999_000_000,
                    peerCount: 1
                ),
                schedule: SynchronizedRecordingSchedule(
                    scheduledStartPeerClockNs: 999_000_000,
                    scheduledStopPeerClockNs: 10_999_000_000,
                    slotID: 100,
                    durationSeconds: 10,
                    minimumLeadSeconds: 10,
                    slotIntervalSeconds: 10
                )
            ),
            startedAtWallTime: "2026-06-10T08:27:47Z",
            endedAtWallTime: "2026-06-10T08:28:10Z",
            selectedFormat: .init(
                cameraPosition: "back",
                lens: "wide",
                width: 1920,
                height: 1080,
                targetFPS: 120,
                actualFPSEstimate: 119.8,
                selectionReason: "best_available_120fps_format"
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
            recordingStats: .init(durationSeconds: 10.0, frameCount: 2, droppedFrameEstimate: 0, imuSampleCount: 1000),
            warnings: ["depth_disabled: selected_camera_is_not_truedepth"],
            failedComponent: nil
        )
    }
}
