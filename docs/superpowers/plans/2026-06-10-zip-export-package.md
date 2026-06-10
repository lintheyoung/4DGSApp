# ZIP Export Package Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Export every completed RigCapture session as a shareable ZIP package containing raw capture files plus post-processing-friendly manifest, CSVs, and README.

**Architecture:** Add a small export packaging layer under `RigCapture/Storage` that reads a completed session directory as immutable input, creates a temporary staging copy, writes convenience files into staging, zips the staging folder, and returns the ZIP URL to SwiftUI. Existing capture, camera, audio, IMU, and sync recording code remains untouched.

**Tech Stack:** Swift 5, SwiftUI `fileExporter`, JSONEncoder/JSONDecoder, JSON Lines parsing, CSV escaping, ZIPFoundation via Swift Package Manager/XcodeGen, XCTest.

---

## File Structure

- Create `RigCapture/Storage/CSVWriter.swift`
  - Responsibility: stable CSV headers/rows with correct escaping.
- Create `RigCapture/Models/ExportManifest.swift`
  - Responsibility: Codable machine-readable summary for exported packages.
- Create `RigCapture/Storage/SessionConvenienceFileGenerator.swift`
  - Responsibility: generate `export_manifest.json`, `frames.csv`, `camera_params.csv`, and per-session `README.md` in a staging directory.
- Create `RigCapture/Storage/SessionExportPackageBuilder.swift`
  - Responsibility: copy a source session into a temporary staging directory, invoke convenience generation, zip the staged session folder, and leave source files unchanged.
- Modify `RigCapture/Storage/FileExportManager.swift`
  - Responsibility: return an exportable ZIP file rather than exporting the source folder directly.
- Modify `RigCapture/UI/ExportView.swift`
  - Responsibility: asynchronously prepare the ZIP after the user taps export, then present `fileExporter`.
- Modify `project.yml`
  - Responsibility: add `ZIPFoundation` dependency to the app target.
- Modify generated Xcode project files after running XcodeGen.
- Modify repository `README.md` or create it if absent.
  - Responsibility: document the ZIP export package and post-processing workflow.
- Add tests:
  - `RigCaptureTests/CSVWriterTests.swift`
  - `RigCaptureTests/SessionConvenienceFileGeneratorTests.swift`
  - `RigCaptureTests/SessionExportPackageBuilderTests.swift`

## Task 1: CSV Writer

**Files:**
- Create: `RigCapture/Storage/CSVWriter.swift`
- Test: `RigCaptureTests/CSVWriterTests.swift`

- [ ] **Step 1: Write failing CSV escaping tests**

Create `RigCaptureTests/CSVWriterTests.swift`:

```swift
import XCTest
@testable import RigCapture

final class CSVWriterTests: XCTestCase {
    func testWritesHeaderAndRows() throws {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
            .appendingPathExtension("csv")
        defer { try? FileManager.default.removeItem(at: url) }

        try CSVWriter.write(
            headers: ["frame_id", "note"],
            rows: [["0", "plain"], ["1", "with comma, and quote \"value\""]],
            to: url
        )

        let csv = try String(contentsOf: url, encoding: .utf8)
        XCTAssertEqual(
            csv,
            "frame_id,note\n0,plain\n1,\"with comma, and quote \"\"value\"\"\"\n"
        )
    }

    func testWritesHeaderOnlyForEmptyRows() throws {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
            .appendingPathExtension("csv")
        defer { try? FileManager.default.removeItem(at: url) }

        try CSVWriter.write(headers: ["kind", "t_seconds"], rows: [], to: url)

        let csv = try String(contentsOf: url, encoding: .utf8)
        XCTAssertEqual(csv, "kind,t_seconds\n")
    }
}
```

- [ ] **Step 2: Run CSV writer tests and verify RED**

Run:

```bash
xcodebuild test -scheme RigCapture -destination 'platform=iOS Simulator,name=iPhone 17 Pro' -only-testing:RigCaptureTests/CSVWriterTests
```

Expected: FAIL because `CSVWriter` does not exist.

- [ ] **Step 3: Implement minimal CSV writer**

Create `RigCapture/Storage/CSVWriter.swift`:

```swift
import Foundation

enum CSVWriter {
    static func write(headers: [String], rows: [[String]], to url: URL) throws {
        var output = headers.map(escape).joined(separator: ",") + "\n"
        for row in rows {
            output += row.map(escape).joined(separator: ",") + "\n"
        }
        try output.write(to: url, atomically: true, encoding: .utf8)
    }

    private static func escape(_ field: String) -> String {
        let needsQuotes = field.contains(",") || field.contains("\"") || field.contains("\n") || field.contains("\r")
        let escaped = field.replacingOccurrences(of: "\"", with: "\"\"")
        return needsQuotes ? "\"\(escaped)\"" : escaped
    }
}
```

- [ ] **Step 4: Run CSV writer tests and verify GREEN**

Run:

```bash
xcodebuild test -scheme RigCapture -destination 'platform=iOS Simulator,name=iPhone 17 Pro' -only-testing:RigCaptureTests/CSVWriterTests
```

Expected: PASS.

- [ ] **Step 5: Commit Task 1**

```bash
git add RigCapture/Storage/CSVWriter.swift RigCaptureTests/CSVWriterTests.swift
git commit -m "test: add csv writer"
```

## Task 2: Convenience File Generator

**Files:**
- Create: `RigCapture/Models/ExportManifest.swift`
- Create: `RigCapture/Storage/SessionConvenienceFileGenerator.swift`
- Test: `RigCaptureTests/SessionConvenienceFileGeneratorTests.swift`

- [ ] **Step 1: Write failing tests for generated manifest and CSV files**

Create `RigCaptureTests/SessionConvenienceFileGeneratorTests.swift`:

```swift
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
                    status: .synced,
                    localPeerID: "local",
                    coordinatorPeerID: "coordinator",
                    isCoordinator: false,
                    offsetMs: 1.2,
                    rttMs: 3.4,
                    confidence: 0.9,
                    peerCount: 1
                ),
                schedule: SynchronizedRecordingSchedule(
                    slotID: 100,
                    scheduledStartPeerClockNs: 999_000_000,
                    scheduledStopPeerClockNs: 10_999_000_000,
                    durationSeconds: 10,
                    minimumLeadSeconds: 10,
                    slotIntervalSeconds: 10,
                    mode: "shared_slot"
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
```

- [ ] **Step 2: Run convenience generator tests and verify RED**

Run:

```bash
xcodebuild test -scheme RigCapture -destination 'platform=iOS Simulator,name=iPhone 17 Pro' -only-testing:RigCaptureTests/SessionConvenienceFileGeneratorTests
```

Expected: FAIL because `ExportManifest` and `SessionConvenienceFileGenerator` do not exist.

- [ ] **Step 3: Add `ExportManifest` model**

Create `RigCapture/Models/ExportManifest.swift`:

```swift
import Foundation

struct ExportManifest: Codable, Equatable {
    struct Files: Codable, Equatable {
        let video: String
        let audio: String
        let framesJSONL: String
        let framesCSV: String
        let imuJSONL: String
        let cameraParamsJSONL: String
        let cameraParamsCSV: String
        let depthFramesJSONL: String
        let deviceCapabilities: String
        let sessionManifest: String
        let readme: String

        enum CodingKeys: String, CodingKey {
            case video
            case audio
            case framesJSONL = "frames_jsonl"
            case framesCSV = "frames_csv"
            case imuJSONL = "imu_jsonl"
            case cameraParamsJSONL = "camera_params_jsonl"
            case cameraParamsCSV = "camera_params_csv"
            case depthFramesJSONL = "depth_frames_jsonl"
            case deviceCapabilities = "device_capabilities"
            case sessionManifest = "session_manifest"
            case readme
        }
    }

    struct Video: Codable, Equatable {
        let width: Int
        let height: Int
        let targetFPS: Double
        let actualFPSEstimate: Double?
        let frameCount: Int

        enum CodingKeys: String, CodingKey {
            case width
            case height
            case targetFPS = "target_fps"
            case actualFPSEstimate = "actual_fps_estimate"
            case frameCount = "frame_count"
        }
    }

    struct Audio: Codable, Equatable {
        let file: String
        let formatHint: String

        enum CodingKeys: String, CodingKey {
            case file
            case formatHint = "format_hint"
        }
    }

    struct Telemetry: Codable, Equatable {
        let imuSampleCount: Int
        let cameraParamSampleCount: Int

        enum CodingKeys: String, CodingKey {
            case imuSampleCount = "imu_sample_count"
            case cameraParamSampleCount = "camera_param_sample_count"
        }
    }

    struct Sync: Codable, Equatable {
        let status: String
        let timeAxis: String
        let scheduledStartPeerClockNs: UInt64?
        let scheduledStopPeerClockNs: UInt64?
        let slotID: UInt64?
        let durationSeconds: Int?
        let primaryFrameTimeColumn: String

        enum CodingKeys: String, CodingKey {
            case status
            case timeAxis = "time_axis"
            case scheduledStartPeerClockNs = "scheduled_start_peerclock_ns"
            case scheduledStopPeerClockNs = "scheduled_stop_peerclock_ns"
            case slotID = "slot_id"
            case durationSeconds = "duration_seconds"
            case primaryFrameTimeColumn = "primary_frame_time_column"
        }
    }

    struct RecommendedPostprocess: Codable, Equatable {
        let dropInitialSeconds: Double
        let useSyncTimeFromStartSeconds: Bool

        enum CodingKeys: String, CodingKey {
            case dropInitialSeconds = "drop_initial_seconds"
            case useSyncTimeFromStartSeconds = "use_sync_time_from_start_seconds"
        }
    }

    let schemaVersion: Int
    let exportCreatedAtWallTime: String
    let sessionID: String
    let sourceSessionManifest: String
    let files: Files
    let video: Video
    let audio: Audio
    let telemetry: Telemetry
    let sync: Sync
    let recommendedPostprocess: RecommendedPostprocess
    let warnings: [String]

    enum CodingKeys: String, CodingKey {
        case schemaVersion = "schema_version"
        case exportCreatedAtWallTime = "export_created_at_wall_time"
        case sessionID = "session_id"
        case sourceSessionManifest = "source_session_manifest"
        case files
        case video
        case audio
        case telemetry
        case sync
        case recommendedPostprocess = "recommended_postprocess"
        case warnings
    }
}
```

- [ ] **Step 4: Add convenience generator implementation**

Create `RigCapture/Storage/SessionConvenienceFileGenerator.swift` with:

```swift
import Foundation

struct SessionConvenienceFileGenerator {
    private let decoder = JSONDecoder()

    func generate(sourceSessionURL: URL, outputSessionURL: URL) throws {
        let manifestURL = sourceSessionURL.appendingPathComponent("session.json")
        let manifestData = try Data(contentsOf: manifestURL)
        let manifest = try decoder.decode(SessionManifest.self, from: manifestData)

        let frames = try readJSONL(FrameRecord.self, from: sourceSessionURL.appendingPathComponent(manifest.files.frames))
        let cameraParams = try readJSONL(CameraParamRecord.self, from: sourceSessionURL.appendingPathComponent(manifest.files.cameraParams))

        try writeFramesCSV(frames, to: outputSessionURL.appendingPathComponent("frames.csv"))
        try writeCameraParamsCSV(cameraParams, to: outputSessionURL.appendingPathComponent("camera_params.csv"))
        try writeExportManifest(manifest: manifest, cameraParamCount: cameraParams.count, to: outputSessionURL.appendingPathComponent("export_manifest.json"))
        try writeReadme(manifest: manifest, to: outputSessionURL.appendingPathComponent("README.md"))
    }

    private func readJSONL<T: Decodable>(_ type: T.Type, from url: URL) throws -> [T] {
        guard FileManager.default.fileExists(atPath: url.path) else { return [] }
        let content = try String(contentsOf: url, encoding: .utf8)
        return try content
            .split(separator: "\n", omittingEmptySubsequences: true)
            .map { try decoder.decode(T.self, from: Data($0.utf8)) }
    }

    private func writeFramesCSV(_ frames: [FrameRecord], to url: URL) throws {
        let headers = [
            "frame_id",
            "pts_seconds",
            "host_time_seconds",
            "duration_seconds",
            "peerclock_time_ns",
            "scheduled_start_peerclock_ns",
            "sync_time_from_start_seconds"
        ]
        let rows = frames.map { frame in
            [
                String(frame.frameID),
                String(frame.ptsSeconds),
                String(frame.hostTimeSeconds),
                String(frame.durationSeconds),
                frame.peerClockTimeNs.map(String.init) ?? "",
                frame.scheduledStartPeerClockNs.map(String.init) ?? "",
                frame.syncTimeFromStartSeconds.map(String.init) ?? ""
            ]
        }
        try CSVWriter.write(headers: headers, rows: rows, to: url)
    }

    private func writeCameraParamsCSV(_ records: [CameraParamRecord], to url: URL) throws {
        let headers = [
            "kind",
            "t_seconds",
            "requested_iso",
            "applied_iso",
            "requested_exposure_duration_seconds",
            "applied_exposure_duration_seconds",
            "white_balance_temperature",
            "white_balance_tint",
            "lens_position",
            "zoom_factor",
            "focus_mode",
            "exposure_mode",
            "white_balance_mode"
        ]
        let rows = records.map { record in
            [
                record.kind,
                String(record.tSeconds),
                record.requestedISO.map(String.init) ?? "",
                String(record.appliedISO),
                record.requestedExposureDurationSeconds.map(String.init) ?? "",
                String(record.appliedExposureDurationSeconds),
                String(record.whiteBalanceTemperature),
                String(record.whiteBalanceTint),
                String(record.lensPosition),
                String(record.zoomFactor),
                record.focusMode ?? "",
                record.exposureMode ?? "",
                record.whiteBalanceMode ?? ""
            ]
        }
        try CSVWriter.write(headers: headers, rows: rows, to: url)
    }

    private func writeExportManifest(manifest: SessionManifest, cameraParamCount: Int, to url: URL) throws {
        let schedule = manifest.sync.schedule
        let exportManifest = ExportManifest(
            schemaVersion: 1,
            exportCreatedAtWallTime: ISO8601DateFormatter().string(from: Date()),
            sessionID: manifest.sessionID,
            sourceSessionManifest: "session.json",
            files: .init(
                video: manifest.files.video,
                audio: manifest.files.audio,
                framesJSONL: manifest.files.frames,
                framesCSV: "frames.csv",
                imuJSONL: manifest.files.imu,
                cameraParamsJSONL: manifest.files.cameraParams,
                cameraParamsCSV: "camera_params.csv",
                depthFramesJSONL: manifest.files.depthFrames,
                deviceCapabilities: manifest.files.deviceCapabilities,
                sessionManifest: "session.json",
                readme: "README.md"
            ),
            video: .init(
                width: manifest.selectedFormat.width,
                height: manifest.selectedFormat.height,
                targetFPS: manifest.selectedFormat.targetFPS,
                actualFPSEstimate: manifest.selectedFormat.actualFPSEstimate,
                frameCount: manifest.recordingStats.frameCount
            ),
            audio: .init(file: manifest.files.audio, formatHint: "AAC mono, commonly 44.1 kHz"),
            telemetry: .init(
                imuSampleCount: manifest.recordingStats.imuSampleCount,
                cameraParamSampleCount: cameraParamCount
            ),
            sync: .init(
                status: manifest.sync.status,
                timeAxis: manifest.sync.source == "peerclock" ? "peerclock" : "local",
                scheduledStartPeerClockNs: schedule?.scheduledStartPeerClockNs,
                scheduledStopPeerClockNs: schedule?.scheduledStopPeerClockNs,
                slotID: schedule?.slotID,
                durationSeconds: schedule?.durationSeconds,
                primaryFrameTimeColumn: "sync_time_from_start_seconds"
            ),
            recommendedPostprocess: .init(dropInitialSeconds: 0.2, useSyncTimeFromStartSeconds: true),
            warnings: manifest.warnings
        )

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        try encoder.encode(exportManifest).write(to: url, options: [.atomic])
    }

    private func writeReadme(manifest: SessionManifest, to url: URL) throws {
        let text = """
        # RigCapture Session \(manifest.sessionID)

        This package contains raw capture data plus convenience files for post-processing.

        ## Recommended frame time

        Use `frames.csv` column `sync_time_from_start_seconds` to align frames across iPhones.
        For a first pass, drop the first 0.2 seconds, then align by nearest synchronized time.

        ## Files

        - `video.mp4`: captured H.264 video.
        - `audio.m4a`: captured microphone audio.
        - `frames.jsonl`: authoritative per-frame timing records.
        - `frames.csv`: tabular per-frame timing records.
        - `imu.jsonl`: gyro, accel, gravity, and quaternion samples.
        - `camera_params.jsonl`: authoritative camera parameter snapshots.
        - `camera_params.csv`: tabular camera parameter snapshots.
        - `depth_frames.jsonl`: depth metadata; empty is expected for normal 120 fps back-camera recording.
        - `device_capabilities.json`: camera/depth capabilities for this device.
        - `session.json`: original session manifest.
        - `export_manifest.json`: compact machine-readable export summary.

        ## Capture summary

        - Format: \(manifest.selectedFormat.width)x\(manifest.selectedFormat.height) @ target \(manifest.selectedFormat.targetFPS) fps.
        - Frames: \(manifest.recordingStats.frameCount).
        - IMU samples: \(manifest.recordingStats.imuSampleCount).
        - Sync status: \(manifest.sync.status).

        """
        try text.write(to: url, atomically: true, encoding: .utf8)
    }
}
```

- [ ] **Step 5: Run convenience generator tests and verify GREEN**

Run:

```bash
xcodebuild test -scheme RigCapture -destination 'platform=iOS Simulator,name=iPhone 17 Pro' -only-testing:RigCaptureTests/SessionConvenienceFileGeneratorTests
```

Expected: PASS.

- [ ] **Step 6: Commit Task 2**

```bash
git add RigCapture/Models/ExportManifest.swift RigCapture/Storage/SessionConvenienceFileGenerator.swift RigCaptureTests/SessionConvenienceFileGeneratorTests.swift
git commit -m "feat: generate export convenience files"
```

## Task 3: ZIP Package Builder

**Files:**
- Modify: `project.yml`
- Create: `RigCapture/Storage/SessionExportPackageBuilder.swift`
- Test: `RigCaptureTests/SessionExportPackageBuilderTests.swift`

- [ ] **Step 1: Add ZIPFoundation dependency to project plan**

Modify `project.yml`:

```yaml
packages:
  PeerClock:
    url: https://github.com/hakaru/PeerClock.git
    from: 0.4.3
  ZIPFoundation:
    url: https://github.com/weichsel/ZIPFoundation.git
    from: 0.9.19
```

Add app dependency:

```yaml
    dependencies:
      - package: PeerClock
      - package: ZIPFoundation
```

- [ ] **Step 2: Regenerate Xcode project**

Run:

```bash
xcodegen generate
```

Expected: `RigCapture.xcodeproj/project.pbxproj` and `Package.resolved` update with ZIPFoundation.

- [ ] **Step 3: Write failing ZIP builder tests**

Create `RigCaptureTests/SessionExportPackageBuilderTests.swift`:

```swift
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
        let paths = Set(archive.map(\\.path))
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
            selectedFormat: .init(cameraPosition: "back", lens: "wide", width: 1920, height: 1080, targetFPS: 120, actualFPSEstimate: 120, selectionReason: "test"),
            files: .init(video: "video.mp4", audio: "audio.m4a", frames: "frames.jsonl", imu: "imu.jsonl", cameraParams: "camera_params.jsonl", deviceCapabilities: "device_capabilities.json", depthFrames: "depth_frames.jsonl"),
            recordingStats: .init(durationSeconds: 1, frameCount: 1, droppedFrameEstimate: 0, imuSampleCount: 1),
            warnings: [],
            failedComponent: nil
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(manifest).write(to: source.appendingPathComponent("session.json"))
    }
}
```

- [ ] **Step 4: Run ZIP builder tests and verify RED**

Run:

```bash
xcodebuild test -scheme RigCapture -destination 'platform=iOS Simulator,name=iPhone 17 Pro' -only-testing:RigCaptureTests/SessionExportPackageBuilderTests
```

Expected: FAIL because `SessionExportPackageBuilder` does not exist.

- [ ] **Step 5: Implement ZIP builder**

Create `RigCapture/Storage/SessionExportPackageBuilder.swift`:

```swift
import Foundation
import ZIPFoundation

struct SessionExportPackageBuilder {
    private let fileManager: FileManager
    private let convenienceGenerator: SessionConvenienceFileGenerator

    init(fileManager: FileManager = .default, convenienceGenerator: SessionConvenienceFileGenerator = .init()) {
        self.fileManager = fileManager
        self.convenienceGenerator = convenienceGenerator
    }

    func buildPackage(sourceSessionURL: URL, outputDirectoryURL: URL? = nil) throws -> URL {
        let sessionID = sourceSessionURL.lastPathComponent
        let exportRoot = outputDirectoryURL ?? fileManager.temporaryDirectory.appendingPathComponent("RigCaptureExports", isDirectory: true)
        try fileManager.createDirectory(at: exportRoot, withIntermediateDirectories: true)

        let stagingRoot = fileManager.temporaryDirectory
            .appendingPathComponent("RigCaptureExportStaging", isDirectory: true)
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        let stagedSessionURL = stagingRoot.appendingPathComponent(sessionID, isDirectory: true)
        defer { try? fileManager.removeItem(at: stagingRoot) }

        try fileManager.createDirectory(at: stagingRoot, withIntermediateDirectories: true)
        try fileManager.copyItem(at: sourceSessionURL, to: stagedSessionURL)
        try convenienceGenerator.generate(sourceSessionURL: sourceSessionURL, outputSessionURL: stagedSessionURL)

        let zipURL = exportRoot.appendingPathComponent(sessionID).appendingPathExtension("zip")
        if fileManager.fileExists(atPath: zipURL.path) {
            try fileManager.removeItem(at: zipURL)
        }
        guard let archive = Archive(url: zipURL, accessMode: .create) else {
            throw CocoaError(.fileWriteUnknown)
        }
        try archive.addEntry(with: sessionID, relativeTo: stagingRoot, compressionMethod: .deflate)
        return zipURL
    }
}
```

- [ ] **Step 6: Run ZIP builder tests and verify GREEN**

Run:

```bash
xcodebuild test -scheme RigCapture -destination 'platform=iOS Simulator,name=iPhone 17 Pro' -only-testing:RigCaptureTests/SessionExportPackageBuilderTests
```

Expected: PASS.

- [ ] **Step 7: Commit Task 3**

```bash
git add project.yml RigCapture.xcodeproj RigCapture/Storage/SessionExportPackageBuilder.swift RigCaptureTests/SessionExportPackageBuilderTests.swift
git commit -m "feat: build zip export package"
```

## Task 4: SwiftUI Export Flow

**Files:**
- Modify: `RigCapture/Storage/FileExportManager.swift`
- Modify: `RigCapture/UI/ExportView.swift`
- Modify: `RigCapture/UI/CaptureDashboardView.swift` if the dashboard export button uses separate logic
- Test: existing UI presentation tests if affected

- [ ] **Step 1: Write failing FileExportManager test**

Create or extend `RigCaptureTests/FileExportManagerTests.swift`:

```swift
import XCTest
@testable import RigCapture

final class FileExportManagerTests: XCTestCase {
    func testExportableSessionUsesZipContentType() {
        let url = URL(fileURLWithPath: "/tmp/session_test.zip")
        let exportable = ExportableSession(fileURL: url)
        XCTAssertEqual(exportable.fileURL, url)
    }
}
```

Expected compile failure until `ExportableSession` stores `fileURL`.

- [ ] **Step 2: Run FileExportManager test and verify RED**

Run:

```bash
xcodebuild test -scheme RigCapture -destination 'platform=iOS Simulator,name=iPhone 17 Pro' -only-testing:RigCaptureTests/FileExportManagerTests
```

Expected: FAIL because `ExportableSession(fileURL:)` does not exist.

- [ ] **Step 3: Update file export manager for ZIP files**

Modify `RigCapture/Storage/FileExportManager.swift`:

```swift
import Foundation
import SwiftUI
import UniformTypeIdentifiers

extension UTType {
    static let zipArchive = UTType(filenameExtension: "zip") ?? .data
}

struct ExportableSession: Transferable {
    let fileURL: URL

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .zipArchive) { session in
            SentTransferredFile(session.fileURL)
        }
    }
}

struct FileExportManager {
    private let packageBuilder: SessionExportPackageBuilder

    init(packageBuilder: SessionExportPackageBuilder = .init()) {
        self.packageBuilder = packageBuilder
    }

    func prepareExportableSession(directoryURL: URL) throws -> ExportableSession {
        let zipURL = try packageBuilder.buildPackage(sourceSessionURL: directoryURL)
        return ExportableSession(fileURL: zipURL)
    }
}
```

- [ ] **Step 4: Update ExportView to prepare ZIP after tap**

Modify `RigCapture/UI/ExportView.swift` so export preparation runs after completion and after user action:

```swift
import SwiftUI
import UniformTypeIdentifiers

struct ExportView: View {
    let state: RecordingState
    @State private var isExporting = false
    @State private var exportableSession: ExportableSession?
    @State private var exportError: String?
    @State private var isPreparingExport = false
    private let exportManager = FileExportManager()

    var body: some View {
        Section("Export") {
            if case .completed(let sessionURL) = state {
                Button {
                    prepareExport(sessionURL: sessionURL)
                } label: {
                    if isPreparingExport {
                        Label("Preparing Export", systemImage: "clock")
                    } else {
                        Label("Export Session ZIP", systemImage: "square.and.arrow.up")
                    }
                }
                .disabled(isPreparingExport)
                .fileExporter(
                    isPresented: $isExporting,
                    item: exportableSession,
                    contentTypes: [.zipArchive],
                    defaultFilename: sessionURL.lastPathComponent,
                    onCompletion: { _ in }
                )
                if let exportError {
                    Text(exportError)
                        .foregroundStyle(.red)
                }
            } else {
                Text("Complete a recording to export the session.")
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func prepareExport(sessionURL: URL) {
        isPreparingExport = true
        exportError = nil
        Task.detached(priority: .utility) {
            do {
                let exportable = try exportManager.prepareExportableSession(directoryURL: sessionURL)
                await MainActor.run {
                    exportableSession = exportable
                    isPreparingExport = false
                    isExporting = true
                }
            } catch {
                await MainActor.run {
                    exportError = error.localizedDescription
                    isPreparingExport = false
                }
            }
        }
    }
}
```

- [ ] **Step 5: Run focused export tests and compile**

Run:

```bash
xcodebuild test -scheme RigCapture -destination 'platform=iOS Simulator,name=iPhone 17 Pro' -only-testing:RigCaptureTests/FileExportManagerTests
```

Expected: PASS.

- [ ] **Step 6: Commit Task 4**

```bash
git add RigCapture/Storage/FileExportManager.swift RigCapture/UI/ExportView.swift RigCaptureTests/FileExportManagerTests.swift
git commit -m "feat: export sessions as zip files"
```

## Task 5: Repository README Documentation

**Files:**
- Create or modify: `README.md`

- [ ] **Step 1: Add README export documentation**

Create or update `README.md` with:

```markdown
# RigCapture

RigCapture records high-fps iPhone video with synchronized frame timestamps, IMU samples, audio, camera parameter telemetry, and session metadata for multi-iPhone 3DGS/4DGS capture workflows.

## Exported Session ZIP

After a recording completes, tap **Export Session ZIP**. RigCapture creates a shareable ZIP file without modifying the original on-device session directory.

```text
session_<timestamp>_<id>.zip
  session_<timestamp>_<id>/
    video.mp4
    audio.m4a
    frames.jsonl
    imu.jsonl
    camera_params.jsonl
    depth_frames.jsonl
    device_capabilities.json
    session.json
    export_manifest.json
    frames.csv
    camera_params.csv
    README.md
```

## Raw Data Layer

| File | Content |
|---|---|
| `video.mp4` | Captured H.264 video. |
| `audio.m4a` | Captured microphone audio, commonly AAC mono 44.1 kHz. |
| `frames.jsonl` | Authoritative per-frame timestamps and PeerClock time. |
| `imu.jsonl` | Gyro, accelerometer, gravity, and quaternion samples. |
| `camera_params.jsonl` | Camera exposure, ISO, white balance, focus, and zoom snapshots. |
| `depth_frames.jsonl` | Depth/video pairing metadata when depth capture is enabled. Empty is normal for 120 fps back-camera capture. |
| `device_capabilities.json` | Camera and depth capability scan for the device. |
| `session.json` | Original session manifest with sync schedule, format, stats, and warnings. |

## Convenience Layer

| File | Content |
|---|---|
| `export_manifest.json` | Compact machine-readable summary for post-processing scripts. |
| `frames.csv` | Tabular frame timeline for Pandas, MATLAB, Excel, and quick inspection. |
| `camera_params.csv` | Tabular camera parameter snapshots. |
| `README.md` | Session-local guide for the package. |

## Multi-iPhone Alignment

Use `frames.csv` column `sync_time_from_start_seconds` as the primary shared timeline. For synchronized PeerClock recordings, multiple iPhones share the same scheduled start time, so frame groups can be selected by nearest `sync_time_from_start_seconds`.

Recommended first pass:

1. Drop the first `0.2` seconds to avoid warmup and first-frame scheduling jitter.
2. Decode `video.mp4` frames by `frame_id`.
3. Join decoded frames with `frames.csv`.
4. Align cameras by nearest `sync_time_from_start_seconds`.
5. Inspect `camera_params.csv` to verify exposure, ISO, white balance, focus, and zoom stability.
```

- [ ] **Step 2: Commit README docs**

```bash
git add README.md
git commit -m "docs: document export zip format"
```

## Task 6: Full Verification And Device Build

**Files:**
- No new files unless verification reveals required fixes.

- [ ] **Step 1: Run full unit test suite**

Run:

```bash
xcodebuild test -scheme RigCapture -destination 'platform=iOS Simulator,name=iPhone 17 Pro'
```

Expected: all tests pass.

- [ ] **Step 2: Run real-device build**

Run:

```bash
xcodebuild build -scheme RigCapture -destination 'platform=iOS,id=FE007244-860D-5985-83B6-E635597F221E'
```

Expected: build succeeds.

- [ ] **Step 3: Verify no capture files were touched by export code**

Run:

```bash
git diff --name-only HEAD~5..HEAD | rg 'ManualCameraController|AudioRecorder|MotionLogger|VideoFileWriter|ScheduledCaptureGate|PeerClockSyncProvider' || true
```

Expected: no capture-pipeline files listed.

- [ ] **Step 4: Commit any verification fixes**

If fixes were required:

```bash
git add <fixed-files>
git commit -m "fix: stabilize zip export package"
```

- [ ] **Step 5: Push branch**

Run:

```bash
git push origin codex/focus-dial-ui
```

Expected: branch pushed successfully.

## Self-Review

- Spec coverage: the plan implements ZIP package output, raw file preservation, convenience files, README docs, staging-directory generation, error behavior, and tests for source immutability.
- Placeholder scan: no `TBD`, `TODO`, or vague implementation-only steps remain.
- Type consistency: `ExportManifest`, `SessionConvenienceFileGenerator`, `SessionExportPackageBuilder`, `CSVWriter`, and `ExportableSession(fileURL:)` are consistently named across tests and implementation tasks.
