import XCTest
@testable import RigCapture

final class SessionManagerTests: XCTestCase {
    func testCreateSessionBuildsRequiredPathsAndManifest() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let manager = SessionManager(rootDirectory: root)
        let format = CaptureFormatOption(
            cameraPosition: "back",
            lens: "wide",
            width: 1920,
            height: 1080,
            minFPS: 30,
            maxFPS: 120,
            supportsCustomExposure: true,
            supportsWhiteBalanceLock: true,
            supportsFocusLock: true
        )

        let session = try manager.createSession(
            deviceLabel: "iphone_00",
            selectedFormat: format,
            targetFPS: 120,
            selectionReason: "best_available_120fps_format"
        )

        XCTAssertTrue(FileManager.default.fileExists(atPath: session.directoryURL.path))
        XCTAssertTrue(session.manifest.sessionID.range(of: #"^session_\d{4}_\d{2}_\d{2}_\d{6}_[0-9a-f]{4}$"#, options: .regularExpression) != nil)
        XCTAssertEqual(session.manifestURL.lastPathComponent, "session.json")
        XCTAssertEqual(session.manifest.files.video, "video.mp4")
        XCTAssertEqual(session.videoURL.lastPathComponent, "video.mp4")
        XCTAssertEqual(session.manifest.files.frames, "frames.jsonl")
        XCTAssertEqual(session.framesURL.lastPathComponent, "frames.jsonl")
        XCTAssertEqual(session.manifest.files.cameraParams, "camera_params.jsonl")
        XCTAssertEqual(session.cameraParamsURL.lastPathComponent, "camera_params.jsonl")
        XCTAssertEqual(session.manifest.files.depthFrames, "depth_frames.jsonl")
        XCTAssertEqual(session.depthFramesURL.lastPathComponent, "depth_frames.jsonl")
        XCTAssertEqual(session.manifest.status, "recording")
        XCTAssertEqual(session.manifest.captureMode, "manual_high_fps")
        XCTAssertEqual(session.manifest.cameraID, "iphone_00")
        XCTAssertNil(session.manifest.rigID)
        XCTAssertEqual(session.manifest.sync.status, "not_configured")
        XCTAssertEqual(session.manifest.sync.source, "none")
        XCTAssertNil(session.manifest.sync.timeModelID)
        XCTAssertNil(session.manifest.sync.peerClock)
        XCTAssertNil(session.manifest.sync.schedule)
        XCTAssertEqual(session.manifest.schemaVersion, 1)
        XCTAssertEqual(session.manifest.appVersion, "0.1.0")
        XCTAssertEqual(session.manifest.warnings, [])
        XCTAssertEqual(session.manifest.recordingStats, RecordingStats(durationSeconds: 0, frameCount: 0, droppedFrameEstimate: 0, imuSampleCount: 0))
    }

    func testWriteManifestWritesPrettySortedJSONAtomically() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let manager = SessionManager(rootDirectory: root)
        let format = CaptureFormatOption(
            cameraPosition: "back",
            lens: "wide",
            width: 1920,
            height: 1080,
            minFPS: 30,
            maxFPS: 120,
            supportsCustomExposure: true,
            supportsWhiteBalanceLock: true,
            supportsFocusLock: true
        )
        let session = try manager.createSession(
            deviceLabel: "iphone_00",
            selectedFormat: format,
            targetFPS: 120,
            selectionReason: "best_available_120fps_format"
        )

        try manager.writeManifest(session.manifest, to: session.manifestURL)

        let contents = try String(contentsOf: session.manifestURL, encoding: .utf8)
        XCTAssertTrue(contents.contains("\n"))
        XCTAssertLessThan(contents.firstRange(of: "\"app_version\"")!.lowerBound, contents.firstRange(of: "\"capture_mode\"")!.lowerBound)
        XCTAssertTrue(contents.contains("\"camera_id\" : \"iphone_00\""))
        XCTAssertTrue(contents.contains("\"rig_id\" : null"))
        XCTAssertTrue(contents.contains("\"sync\" : {"))
        XCTAssertTrue(contents.contains("\"source\" : \"none\""))
        XCTAssertTrue(contents.contains("\"status\" : \"not_configured\""))
        XCTAssertTrue(contents.contains("\"time_model_id\" : null"))
        XCTAssertTrue(contents.contains("\"peerclock\" : null"))
        XCTAssertTrue(contents.contains("\"schedule\" : null"))
    }

    func testCreateSessionStoresPeerClockScheduleMetadata() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let manager = SessionManager(rootDirectory: root)
        let format = CaptureFormatOption(
            cameraPosition: "back",
            lens: "wide",
            width: 1920,
            height: 1080,
            minFPS: 30,
            maxFPS: 120,
            supportsCustomExposure: true,
            supportsWhiteBalanceLock: true,
            supportsFocusLock: true
        )
        let sync = SessionManifest.Sync.peerClockScheduled(
            clock: SyncClockSnapshot(
                source: "peerclock",
                status: .synced,
                localPeerID: "local",
                coordinatorPeerID: "coord",
                isCoordinator: false,
                offsetMs: 1.2,
                rttMs: 5.6,
                confidence: 0.5,
                capturedAtPeerClockNs: 123
            ),
            schedule: SynchronizedRecordingSchedule(
                scheduledStartPeerClockNs: 110_000_000_000,
                scheduledStopPeerClockNs: 120_000_000_000,
                slotID: 11,
                durationSeconds: 10,
                minimumLeadSeconds: 5,
                slotIntervalSeconds: 10
            )
        )

        let session = try manager.createSession(
            deviceLabel: "iphone_00",
            selectedFormat: format,
            targetFPS: 120,
            selectionReason: "best_available_120fps_format",
            sync: sync
        )

        XCTAssertEqual(session.manifest.sync.status, "peerclock_synced")
        XCTAssertEqual(session.manifest.sync.source, "peerclock")
        XCTAssertEqual(session.manifest.sync.timeModelID, "peerclock_live_v1")
        XCTAssertEqual(session.manifest.sync.peerClock?.localPeerID, "local")
        XCTAssertEqual(session.manifest.sync.peerClock?.coordinatorPeerID, "coord")
        XCTAssertEqual(session.manifest.sync.peerClock?.transport, "mesh")
        XCTAssertEqual(session.manifest.sync.schedule?.mode, "shared_slot")
        XCTAssertEqual(session.manifest.sync.schedule?.slotID, 11)
        XCTAssertEqual(session.manifest.sync.schedule?.durationSeconds, 10)
    }
}
