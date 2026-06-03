# RigCapture v0.1 Single-Device Capture Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build a native SwiftUI iOS app that records one-iPhone capture sessions containing video, frame timestamps, IMU samples, audio, camera parameter snapshots, session metadata, device capabilities, and a Mac-side session checker.

**Architecture:** Use a deterministic XcodeGen project with a single iOS app target, a unit-test target, and a Python postprocess folder. Keep UI, capture, sensors, storage, and models separate; capture callbacks stay lightweight and hand work to focused writers/loggers.

**Tech Stack:** SwiftUI, AVFoundation, CoreMotion, XCTest, Python 3 standard library, Xcode 26.5, iOS 17+, XcodeGen.

---

## Source Spec

Implement against:

```text
docs/superpowers/specs/2026-06-04-rigcapture-v0.1-single-device-design.md
```

## File Structure Map

Create these files:

```text
project.yml
RigCapture/App/RigCaptureApp.swift
RigCapture/App/Info.plist
RigCapture/UI/DeviceStatusView.swift
RigCapture/UI/CaptureConfigView.swift
RigCapture/UI/RecordingView.swift
RigCapture/UI/ExportView.swift
RigCapture/UI/ContentView.swift
RigCapture/Capture/DeviceCapabilityScanner.swift
RigCapture/Capture/CaptureFormatSelector.swift
RigCapture/Capture/ManualCameraController.swift
RigCapture/Capture/CameraParameterController.swift
RigCapture/Capture/VideoFileWriter.swift
RigCapture/Capture/AudioRecorder.swift
RigCapture/Sensors/MotionLogger.swift
RigCapture/Storage/SessionManager.swift
RigCapture/Storage/JSONLWriter.swift
RigCapture/Storage/FileExportManager.swift
RigCapture/Storage/DiskSpaceMonitor.swift
RigCapture/Models/DeviceCapabilities.swift
RigCapture/Models/CaptureFormatOption.swift
RigCapture/Models/CaptureConfig.swift
RigCapture/Models/SessionManifest.swift
RigCapture/Models/FrameRecord.swift
RigCapture/Models/IMURecord.swift
RigCapture/Models/CameraParamRecord.swift
RigCapture/Models/RecordingStats.swift
RigCapture/Models/RecordingState.swift
RigCaptureTests/CaptureFormatSelectorTests.swift
RigCaptureTests/SessionManagerTests.swift
RigCaptureTests/JSONLWriterTests.swift
RigCaptureTests/CameraParameterRecordTests.swift
postprocess/check_session.py
postprocess/tests/test_check_session.py
```

Modify these files if they already exist:

```text
docs/superpowers/plans/2026-06-04-rigcapture-v0.1-single-device-capture.md
```

## Task 1: Deterministic Xcode Project Scaffold

**Files:**
- Create: `project.yml`
- Create: `RigCapture/App/RigCaptureApp.swift`
- Create: `RigCapture/App/Info.plist`
- Create: `RigCapture/UI/ContentView.swift`

- [ ] **Step 1: Install XcodeGen if missing**

Run:

```bash
which xcodegen || brew install xcodegen
```

Expected: `xcodegen` is available on PATH.

- [ ] **Step 2: Create `project.yml`**

Create `project.yml` with:

```yaml
name: RigCapture
options:
  bundleIdPrefix: com.rigcapture
  deploymentTarget:
    iOS: "17.0"
settings:
  base:
    SWIFT_VERSION: "5.0"
    IPHONEOS_DEPLOYMENT_TARGET: "17.0"
targets:
  RigCapture:
    type: application
    platform: iOS
    sources:
      - path: RigCapture
    settings:
      base:
        PRODUCT_BUNDLE_IDENTIFIER: com.rigcapture.app
        INFOPLIST_FILE: RigCapture/App/Info.plist
        GENERATE_INFOPLIST_FILE: NO
    scheme:
      testTargets:
        - RigCaptureTests
  RigCaptureTests:
    type: bundle.unit-test
    platform: iOS
    sources:
      - path: RigCaptureTests
    dependencies:
      - target: RigCapture
```

- [ ] **Step 3: Create `Info.plist`**

Create `RigCapture/App/Info.plist` with:

```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleDevelopmentRegion</key>
  <string>$(DEVELOPMENT_LANGUAGE)</string>
  <key>CFBundleExecutable</key>
  <string>$(EXECUTABLE_NAME)</string>
  <key>CFBundleIdentifier</key>
  <string>$(PRODUCT_BUNDLE_IDENTIFIER)</string>
  <key>CFBundleInfoDictionaryVersion</key>
  <string>6.0</string>
  <key>CFBundleName</key>
  <string>$(PRODUCT_NAME)</string>
  <key>CFBundlePackageType</key>
  <string>$(PRODUCT_BUNDLE_PACKAGE_TYPE)</string>
  <key>CFBundleShortVersionString</key>
  <string>0.1.0</string>
  <key>CFBundleVersion</key>
  <string>1</string>
  <key>LSRequiresIPhoneOS</key>
  <true/>
  <key>NSCameraUsageDescription</key>
  <string>RigCapture records camera video for 3D capture sessions.</string>
  <key>NSMicrophoneUsageDescription</key>
  <string>RigCapture records audio synchronization signals during capture.</string>
  <key>NSMotionUsageDescription</key>
  <string>RigCapture records motion sensor data for capture diagnostics.</string>
  <key>UIApplicationSceneManifest</key>
  <dict>
    <key>UIApplicationSupportsMultipleScenes</key>
    <false/>
  </dict>
  <key>UILaunchScreen</key>
  <dict/>
  <key>UISupportedInterfaceOrientations</key>
  <array>
    <string>UIInterfaceOrientationPortrait</string>
    <string>UIInterfaceOrientationLandscapeLeft</string>
    <string>UIInterfaceOrientationLandscapeRight</string>
  </array>
</dict>
</plist>
```

- [ ] **Step 4: Create minimal SwiftUI app**

Create `RigCapture/App/RigCaptureApp.swift` with:

```swift
import SwiftUI

@main
struct RigCaptureApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}
```

Create `RigCapture/UI/ContentView.swift` with:

```swift
import SwiftUI

struct ContentView: View {
    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                Text("RigCapture")
                    .font(.title)
                    .fontWeight(.semibold)
                Text("Single-device capture MVP")
                    .foregroundStyle(.secondary)
            }
            .padding()
            .navigationTitle("RigCapture")
        }
    }
}

#Preview {
    ContentView()
}
```

- [ ] **Step 5: Generate the Xcode project**

Run:

```bash
xcodegen generate
```

Expected: `RigCapture.xcodeproj` is generated.

- [ ] **Step 6: Build for simulator**

Run:

```bash
xcodebuild -project RigCapture.xcodeproj -scheme RigCapture -destination 'platform=iOS Simulator,name=iPhone 16' build
```

Expected: build succeeds. If the simulator name is unavailable, run `xcrun simctl list devices available` and use an available iPhone simulator.

- [ ] **Step 7: Commit scaffold**

```bash
git add project.yml RigCapture RigCapture.xcodeproj
git commit -m "chore: scaffold RigCapture iOS project"
```

## Task 2: Core Models And Codable Schemas

**Files:**
- Create: `RigCapture/Models/DeviceCapabilities.swift`
- Create: `RigCapture/Models/CaptureFormatOption.swift`
- Create: `RigCapture/Models/CaptureConfig.swift`
- Create: `RigCapture/Models/SessionManifest.swift`
- Create: `RigCapture/Models/FrameRecord.swift`
- Create: `RigCapture/Models/IMURecord.swift`
- Create: `RigCapture/Models/CameraParamRecord.swift`
- Create: `RigCapture/Models/RecordingStats.swift`
- Create: `RigCapture/Models/RecordingState.swift`
- Test: `RigCaptureTests/CameraParameterRecordTests.swift`

- [ ] **Step 1: Write Codable smoke tests**

Create `RigCaptureTests/CameraParameterRecordTests.swift` with:

```swift
import XCTest
@testable import RigCapture

final class CameraParameterRecordTests: XCTestCase {
    func testInitialCameraParamRecordEncodesRequestedAndAppliedValues() throws {
        let record = CameraParamRecord.initial(
            tSeconds: 0,
            requestedISO: 200,
            appliedISO: 200,
            requestedExposureDurationSeconds: 1.0 / 240.0,
            appliedExposureDurationSeconds: 1.0 / 240.0,
            whiteBalanceTemperature: 5200,
            whiteBalanceTint: 0,
            lensPosition: 0.72,
            zoomFactor: 1.0,
            focusMode: "locked",
            exposureMode: "custom",
            whiteBalanceMode: "locked"
        )

        let data = try JSONEncoder().encode(record)
        let object = try JSONSerialization.jsonObject(with: data) as? [String: Any]

        XCTAssertEqual(object?["kind"] as? String, "initial")
        XCTAssertEqual(object?["requested_iso"] as? Double, 200)
        XCTAssertEqual(object?["applied_iso"] as? Double, 200)
    }

    func testFrameRecordEncodesSnakeCaseFields() throws {
        let record = FrameRecord(
            frameID: 1,
            ptsSeconds: 0.008333,
            hostTimeSeconds: 123456.0084,
            durationSeconds: 0.008333
        )

        let data = try JSONEncoder().encode(record)
        let object = try JSONSerialization.jsonObject(with: data) as? [String: Any]

        XCTAssertEqual(object?["frame_id"] as? Int, 1)
        XCTAssertEqual(object?["pts_seconds"] as? Double, 0.008333)
    }
}
```

- [ ] **Step 2: Run tests and verify failure**

Run:

```bash
xcodebuild -project RigCapture.xcodeproj -scheme RigCapture -destination 'platform=iOS Simulator,name=iPhone 16' test
```

Expected: test build fails because model types are not defined.

- [ ] **Step 3: Add model files**

Create `RigCapture/Models/CaptureFormatOption.swift` with:

```swift
import Foundation

struct CaptureFormatOption: Codable, Equatable, Identifiable {
    var id: String { "\(cameraPosition)-\(lens)-\(width)x\(height)-\(maxFPS)" }
    let cameraPosition: String
    let lens: String
    let width: Int
    let height: Int
    let minFPS: Double
    let maxFPS: Double
    let supportsCustomExposure: Bool
    let supportsWhiteBalanceLock: Bool
    let supportsFocusLock: Bool

    enum CodingKeys: String, CodingKey {
        case cameraPosition = "camera_position"
        case lens
        case width
        case height
        case minFPS = "min_fps"
        case maxFPS = "max_fps"
        case supportsCustomExposure = "supports_custom_exposure"
        case supportsWhiteBalanceLock = "supports_white_balance_lock"
        case supportsFocusLock = "supports_focus_lock"
    }
}
```

Create `RigCapture/Models/DeviceCapabilities.swift` with:

```swift
import Foundation

struct DeviceCapabilities: Codable, Equatable {
    let schemaVersion: Int
    let deviceName: String
    let systemVersion: String
    let formats: [CaptureFormatOption]
    let microphoneAvailable: Bool
    let motionAvailable: Bool
    let freeDiskBytes: Int64

    enum CodingKeys: String, CodingKey {
        case schemaVersion = "schema_version"
        case deviceName = "device_name"
        case systemVersion = "system_version"
        case formats
        case microphoneAvailable = "microphone_available"
        case motionAvailable = "motion_available"
        case freeDiskBytes = "free_disk_bytes"
    }
}
```

Create `RigCapture/Models/CaptureConfig.swift` with:

```swift
import Foundation

struct CaptureConfig: Codable, Equatable {
    let selectedFormat: CaptureFormatOption
    let targetFPS: Double
    let requestedISO: Double?
    let requestedExposureDurationSeconds: Double?
    let requestedWhiteBalanceTemperature: Double?
    let requestedWhiteBalanceTint: Double?
    let requestedLensPosition: Double?
    let zoomFactor: Double

    enum CodingKeys: String, CodingKey {
        case selectedFormat = "selected_format"
        case targetFPS = "target_fps"
        case requestedISO = "requested_iso"
        case requestedExposureDurationSeconds = "requested_exposure_duration_seconds"
        case requestedWhiteBalanceTemperature = "requested_white_balance_temperature"
        case requestedWhiteBalanceTint = "requested_white_balance_tint"
        case requestedLensPosition = "requested_lens_position"
        case zoomFactor = "zoom_factor"
    }
}
```

Create `RigCapture/Models/RecordingStats.swift` with:

```swift
import Foundation

struct RecordingStats: Codable, Equatable {
    var durationSeconds: Double
    var frameCount: Int
    var droppedFrameEstimate: Int
    var imuSampleCount: Int

    enum CodingKeys: String, CodingKey {
        case durationSeconds = "duration_seconds"
        case frameCount = "frame_count"
        case droppedFrameEstimate = "dropped_frame_estimate"
        case imuSampleCount = "imu_sample_count"
    }
}
```

Create `RigCapture/Models/SessionManifest.swift` with:

```swift
import Foundation

struct SessionManifest: Codable, Equatable {
    struct SelectedFormat: Codable, Equatable {
        let cameraPosition: String
        let lens: String
        let width: Int
        let height: Int
        let targetFPS: Double
        var actualFPSEstimate: Double?
        let selectionReason: String

        enum CodingKeys: String, CodingKey {
            case cameraPosition = "camera_position"
            case lens
            case width
            case height
            case targetFPS = "target_fps"
            case actualFPSEstimate = "actual_fps_estimate"
            case selectionReason = "selection_reason"
        }
    }

    struct Files: Codable, Equatable {
        let video: String
        let audio: String
        let frames: String
        let imu: String
        let cameraParams: String
        let deviceCapabilities: String

        enum CodingKeys: String, CodingKey {
            case video
            case audio
            case frames
            case imu
            case cameraParams = "camera_params"
            case deviceCapabilities = "device_capabilities"
        }
    }

    let schemaVersion: Int
    let appVersion: String
    let sessionID: String
    var status: String
    let captureMode: String
    let deviceLabel: String
    let startedAtWallTime: String
    var endedAtWallTime: String?
    var selectedFormat: SelectedFormat
    let files: Files
    var recordingStats: RecordingStats
    var warnings: [String]
    var failedComponent: String?

    enum CodingKeys: String, CodingKey {
        case schemaVersion = "schema_version"
        case appVersion = "app_version"
        case sessionID = "session_id"
        case status
        case captureMode = "capture_mode"
        case deviceLabel = "device_label"
        case startedAtWallTime = "started_at_wall_time"
        case endedAtWallTime = "ended_at_wall_time"
        case selectedFormat = "selected_format"
        case files
        case recordingStats = "recording_stats"
        case warnings
        case failedComponent = "failed_component"
    }
}
```

Create `RigCapture/Models/FrameRecord.swift` with:

```swift
import Foundation

struct FrameRecord: Codable, Equatable {
    let frameID: Int
    let ptsSeconds: Double
    let hostTimeSeconds: Double
    let durationSeconds: Double

    enum CodingKeys: String, CodingKey {
        case frameID = "frame_id"
        case ptsSeconds = "pts_seconds"
        case hostTimeSeconds = "host_time_seconds"
        case durationSeconds = "duration_seconds"
    }
}
```

Create `RigCapture/Models/IMURecord.swift` with:

```swift
import Foundation

struct IMURecord: Codable, Equatable {
    let tSeconds: Double
    let gyro: [Double]
    let accel: [Double]
    let gravity: [Double]
    let quat: [Double]

    enum CodingKeys: String, CodingKey {
        case tSeconds = "t_seconds"
        case gyro
        case accel
        case gravity
        case quat
    }
}
```

Create `RigCapture/Models/CameraParamRecord.swift` with:

```swift
import Foundation

struct CameraParamRecord: Codable, Equatable {
    let kind: String
    let tSeconds: Double
    let requestedISO: Double?
    let appliedISO: Double
    let requestedExposureDurationSeconds: Double?
    let appliedExposureDurationSeconds: Double
    let whiteBalanceTemperature: Double
    let whiteBalanceTint: Double
    let lensPosition: Double
    let zoomFactor: Double
    let focusMode: String?
    let exposureMode: String?
    let whiteBalanceMode: String?

    enum CodingKeys: String, CodingKey {
        case kind
        case tSeconds = "t_seconds"
        case requestedISO = "requested_iso"
        case appliedISO = "applied_iso"
        case requestedExposureDurationSeconds = "requested_exposure_duration_seconds"
        case appliedExposureDurationSeconds = "applied_exposure_duration_seconds"
        case whiteBalanceTemperature = "white_balance_temperature"
        case whiteBalanceTint = "white_balance_tint"
        case lensPosition = "lens_position"
        case zoomFactor = "zoom_factor"
        case focusMode = "focus_mode"
        case exposureMode = "exposure_mode"
        case whiteBalanceMode = "white_balance_mode"
    }

    static func initial(
        tSeconds: Double,
        requestedISO: Double?,
        appliedISO: Double,
        requestedExposureDurationSeconds: Double?,
        appliedExposureDurationSeconds: Double,
        whiteBalanceTemperature: Double,
        whiteBalanceTint: Double,
        lensPosition: Double,
        zoomFactor: Double,
        focusMode: String,
        exposureMode: String,
        whiteBalanceMode: String
    ) -> CameraParamRecord {
        CameraParamRecord(
            kind: "initial",
            tSeconds: tSeconds,
            requestedISO: requestedISO,
            appliedISO: appliedISO,
            requestedExposureDurationSeconds: requestedExposureDurationSeconds,
            appliedExposureDurationSeconds: appliedExposureDurationSeconds,
            whiteBalanceTemperature: whiteBalanceTemperature,
            whiteBalanceTint: whiteBalanceTint,
            lensPosition: lensPosition,
            zoomFactor: zoomFactor,
            focusMode: focusMode,
            exposureMode: exposureMode,
            whiteBalanceMode: whiteBalanceMode
        )
    }

    static func snapshot(
        tSeconds: Double,
        appliedISO: Double,
        appliedExposureDurationSeconds: Double,
        whiteBalanceTemperature: Double,
        whiteBalanceTint: Double,
        lensPosition: Double,
        zoomFactor: Double
    ) -> CameraParamRecord {
        CameraParamRecord(
            kind: "snapshot",
            tSeconds: tSeconds,
            requestedISO: nil,
            appliedISO: appliedISO,
            requestedExposureDurationSeconds: nil,
            appliedExposureDurationSeconds: appliedExposureDurationSeconds,
            whiteBalanceTemperature: whiteBalanceTemperature,
            whiteBalanceTint: whiteBalanceTint,
            lensPosition: lensPosition,
            zoomFactor: zoomFactor,
            focusMode: nil,
            exposureMode: nil,
            whiteBalanceMode: nil
        )
    }
}
```

Create `RigCapture/Models/RecordingState.swift` with:

```swift
import Foundation

enum RecordingState: Equatable {
    case idle
    case preparing
    case recording(startedAt: Date)
    case stopping
    case completed(sessionURL: URL)
    case failed(component: String, message: String)
}
```

- [ ] **Step 4: Run tests**

Run:

```bash
xcodebuild -project RigCapture.xcodeproj -scheme RigCapture -destination 'platform=iOS Simulator,name=iPhone 16' test
```

Expected: tests pass.

- [ ] **Step 5: Commit models**

```bash
git add RigCapture/Models RigCaptureTests/CameraParameterRecordTests.swift
git commit -m "feat: define capture session models"
```

## Task 3: JSONLWriter And SessionManager

**Files:**
- Create: `RigCapture/Storage/JSONLWriter.swift`
- Create: `RigCapture/Storage/SessionManager.swift`
- Test: `RigCaptureTests/JSONLWriterTests.swift`
- Test: `RigCaptureTests/SessionManagerTests.swift`

- [ ] **Step 1: Write JSONL and session tests**

Create `RigCaptureTests/JSONLWriterTests.swift` with:

```swift
import XCTest
@testable import RigCapture

final class JSONLWriterTests: XCTestCase {
    func testWriterAppendsOneJSONObjectPerLine() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let file = directory.appendingPathComponent("frames.jsonl")
        let writer = try JSONLWriter(url: file)

        try writer.append(FrameRecord(frameID: 0, ptsSeconds: 0, hostTimeSeconds: 10, durationSeconds: 0.008333))
        try writer.append(FrameRecord(frameID: 1, ptsSeconds: 0.008333, hostTimeSeconds: 10.008333, durationSeconds: 0.008333))
        try writer.close()

        let contents = try String(contentsOf: file, encoding: .utf8)
        let lines = contents.split(separator: "\n")
        XCTAssertEqual(lines.count, 2)
        XCTAssertTrue(lines[0].contains("\"frame_id\":0"))
        XCTAssertTrue(lines[1].contains("\"frame_id\":1"))
    }
}
```

Create `RigCaptureTests/SessionManagerTests.swift` with:

```swift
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
        XCTAssertEqual(session.manifest.files.video, "video.mp4")
        XCTAssertEqual(session.framesURL.lastPathComponent, "frames.jsonl")
        XCTAssertEqual(session.cameraParamsURL.lastPathComponent, "camera_params.jsonl")
    }
}
```

- [ ] **Step 2: Run tests and verify failure**

Run:

```bash
xcodebuild -project RigCapture.xcodeproj -scheme RigCapture -destination 'platform=iOS Simulator,name=iPhone 16' test
```

Expected: test build fails because `JSONLWriter` and `SessionManager` are not defined.

- [ ] **Step 3: Implement JSONLWriter**

Create `RigCapture/Storage/JSONLWriter.swift` with:

```swift
import Foundation

final class JSONLWriter {
    private let handle: FileHandle
    private let encoder: JSONEncoder
    private var isClosed = false

    init(url: URL) throws {
        FileManager.default.createFile(atPath: url.path, contents: nil)
        self.handle = try FileHandle(forWritingTo: url)
        self.encoder = JSONEncoder()
        self.encoder.outputFormatting = [.withoutEscapingSlashes]
    }

    func append<T: Encodable>(_ value: T) throws {
        guard !isClosed else {
            throw NSError(domain: "JSONLWriter", code: 1, userInfo: [NSLocalizedDescriptionKey: "writer is closed"])
        }
        let data = try encoder.encode(value)
        handle.write(data)
        handle.write(Data([0x0A]))
    }

    func close() throws {
        guard !isClosed else { return }
        try handle.synchronize()
        try handle.close()
        isClosed = true
    }

    deinit {
        try? close()
    }
}
```

- [ ] **Step 4: Implement SessionManager**

Create `RigCapture/Storage/SessionManager.swift` with:

```swift
import Foundation
import UIKit

struct CaptureSessionFiles {
    let directoryURL: URL
    let manifestURL: URL
    let deviceCapabilitiesURL: URL
    let videoURL: URL
    let audioURL: URL
    let framesURL: URL
    let imuURL: URL
    let cameraParamsURL: URL
    var manifest: SessionManifest
}

final class SessionManager {
    private let rootDirectory: URL
    private let encoder: JSONEncoder

    init(rootDirectory: URL? = nil) {
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        self.rootDirectory = rootDirectory ?? documents.appendingPathComponent("RigCaptureSessions")
        self.encoder = JSONEncoder()
        self.encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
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
            deviceCapabilities: "device_capabilities.json"
        )

        let selected = SessionManifest.SelectedFormat(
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
            startedAtWallTime: ISO8601DateFormatter().string(from: Date()),
            endedAtWallTime: nil,
            selectedFormat: selected,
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
```

- [ ] **Step 5: Run tests**

Run:

```bash
xcodebuild -project RigCapture.xcodeproj -scheme RigCapture -destination 'platform=iOS Simulator,name=iPhone 16' test
```

Expected: tests pass.

- [ ] **Step 6: Commit storage foundation**

```bash
git add RigCapture/Storage RigCaptureTests/JSONLWriterTests.swift RigCaptureTests/SessionManagerTests.swift
git commit -m "feat: add session storage writers"
```

## Task 4: Format Selection And Device Capability Scanning

**Files:**
- Modify: `RigCapture/Models/CaptureFormatOption.swift`
- Create: `RigCapture/Capture/CaptureFormatSelector.swift`
- Create: `RigCapture/Capture/DeviceCapabilityScanner.swift`
- Test: `RigCaptureTests/CaptureFormatSelectorTests.swift`

- [ ] **Step 0: Extend CaptureFormatOption with stable identity fields**

Update `RigCapture/Models/CaptureFormatOption.swift` so exact scanned camera formats can be reselected later:

```swift
struct CaptureFormatOption: Codable, Equatable, Identifiable {
    var id: String {
        [
            deviceUniqueID ?? "unknown_device",
            formatIdentifier ?? "unknown_format",
            formatIndex.map(String.init) ?? "unknown_format_index",
            frameRateRangeIndex.map(String.init) ?? "unknown_range_index",
            pixelFormat ?? "unknown_pixel_format",
            cameraPosition,
            lens,
            "\(width)x\(height)",
            "\(minFPS)-\(maxFPS)"
        ].joined(separator: "-")
    }

    let deviceUniqueID: String?
    let formatIndex: Int?
    let frameRateRangeIndex: Int?
    let pixelFormat: String?
    let formatIdentifier: String?
    let cameraPosition: String
    let lens: String
    let width: Int
    let height: Int
    let minFPS: Double
    let maxFPS: Double
    let supportsCustomExposure: Bool
    let supportsWhiteBalanceLock: Bool
    let supportsFocusLock: Bool

    init(
        deviceUniqueID: String? = nil,
        formatIndex: Int? = nil,
        frameRateRangeIndex: Int? = nil,
        pixelFormat: String? = nil,
        formatIdentifier: String? = nil,
        cameraPosition: String,
        lens: String,
        width: Int,
        height: Int,
        minFPS: Double,
        maxFPS: Double,
        supportsCustomExposure: Bool,
        supportsWhiteBalanceLock: Bool,
        supportsFocusLock: Bool
    ) {
        self.deviceUniqueID = deviceUniqueID
        self.formatIndex = formatIndex
        self.frameRateRangeIndex = frameRateRangeIndex
        self.pixelFormat = pixelFormat
        self.formatIdentifier = formatIdentifier
        self.cameraPosition = cameraPosition
        self.lens = lens
        self.width = width
        self.height = height
        self.minFPS = minFPS
        self.maxFPS = maxFPS
        self.supportsCustomExposure = supportsCustomExposure
        self.supportsWhiteBalanceLock = supportsWhiteBalanceLock
        self.supportsFocusLock = supportsFocusLock
    }

    enum CodingKeys: String, CodingKey {
        case deviceUniqueID = "device_unique_id"
        case formatIndex = "format_index"
        case frameRateRangeIndex = "frame_rate_range_index"
        case pixelFormat = "pixel_format"
        case formatIdentifier = "format_identifier"
        case cameraPosition = "camera_position"
        case lens
        case width
        case height
        case minFPS = "min_fps"
        case maxFPS = "max_fps"
        case supportsCustomExposure = "supports_custom_exposure"
        case supportsWhiteBalanceLock = "supports_white_balance_lock"
        case supportsFocusLock = "supports_focus_lock"
    }
}
```

- [ ] **Step 1: Write format selector tests**

Create `RigCaptureTests/CaptureFormatSelectorTests.swift` with:

```swift
import XCTest
@testable import RigCapture

final class CaptureFormatSelectorTests: XCTestCase {
    func testPrefers120FPSOver4K60() {
        let selection = CaptureFormatSelector().selectBestFormat(from: [
            format(width: 3840, height: 2160, maxFPS: 60),
            format(width: 1920, height: 1080, maxFPS: 120)
        ])

        XCTAssertEqual(selection?.format.width, 1920)
        XCTAssertEqual(selection?.format.height, 1080)
        XCTAssertEqual(selection?.targetFPS, 120)
        XCTAssertEqual(selection?.reason, "best_available_120fps_format")
    }

    func testFallsBackTo4K60When120Unavailable() {
        let selection = CaptureFormatSelector().selectBestFormat(from: [
            format(width: 1920, height: 1080, maxFPS: 30),
            format(width: 3840, height: 2160, maxFPS: 60)
        ])

        XCTAssertEqual(selection?.format.width, 3840)
        XCTAssertEqual(selection?.format.height, 2160)
        XCTAssertEqual(selection?.targetFPS, 60)
        XCTAssertEqual(selection?.reason, "fallback_4k60_format")
    }

    func testIgnoresSub1080HighFPSWhen1080OrBetterExists() {
        let selection = CaptureFormatSelector().selectBestFormat(from: [
            format(width: 1280, height: 720, maxFPS: 240),
            format(width: 1920, height: 1080, maxFPS: 120)
        ])

        XCTAssertEqual(selection?.format.width, 1920)
        XCTAssertEqual(selection?.format.height, 1080)
        XCTAssertEqual(selection?.targetFPS, 120)
        XCTAssertEqual(selection?.reason, "best_available_120fps_format")
    }

    func testPrefersHigherResolutionBeforeSurplusFPSIn120FPSTier() {
        let selection = CaptureFormatSelector().selectBestFormat(from: [
            format(width: 1920, height: 1080, maxFPS: 240),
            format(width: 3840, height: 2160, maxFPS: 120)
        ])

        XCTAssertEqual(selection?.format.width, 3840)
        XCTAssertEqual(selection?.format.height, 2160)
        XCTAssertEqual(selection?.targetFPS, 120)
        XCTAssertEqual(selection?.reason, "best_available_120fps_format")
    }

    func testFormatIdentityDistinguishesDuplicateSummaries() {
        let first = format(
            width: 1920,
            height: 1080,
            maxFPS: 120,
            deviceUniqueID: "device-a",
            formatIndex: 3,
            frameRateRangeIndex: 1,
            pixelFormat: "420f"
        )
        let second = format(
            width: 1920,
            height: 1080,
            maxFPS: 120,
            deviceUniqueID: "device-a",
            formatIndex: 4,
            frameRateRangeIndex: 1,
            pixelFormat: "420f"
        )

        XCTAssertEqual(first.deviceUniqueID, "device-a")
        XCTAssertEqual(first.formatIndex, 3)
        XCTAssertEqual(first.frameRateRangeIndex, 1)
        XCTAssertEqual(first.pixelFormat, "420f")
        XCTAssertNotEqual(first.id, second.id)
    }

    private func format(
        cameraPosition: String = "back",
        lens: String = "wide",
        width: Int,
        height: Int,
        minFPS: Double = 30,
        maxFPS: Double,
        deviceUniqueID: String? = nil,
        formatIndex: Int? = nil,
        frameRateRangeIndex: Int? = nil,
        pixelFormat: String? = nil
    ) -> CaptureFormatOption {
        CaptureFormatOption(
            deviceUniqueID: deviceUniqueID,
            formatIndex: formatIndex,
            frameRateRangeIndex: frameRateRangeIndex,
            pixelFormat: pixelFormat,
            cameraPosition: cameraPosition,
            lens: lens,
            width: width,
            height: height,
            minFPS: minFPS,
            maxFPS: maxFPS,
            supportsCustomExposure: true,
            supportsWhiteBalanceLock: true,
            supportsFocusLock: true
        )
    }
}
```

- [ ] **Step 2: Run tests and verify failure**

Run:

```bash
xcodebuild -project RigCapture.xcodeproj -scheme RigCapture -destination 'platform=iOS Simulator,name=iPhone 16' test
```

Expected: test build fails because `CaptureFormatSelector` is not defined.

- [ ] **Step 3: Implement CaptureFormatSelector**

Create `RigCapture/Capture/CaptureFormatSelector.swift` with:

```swift
import Foundation

struct CaptureFormatSelection: Equatable {
    let format: CaptureFormatOption
    let targetFPS: Double
    let reason: String
}

struct CaptureFormatSelector {
    func selectBestFormat(from formats: [CaptureFormatOption]) -> CaptureFormatSelection? {
        let backFormats = formats.filter { $0.cameraPosition == "back" }
        let candidates = backFormats.isEmpty ? formats : backFormats

        if let format = best120FPSFormat(from: candidates.filter({ $0.maxFPS >= 120 && $0.width >= 1920 && $0.height >= 1080 })) {
            return CaptureFormatSelection(
                format: format,
                targetFPS: 120,
                reason: "best_available_120fps_format"
            )
        }

        if let format = bestFormat(from: candidates.filter({ $0.width >= 3840 && $0.height >= 2160 && $0.maxFPS >= 60 })) {
            return CaptureFormatSelection(
                format: format,
                targetFPS: 60,
                reason: "fallback_4k60_format"
            )
        }

        guard let fallback = bestFormat(from: candidates) else {
            return nil
        }

        return CaptureFormatSelection(
            format: fallback,
            targetFPS: min(60, fallback.maxFPS),
            reason: "fallback_highest_usable_format"
        )
    }

    private func bestFormat(from formats: [CaptureFormatOption]) -> CaptureFormatOption? {
        formats.sorted { lhs, rhs in
            if lhs.maxFPS != rhs.maxFPS {
                return lhs.maxFPS > rhs.maxFPS
            }

            if lhs.pixelCount != rhs.pixelCount {
                return lhs.pixelCount > rhs.pixelCount
            }

            return lhs.stableSortKey < rhs.stableSortKey
        }.first
    }

    private func best120FPSFormat(from formats: [CaptureFormatOption]) -> CaptureFormatOption? {
        formats.sorted { lhs, rhs in
            if lhs.pixelCount != rhs.pixelCount {
                return lhs.pixelCount > rhs.pixelCount
            }

            if lhs.maxFPS != rhs.maxFPS {
                return lhs.maxFPS > rhs.maxFPS
            }

            return lhs.stableSortKey < rhs.stableSortKey
        }.first
    }
}

private extension CaptureFormatOption {
    var pixelCount: Int {
        width * height
    }

    var stableSortKey: String {
        id
    }
}
```

The 120fps tier intentionally prefers pixel count before surplus `maxFPS`, so a 4K120 format beats a 1080p240 format once both satisfy the 120fps floor.

- [ ] **Step 4: Implement DeviceCapabilityScanner**

Create `RigCapture/Capture/DeviceCapabilityScanner.swift` with:

```swift
import AVFoundation
import CoreMedia
import CoreMotion
import Foundation
import UIKit

struct DeviceCapabilityScanner {
    func scan() -> DeviceCapabilities {
        DeviceCapabilities(
            schemaVersion: 1,
            deviceName: UIDevice.current.name,
            systemVersion: UIDevice.current.systemVersion,
            formats: scanCameraFormats(),
            microphoneAvailable: AVCaptureDevice.default(for: .audio) != nil,
            motionAvailable: motionManager.isDeviceMotionAvailable,
            freeDiskBytes: availableDiskBytes()
        )
    }

    private let motionManager = CMMotionManager()

    private func scanCameraFormats() -> [CaptureFormatOption] {
        let discovery = AVCaptureDevice.DiscoverySession(
            deviceTypes: [
                .builtInWideAngleCamera,
                .builtInUltraWideCamera,
                .builtInTelephotoCamera
            ],
            mediaType: .video,
            position: .back
        )

        return discovery.devices.flatMap { device in
            device.formats.enumerated().flatMap { formatIndex, format in
                let dimensions = CMVideoFormatDescriptionGetDimensions(format.formatDescription)
                let pixelFormat = pixelFormatName(for: format)

                return format.videoSupportedFrameRateRanges.enumerated().map { rangeIndex, range in
                    CaptureFormatOption(
                        deviceUniqueID: device.uniqueID,
                        formatIndex: formatIndex,
                        frameRateRangeIndex: rangeIndex,
                        pixelFormat: pixelFormat,
                        formatIdentifier: "\(device.uniqueID)-format-\(formatIndex)-range-\(rangeIndex)-\(pixelFormat)",
                        cameraPosition: cameraPositionName(device.position),
                        lens: lensName(device.deviceType),
                        width: Int(dimensions.width),
                        height: Int(dimensions.height),
                        minFPS: range.minFrameRate,
                        maxFPS: range.maxFrameRate,
                        supportsCustomExposure: device.isExposureModeSupported(.custom),
                        supportsWhiteBalanceLock: device.isWhiteBalanceModeSupported(.locked),
                        supportsFocusLock: device.isFocusModeSupported(.locked)
                    )
                }
            }
        }
    }

    private func pixelFormatName(for format: AVCaptureDevice.Format) -> String {
        let subtype = CMFormatDescriptionGetMediaSubType(format.formatDescription)
        let bytes = [
            UInt8((subtype >> 24) & 0xff),
            UInt8((subtype >> 16) & 0xff),
            UInt8((subtype >> 8) & 0xff),
            UInt8(subtype & 0xff)
        ]

        return String(bytes: bytes, encoding: .macOSRoman) ?? "\(subtype)"
    }

    private func cameraPositionName(_ position: AVCaptureDevice.Position) -> String {
        switch position {
        case .back:
            return "back"
        case .front:
            return "front"
        case .unspecified:
            return "unspecified"
        @unknown default:
            return "unknown"
        }
    }

    private func lensName(_ deviceType: AVCaptureDevice.DeviceType) -> String {
        switch deviceType {
        case .builtInWideAngleCamera:
            return "wide"
        case .builtInUltraWideCamera:
            return "ultra_wide"
        case .builtInTelephotoCamera:
            return "telephoto"
        default:
            return deviceType.rawValue
        }
    }

    private func availableDiskBytes() -> Int64 {
        do {
            let values = try FileManager.default
                .urls(for: .documentDirectory, in: .userDomainMask)[0]
                .resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])

            return values.volumeAvailableCapacityForImportantUsage ?? 0
        } catch {
            return 0
        }
    }
}
```

- [ ] **Step 5: Run tests**

Run:

```bash
xcodebuild -project RigCapture.xcodeproj -scheme RigCapture -destination 'platform=iOS Simulator,name=iPhone 16' test
```

Expected: tests pass.

- [ ] **Step 6: Commit capability selection**

```bash
git add RigCapture/Capture/DeviceCapabilityScanner.swift RigCapture/Capture/CaptureFormatSelector.swift RigCaptureTests/CaptureFormatSelectorTests.swift
git commit -m "feat: add device capability scanning"
```

## Task 5: Disk Space, Export, And Device Status UI

**Files:**
- Create: `RigCapture/Storage/DiskSpaceMonitor.swift`
- Create: `RigCapture/Storage/FileExportManager.swift`
- Create: `RigCapture/UI/DeviceStatusView.swift`
- Create: `RigCapture/UI/CaptureConfigView.swift`
- Modify: `RigCapture/UI/ContentView.swift`

- [ ] **Step 1: Implement DiskSpaceMonitor**

Create `RigCapture/Storage/DiskSpaceMonitor.swift` with:

```swift
import Foundation

struct DiskSpaceMonitor {
    let minimumFreeBytes: Int64

    init(minimumFreeBytes: Int64 = 5_000_000_000) {
        self.minimumFreeBytes = minimumFreeBytes
    }

    func freeBytes() -> Int64 {
        let home = URL(fileURLWithPath: NSHomeDirectory())
        return (try? home.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]).volumeAvailableCapacityForImportantUsage) ?? 0
    }

    func canStartRecording() -> Bool {
        freeBytes() >= minimumFreeBytes
    }
}
```

- [ ] **Step 2: Implement FileExportManager**

Create `RigCapture/Storage/FileExportManager.swift` with:

```swift
import Foundation
import SwiftUI
import UniformTypeIdentifiers

struct ExportableSession: Transferable {
    let url: URL

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .folder) { session in
            SentTransferredFile(session.url)
        }
    }
}
```

- [ ] **Step 3: Implement status and config views**

Create `RigCapture/UI/DeviceStatusView.swift` with:

```swift
import SwiftUI

struct DeviceStatusView: View {
    let capabilities: DeviceCapabilities?
    let selection: CaptureFormatSelection?
    let freeDiskBytes: Int64

    var body: some View {
        Section("Device") {
            LabeledContent("Device", value: capabilities?.deviceName ?? "Not scanned")
            LabeledContent("iOS", value: capabilities?.systemVersion ?? "-")
            LabeledContent("Formats", value: "\(capabilities?.formats.count ?? 0)")
            LabeledContent("Free space", value: ByteCountFormatter.string(fromByteCount: freeDiskBytes, countStyle: .file))
            if let selection {
                LabeledContent("Recommended", value: "\(selection.format.width)x\(selection.format.height) @ \(Int(selection.targetFPS))fps")
                LabeledContent("Reason", value: selection.reason)
            }
        }
    }
}
```

Create `RigCapture/UI/CaptureConfigView.swift` with:

```swift
import SwiftUI

struct CaptureConfigView: View {
    var body: some View {
        Section("Camera Control") {
            LabeledContent("Exposure", value: "Custom or locked")
            LabeledContent("ISO", value: "Device range clamped")
            LabeledContent("White balance", value: "Locked when supported")
            LabeledContent("Focus", value: "Locked when supported")
            LabeledContent("Video output", value: "video.mp4")
        }
    }
}
```

- [ ] **Step 4: Wire ContentView to scan capabilities**

Replace `RigCapture/UI/ContentView.swift` with:

```swift
import SwiftUI

struct ContentView: View {
    @State private var capabilities: DeviceCapabilities?
    @State private var selection: CaptureFormatSelection?
    @State private var freeDiskBytes: Int64 = 0

    private let scanner = DeviceCapabilityScanner()
    private let selector = CaptureFormatSelector()
    private let disk = DiskSpaceMonitor()

    var body: some View {
        NavigationStack {
            List {
                DeviceStatusView(capabilities: capabilities, selection: selection, freeDiskBytes: freeDiskBytes)
                CaptureConfigView()
            }
            .navigationTitle("RigCapture")
            .toolbar {
                Button("Scan") {
                    scan()
                }
            }
            .onAppear {
                scan()
            }
        }
    }

    private func scan() {
        let capabilities = scanner.scan()
        self.capabilities = capabilities
        self.selection = selector.selectBestFormat(from: capabilities.formats)
        self.freeDiskBytes = disk.freeBytes()
    }
}

#Preview {
    ContentView()
}
```

- [ ] **Step 5: Build for simulator**

Run:

```bash
xcodebuild -project RigCapture.xcodeproj -scheme RigCapture -destination 'platform=iOS Simulator,name=iPhone 16' build
```

Expected: build succeeds. Simulator capability scan may show no physical camera formats; real-device scan is covered in manual acceptance.

- [ ] **Step 6: Commit UI status foundation**

```bash
git add RigCapture/Storage/DiskSpaceMonitor.swift RigCapture/Storage/FileExportManager.swift RigCapture/UI
git commit -m "feat: show device capture readiness"
```

## Task 6: Camera Parameters And Video Writer

**Files:**
- Create: `RigCapture/Capture/CameraParameterController.swift`
- Create: `RigCapture/Capture/VideoFileWriter.swift`

Review-corrected requirements for this task:

- `CameraParameterController` must record actual device state after camera API calls, not requested or merely clamped intent. Custom exposure, focus, and white-balance operations that complete asynchronously should add explicit pending-confirmation warnings. If custom exposure is unsupported, record the device's current ISO/exposure as applied.
- Requested white-balance temperature/tint must be converted to device gains, clamped to valid gain ranges, applied with locked white balance when supported, and snapshots must read actual temperature/tint from current device gains.
- `VideoFileWriter.append(sampleBuffer:)` must be throwing so writer failures, failed `startWriting()`, and failed appends are observable by recording orchestration. `finish` must report `Result<Void, Error>` and clear writer state after completion.
- Clamp helper logic must reject non-finite values and invalid ranges.

- [ ] **Step 0: Add focused clamp helper tests**

Create `RigCaptureTests/CameraParameterControllerTests.swift` with:

```swift
import XCTest
@testable import RigCapture

final class CameraParameterControllerTests: XCTestCase {
    func testFiniteClampClampsWithinValidRange() {
        XCTAssertEqual(CameraParameterControllerHelpers.finiteClamp(12, min: 0, max: 10, fallback: 5), 10)
        XCTAssertEqual(CameraParameterControllerHelpers.finiteClamp(-2, min: 0, max: 10, fallback: 5), 0)
        XCTAssertEqual(CameraParameterControllerHelpers.finiteClamp(7, min: 0, max: 10, fallback: 5), 7)
    }

    func testFiniteClampUsesFallbackForNonFiniteInputsAndInvalidRanges() {
        XCTAssertEqual(CameraParameterControllerHelpers.finiteClamp(.nan, min: 0, max: 10, fallback: 5), 5)
        XCTAssertEqual(CameraParameterControllerHelpers.finiteClamp(.infinity, min: 0, max: 10, fallback: 5), 5)
        XCTAssertEqual(CameraParameterControllerHelpers.finiteClamp(7, min: 10, max: 0, fallback: 5), 5)
    }
}
```

- [ ] **Step 1: Implement CameraParameterController**

Create `RigCapture/Capture/CameraParameterController.swift` with:

```swift
import AVFoundation
import Foundation

enum CameraParameterControllerHelpers {
    static func finiteClamp(_ value: Double, min minimum: Double, max maximum: Double, fallback: Double) -> Double {
        guard value.isFinite, minimum.isFinite, maximum.isFinite, fallback.isFinite, minimum <= maximum else {
            return fallback
        }

        return Swift.max(minimum, Swift.min(maximum, value))
    }
}

final class CameraParameterController {
    struct AppliedParameters {
        let record: CameraParamRecord
        let warnings: [String]
    }

    func applyParameters(to device: AVCaptureDevice, config: CaptureConfig, elapsedSeconds: Double) throws -> AppliedParameters {
        var warnings: [String] = []

        try device.lockForConfiguration()
        defer { device.unlockForConfiguration() }

        let focusLockSupported = device.isFocusModeSupported(.locked)
        if focusLockSupported {
            device.focusMode = .locked
        } else {
            warnings.append("focus_lock_unavailable")
        }

        if device.isWhiteBalanceModeSupported(.locked) {
            applyWhiteBalanceLockIfPossible(to: device, config: config, warnings: &warnings)
        } else {
            warnings.append("white_balance_lock_unavailable")
        }

        let requestedISO = config.requestedISO
        let targetISO = CameraParameterControllerHelpers.finiteClamp(
            requestedISO ?? Double(device.iso),
            min: Double(device.activeFormat.minISO),
            max: Double(device.activeFormat.maxISO),
            fallback: Double(device.iso)
        )

        let requestedExposure = config.requestedExposureDurationSeconds
        let currentExposure = CMTimeGetSeconds(device.exposureDuration)
        let targetExposure = CameraParameterControllerHelpers.finiteClamp(
            requestedExposure ?? currentExposure,
            min: CMTimeGetSeconds(device.activeFormat.minExposureDuration),
            max: CMTimeGetSeconds(device.activeFormat.maxExposureDuration),
            fallback: currentExposure
        )

        if device.isExposureModeSupported(.custom) {
            device.setExposureModeCustom(
                duration: CMTime(seconds: targetExposure, preferredTimescale: 1_000_000_000),
                iso: Float(targetISO),
                completionHandler: nil
            )
            warnings.append("custom_exposure_pending_confirmation")
        } else {
            warnings.append("custom_exposure_unavailable")
        }

        if let requestedLens = config.requestedLensPosition, focusLockSupported {
            let lensPosition = Float(CameraParameterControllerHelpers.finiteClamp(
                requestedLens,
                min: 0,
                max: 1,
                fallback: Double(device.lensPosition)
            ))
            device.setFocusModeLocked(lensPosition: lensPosition, completionHandler: nil)
            warnings.append("focus_lock_pending_confirmation")
        }

        device.videoZoomFactor = CGFloat(CameraParameterControllerHelpers.finiteClamp(
            config.zoomFactor,
            min: Double(device.minAvailableVideoZoomFactor),
            max: Double(device.maxAvailableVideoZoomFactor),
            fallback: Double(device.videoZoomFactor)
        ))

        let whiteBalance = whiteBalanceTemperatureAndTint(from: device)
        let record = CameraParamRecord.initial(
            tSeconds: elapsedSeconds,
            requestedISO: requestedISO,
            appliedISO: Double(device.iso),
            requestedExposureDurationSeconds: requestedExposure,
            appliedExposureDurationSeconds: CMTimeGetSeconds(device.exposureDuration),
            whiteBalanceTemperature: whiteBalance.temperature,
            whiteBalanceTint: whiteBalance.tint,
            lensPosition: Double(device.lensPosition),
            zoomFactor: Double(device.videoZoomFactor),
            focusMode: device.focusMode == .locked ? "locked" : "\(device.focusMode.rawValue)",
            exposureMode: device.exposureMode == .custom ? "custom" : "\(device.exposureMode.rawValue)",
            whiteBalanceMode: device.whiteBalanceMode == .locked ? "locked" : "\(device.whiteBalanceMode.rawValue)"
        )

        return AppliedParameters(record: record, warnings: warnings)
    }

    func snapshot(from device: AVCaptureDevice, elapsedSeconds: Double) -> CameraParamRecord {
        let whiteBalance = whiteBalanceTemperatureAndTint(from: device)

        return CameraParamRecord.snapshot(
            tSeconds: elapsedSeconds,
            appliedISO: Double(device.iso),
            appliedExposureDurationSeconds: CMTimeGetSeconds(device.exposureDuration),
            whiteBalanceTemperature: whiteBalance.temperature,
            whiteBalanceTint: whiteBalance.tint,
            lensPosition: Double(device.lensPosition),
            zoomFactor: Double(device.videoZoomFactor)
        )
    }

    private func applyWhiteBalanceLockIfPossible(to device: AVCaptureDevice, config: CaptureConfig, warnings: inout [String]) {
        if let temperature = config.requestedWhiteBalanceTemperature,
           let tint = config.requestedWhiteBalanceTint {
            let values = AVCaptureDevice.WhiteBalanceTemperatureAndTintValues(
                temperature: Float(temperature),
                tint: Float(tint)
            )
            let gains = normalizedWhiteBalanceGains(
                device.deviceWhiteBalanceGains(for: values),
                maxGain: device.maxWhiteBalanceGain
            )
            device.setWhiteBalanceModeLocked(with: gains, completionHandler: nil)
        } else {
            device.setWhiteBalanceModeLocked(with: device.deviceWhiteBalanceGains, completionHandler: nil)
        }
        warnings.append("white_balance_pending_confirmation")
    }

    private func normalizedWhiteBalanceGains(
        _ gains: AVCaptureDevice.WhiteBalanceGains,
        maxGain: Float
    ) -> AVCaptureDevice.WhiteBalanceGains {
        let safeMaxGain = maxGain.isFinite && maxGain >= 1 ? maxGain : 1

        func normalized(_ gain: Float) -> Float {
            guard gain.isFinite else { return 1 }
            return Swift.max(1, Swift.min(safeMaxGain, gain))
        }

        return AVCaptureDevice.WhiteBalanceGains(
            redGain: normalized(gains.redGain),
            greenGain: normalized(gains.greenGain),
            blueGain: normalized(gains.blueGain)
        )
    }

    private func whiteBalanceTemperatureAndTint(from device: AVCaptureDevice) -> (temperature: Double, tint: Double) {
        let gains = normalizedWhiteBalanceGains(device.deviceWhiteBalanceGains, maxGain: device.maxWhiteBalanceGain)
        let values = device.temperatureAndTintValues(for: gains)

        return (Double(values.temperature), Double(values.tint))
    }
}
```

- [ ] **Step 2: Implement VideoFileWriter**

Create `RigCapture/Capture/VideoFileWriter.swift` with:

```swift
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

        switch writer.status {
        case .unknown, .writing:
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

        let presentationTime = CMSampleBufferGetPresentationTimeStamp(sampleBuffer)

        if writer.status == .unknown {
            guard writer.startWriting() else {
                throw VideoFileWriterError.startWritingFailed(writer.error?.localizedDescription)
            }
            writer.startSession(atSourceTime: presentationTime)
            didStartSession = true
        }

        guard didStartSession, input.isReadyForMoreMediaData else { return }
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
```

- [ ] **Step 3: Build**

Run:

```bash
xcodebuild -project RigCapture.xcodeproj -scheme RigCapture -destination 'platform=iOS Simulator,name=iPhone 16' build
```

Expected: build succeeds.

- [ ] **Step 4: Commit camera parameter and writer components**

```bash
git add RigCapture/Capture/CameraParameterController.swift RigCapture/Capture/VideoFileWriter.swift
git commit -m "feat: add camera parameter and video writers"
```

## Task 7: MotionLogger And AudioRecorder

**Files:**
- Create: `RigCapture/Sensors/MotionLogger.swift`
- Create: `RigCapture/Capture/AudioRecorder.swift`

- [ ] **Step 1: Implement MotionLogger**

Create `RigCapture/Sensors/MotionLogger.swift` with:

```swift
import CoreMotion
import Foundation

enum MotionLoggerError: Error, Equatable {
    case alreadyStarted
    case invalidSampleRate
}

final class MotionLogger {
    private let manager = CMMotionManager()
    private let motionQueue: OperationQueue
    private let stateQueue = DispatchQueue(label: "com.rigcapture.motion-logger.state")
    private var writer: JSONLWriter?
    private var storedSampleCount = 0
    private var firstAppendError: Error?

    var isAvailable: Bool {
        manager.isDeviceMotionAvailable
    }

    var sampleCount: Int {
        stateQueue.sync { storedSampleCount }
    }

    init() {
        motionQueue = OperationQueue()
        motionQueue.name = "com.rigcapture.motion-logger.motion"
        motionQueue.maxConcurrentOperationCount = 1
    }

    func start(url: URL, sampleRateHz: Double = 200) throws {
        guard sampleRateHz.isFinite, sampleRateHz > 0 else {
            throw MotionLoggerError.invalidSampleRate
        }

        try stateQueue.sync {
            guard writer == nil else {
                throw MotionLoggerError.alreadyStarted
            }

            storedSampleCount = 0
            firstAppendError = nil
            writer = try JSONLWriter(url: url)
        }

        manager.deviceMotionUpdateInterval = 1.0 / sampleRateHz
        manager.startDeviceMotionUpdates(to: motionQueue) { [weak self] motion, _ in
            guard let self, let motion else { return }
            let record = IMURecord(
                tSeconds: motion.timestamp,
                gyro: [motion.rotationRate.x, motion.rotationRate.y, motion.rotationRate.z],
                accel: [motion.userAcceleration.x, motion.userAcceleration.y, motion.userAcceleration.z],
                gravity: [motion.gravity.x, motion.gravity.y, motion.gravity.z],
                quat: [motion.attitude.quaternion.x, motion.attitude.quaternion.y, motion.attitude.quaternion.z, motion.attitude.quaternion.w]
            )

            self.stateQueue.async {
                guard let writer = self.writer else { return }

                do {
                    try writer.append(record)
                    self.storedSampleCount += 1
                } catch {
                    if self.firstAppendError == nil {
                        self.firstAppendError = error
                    }
                }
            }
        }
    }

    func stop() throws {
        manager.stopDeviceMotionUpdates()
        motionQueue.waitUntilAllOperationsAreFinished()

        var errorToThrow: Error?
        stateQueue.sync {
            let appendError = firstAppendError

            do {
                try writer?.close()
            } catch {
                errorToThrow = error
            }

            writer = nil
            firstAppendError = nil

            if errorToThrow == nil {
                errorToThrow = appendError
            }
        }

        if let errorToThrow {
            throw errorToThrow
        }
    }
}
```

- [ ] **Step 2: Implement AudioRecorder**

Create `RigCapture/Capture/AudioRecorder.swift` with:

```swift
import AVFoundation
import Foundation

enum AudioRecorderError: Error, Equatable {
    case alreadyStarted
    case recordFailed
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
```

- [ ] **Step 3: Build**

Run:

```bash
xcodebuild -project RigCapture.xcodeproj -scheme RigCapture -destination 'platform=iOS Simulator,name=iPhone 16' build
```

Expected: build succeeds.

- [ ] **Step 4: Commit sensor and audio loggers**

```bash
git add RigCapture/Sensors/MotionLogger.swift RigCapture/Capture/AudioRecorder.swift
git commit -m "feat: record motion and audio streams"
```

## Task 8: ManualCameraController And Recording Orchestration

**Files:**
- Create: `RigCapture/Capture/ManualCameraController.swift`
- Create: `RigCapture/UI/RecordingView.swift`
- Create: `RigCapture/UI/ExportView.swift`
- Modify: `RigCapture/UI/ContentView.swift`

- [ ] **Step 1: Implement ManualCameraController**

Create `RigCapture/Capture/ManualCameraController.swift` with:

```swift
import AVFoundation
import Foundation
import QuartzCore

final class ManualCameraController: NSObject, ObservableObject {
    @Published private(set) var state: RecordingState = .idle
    @Published private(set) var frameCount = 0
    @Published private(set) var droppedFrameEstimate = 0

    private let session = AVCaptureSession()
    private let output = AVCaptureVideoDataOutput()
    private let queue = DispatchQueue(label: "RigCapture.video")
    private let metadataQueue = DispatchQueue(label: "RigCapture.metadata")
    private let sessionManager = SessionManager()
    private let parameterController = CameraParameterController()
    private let videoWriter = VideoFileWriter()
    private let motionLogger = MotionLogger()
    private let audioRecorder = AudioRecorder()
    private var frameWriter: JSONLWriter?
    private var cameraParamWriter: JSONLWriter?
    private var activeDevice: AVCaptureDevice?
    private var captureFiles: CaptureSessionFiles?
    private var startedAt: Date?
    private var lastPTSSeconds: Double?
    private var targetFrameDuration = 1.0 / 30.0
    private var cameraSnapshotTimer: Timer?
    private var internalFrameCount = 0
    private var internalDroppedFrameEstimate = 0

    @MainActor
    func start(config: CaptureConfig, selectionReason: String) async {
        state = .preparing
        do {
            guard let device = try configureSession(config: config) else {
                state = .failed(component: "video", message: "No usable camera device")
                return
            }

            activeDevice = device
            let files = try sessionManager.createSession(
                deviceLabel: "iphone_00",
                selectedFormat: config.selectedFormat,
                targetFPS: config.targetFPS,
                selectionReason: selectionReason
            )
            captureFiles = files

            frameWriter = try JSONLWriter(url: files.framesURL)
            cameraParamWriter = try JSONLWriter(url: files.cameraParamsURL)
            try videoWriter.start(url: files.videoURL, width: config.selectedFormat.width, height: config.selectedFormat.height)
            try motionLogger.start(url: files.imuURL)
            try audioRecorder.start(url: files.audioURL)

            let applied = try parameterController.applyParameters(to: device, config: config, elapsedSeconds: 0)
            try cameraParamWriter?.append(applied.record)

            var manifest = files.manifest
            manifest.warnings.append(contentsOf: applied.warnings)
            try sessionManager.writeManifest(manifest, to: files.manifestURL)

            frameCount = 0
            droppedFrameEstimate = 0
            internalFrameCount = 0
            internalDroppedFrameEstimate = 0
            lastPTSSeconds = nil
            startedAt = Date()
            targetFrameDuration = 1.0 / config.targetFPS
            session.startRunning()
            state = .recording(startedAt: startedAt ?? Date())
            startCameraSnapshotTimer()
        } catch {
            state = .failed(component: "recording", message: error.localizedDescription)
        }
    }

    @MainActor
    func stop() {
        state = .stopping
        cameraSnapshotTimer?.invalidate()
        session.stopRunning()
        try? motionLogger.stop()
        audioRecorder.stop()
        metadataQueue.sync {
            try? frameWriter?.close()
            try? cameraParamWriter?.close()
        }

        videoWriter.finish { [weak self] result in
            Task { @MainActor in
                switch result {
                case .success:
                    self?.finishManifest()
                case .failure(let error):
                    self?.state = .failed(component: "video", message: error.localizedDescription)
                }
            }
        }
    }

    private func configureSession(config: CaptureConfig) throws -> AVCaptureDevice? {
        session.beginConfiguration()
        session.sessionPreset = .inputPriority
        defer { session.commitConfiguration() }

        guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back) else {
            return nil
        }

        try device.lockForConfiguration()
        if let matchedFormat = device.formats.first(where: { format in
            let dimensions = CMVideoFormatDescriptionGetDimensions(format.formatDescription)
            return Int(dimensions.width) == config.selectedFormat.width &&
                Int(dimensions.height) == config.selectedFormat.height &&
                format.videoSupportedFrameRateRanges.contains(where: { $0.maxFrameRate >= config.targetFPS })
        }) {
            device.activeFormat = matchedFormat
            let duration = CMTime(value: 1, timescale: CMTimeScale(Int32(config.targetFPS.rounded())))
            device.activeVideoMinFrameDuration = duration
            device.activeVideoMaxFrameDuration = duration
        }
        device.unlockForConfiguration()

        let input = try AVCaptureDeviceInput(device: device)
        if session.canAddInput(input) {
            session.addInput(input)
        }

        output.alwaysDiscardsLateVideoFrames = true
        output.setSampleBufferDelegate(self, queue: queue)
        if session.canAddOutput(output) {
            session.addOutput(output)
        }

        return device
    }

    private func startCameraSnapshotTimer() {
        cameraSnapshotTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            guard let self, let activeDevice = self.activeDevice, let startedAt = self.startedAt else { return }
            let elapsed = Date().timeIntervalSince(startedAt)
            let record = self.parameterController.snapshot(from: activeDevice, elapsedSeconds: elapsed)
            try? self.cameraParamWriter?.append(record)
        }
    }

    private func finishManifest() {
        guard var files = captureFiles, let startedAt else { return }
        files.manifest.status = "completed"
        files.manifest.endedAtWallTime = ISO8601DateFormatter().string(from: Date())
        let duration = Date().timeIntervalSince(startedAt)
        files.manifest.recordingStats = RecordingStats(
            durationSeconds: duration,
            frameCount: frameCount,
            droppedFrameEstimate: droppedFrameEstimate,
            imuSampleCount: motionLogger.sampleCount
        )
        try? sessionManager.writeManifest(files.manifest, to: files.manifestURL)
        state = .completed(sessionURL: files.directoryURL)
    }
}

extension ManualCameraController: AVCaptureVideoDataOutputSampleBufferDelegate {
    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        let pts = CMSampleBufferGetPresentationTimeStamp(sampleBuffer)
        let ptsSeconds = CMTimeGetSeconds(pts)
        let duration = CMSampleBufferGetDuration(sampleBuffer)
        let durationSeconds = duration.isValid ? CMTimeGetSeconds(duration) : 0

        metadataQueue.async { [weak self] in
            guard let self else { return }
            let frameID = self.internalFrameCount
            self.internalFrameCount += 1

            if let last = self.lastPTSSeconds {
                let interval = ptsSeconds - last
                if interval > self.targetFrameDuration * 1.5 {
                    self.internalDroppedFrameEstimate += max(1, Int(round(interval / self.targetFrameDuration)) - 1)
                }
            }
            self.lastPTSSeconds = ptsSeconds

            let record = FrameRecord(
                frameID: frameID,
                ptsSeconds: ptsSeconds,
                hostTimeSeconds: CACurrentMediaTime(),
                durationSeconds: durationSeconds
            )
            try? self.frameWriter?.append(record)

            let publishedFrameCount = self.internalFrameCount
            let publishedDroppedEstimate = self.internalDroppedFrameEstimate
            DispatchQueue.main.async {
                self.frameCount = publishedFrameCount
                self.droppedFrameEstimate = publishedDroppedEstimate
            }
        }

        do {
            try videoWriter.append(sampleBuffer: sampleBuffer)
        } catch {
            DispatchQueue.main.async { [weak self] in
                self?.state = .failed(component: "video", message: error.localizedDescription)
            }
        }
    }
}
```

- [ ] **Step 2: Add RecordingView**

Create `RigCapture/UI/RecordingView.swift` with:

```swift
import SwiftUI

struct RecordingView: View {
    let state: RecordingState
    let frameCount: Int
    let droppedFrameEstimate: Int

    var body: some View {
        Section("Recording") {
            LabeledContent("Frames", value: "\(frameCount)")
            LabeledContent("Dropped estimate", value: "\(droppedFrameEstimate)")
            switch state {
            case .idle:
                LabeledContent("State", value: "Idle")
            case .preparing:
                LabeledContent("State", value: "Preparing")
            case .recording:
                LabeledContent("State", value: "Recording")
            case .stopping:
                LabeledContent("State", value: "Stopping")
            case .completed:
                LabeledContent("State", value: "Completed")
            case .failed(let component, let message):
                LabeledContent("Failed", value: "\(component): \(message)")
            }
        }
    }
}
```

Create `RigCapture/UI/ExportView.swift` with:

```swift
import SwiftUI

struct ExportView: View {
    let state: RecordingState

    var body: some View {
        Section("Export") {
            if case .completed(let sessionURL) = state {
                ShareLink(item: ExportableSession(url: sessionURL)) {
                    Label("Export Session", systemImage: "square.and.arrow.up")
                }
            } else {
                Text("Complete a recording to export the session.")
                    .foregroundStyle(.secondary)
            }
        }
    }
}
```

- [ ] **Step 3: Wire ContentView recording controls**

Replace `RigCapture/UI/ContentView.swift` with:

```swift
import SwiftUI

struct ContentView: View {
    @StateObject private var camera = ManualCameraController()
    @State private var capabilities: DeviceCapabilities?
    @State private var selection: CaptureFormatSelection?
    @State private var freeDiskBytes: Int64 = 0

    private let scanner = DeviceCapabilityScanner()
    private let selector = CaptureFormatSelector()
    private let disk = DiskSpaceMonitor()

    var body: some View {
        NavigationStack {
            List {
                DeviceStatusView(capabilities: capabilities, selection: selection, freeDiskBytes: freeDiskBytes)
                CaptureConfigView()
                RecordingView(state: camera.state, frameCount: camera.frameCount, droppedFrameEstimate: camera.droppedFrameEstimate)
                ExportView(state: camera.state)
            }
            .navigationTitle("RigCapture")
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button("Scan") { scan() }
                    Button(recordButtonTitle) { toggleRecording() }
                        .disabled(selection == nil && !isRecording)
                }
            }
            .onAppear { scan() }
        }
    }

    private var isRecording: Bool {
        if case .recording = camera.state { return true }
        return false
    }

    private var recordButtonTitle: String {
        isRecording ? "Stop" : "Record"
    }

    private func scan() {
        let capabilities = scanner.scan()
        self.capabilities = capabilities
        self.selection = selector.selectBestFormat(from: capabilities.formats)
        self.freeDiskBytes = disk.freeBytes()
    }

    private func toggleRecording() {
        if isRecording {
            camera.stop()
            return
        }
        guard let selection else { return }
        let config = CaptureConfig(
            selectedFormat: selection.format,
            targetFPS: selection.targetFPS,
            requestedISO: nil,
            requestedExposureDurationSeconds: 1.0 / max(selection.targetFPS * 2.0, 1),
            requestedWhiteBalanceTemperature: nil,
            requestedWhiteBalanceTint: nil,
            requestedLensPosition: nil,
            zoomFactor: 1.0
        )
        Task {
            await camera.start(config: config, selectionReason: selection.reason)
        }
    }
}

#Preview {
    ContentView()
}
```

- [ ] **Step 4: Build**

Run:

```bash
xcodebuild -project RigCapture.xcodeproj -scheme RigCapture -destination 'platform=iOS Simulator,name=iPhone 16' build
```

Expected: build succeeds.

- [ ] **Step 5: Commit recording orchestration**

```bash
git add RigCapture/Capture/ManualCameraController.swift RigCapture/UI/RecordingView.swift RigCapture/UI/ExportView.swift RigCapture/UI/ContentView.swift
git commit -m "feat: orchestrate single-device recording"
```

## Task 9: Mac Session Checker

**Files:**
- Create: `postprocess/check_session.py`
- Create: `postprocess/tests/test_check_session.py`

- [ ] **Step 1: Write Python checker tests**

Create `postprocess/tests/test_check_session.py` with:

```python
import json
from pathlib import Path

from postprocess.check_session import check_session


def write_jsonl(path: Path, rows: list[dict]) -> None:
    path.write_text("\n".join(json.dumps(row) for row in rows) + "\n", encoding="utf-8")


def test_check_session_passes_complete_fixture(tmp_path: Path) -> None:
    (tmp_path / "session.json").write_text(json.dumps({"schema_version": 1}), encoding="utf-8")
    (tmp_path / "device_capabilities.json").write_text(json.dumps({"formats": []}), encoding="utf-8")
    (tmp_path / "video.mp4").write_bytes(b"video")
    (tmp_path / "audio.m4a").write_bytes(b"audio")
    write_jsonl(
        tmp_path / "frames.jsonl",
        [
            {"frame_id": 0, "pts_seconds": 0.0},
            {"frame_id": 1, "pts_seconds": 0.008333},
            {"frame_id": 2, "pts_seconds": 0.016666},
        ],
    )
    write_jsonl(
        tmp_path / "imu.jsonl",
        [
            {"t_seconds": 10.0},
            {"t_seconds": 10.005},
            {"t_seconds": 10.010},
        ],
    )
    write_jsonl(
        tmp_path / "camera_params.jsonl",
        [
            {"kind": "initial", "t_seconds": 0.0},
            {"kind": "snapshot", "t_seconds": 1.0},
        ],
    )

    report = check_session(tmp_path)

    assert report["overall_status"] == "pass"
    assert report["frames"]["line_count"] == 3
    assert report["imu"]["line_count"] == 3
    assert report["camera_params"]["snapshot_count"] == 1
```

- [ ] **Step 2: Run tests and verify failure**

Run:

```bash
python3 -m pytest postprocess/tests/test_check_session.py
```

Expected: import fails because `postprocess/check_session.py` does not exist.

- [ ] **Step 3: Implement check_session.py**

Create `postprocess/check_session.py` with:

```python
#!/usr/bin/env python3
from __future__ import annotations

import json
import statistics
import sys
from pathlib import Path
from typing import Any


REQUIRED_FILES = [
    "session.json",
    "device_capabilities.json",
    "video.mp4",
    "audio.m4a",
    "frames.jsonl",
    "imu.jsonl",
    "camera_params.jsonl",
]


def read_jsonl(path: Path) -> list[dict[str, Any]]:
    rows: list[dict[str, Any]] = []
    if not path.exists():
        return rows
    for line_number, line in enumerate(path.read_text(encoding="utf-8").splitlines(), start=1):
        if not line.strip():
            continue
        try:
            rows.append(json.loads(line))
        except json.JSONDecodeError as exc:
            raise ValueError(f"{path}:{line_number}: invalid JSONL: {exc}") from exc
    return rows


def interval_stats(values: list[float]) -> dict[str, float | int | None]:
    if len(values) < 2:
        return {"count": len(values), "mean": None, "min": None, "max": None}
    intervals = [b - a for a, b in zip(values, values[1:])]
    return {
        "count": len(values),
        "mean": statistics.fmean(intervals),
        "min": min(intervals),
        "max": max(intervals),
    }


def check_session(session_dir: Path) -> dict[str, Any]:
    missing = [name for name in REQUIRED_FILES if not (session_dir / name).exists()]
    frames = read_jsonl(session_dir / "frames.jsonl")
    imu = read_jsonl(session_dir / "imu.jsonl")
    camera_params = read_jsonl(session_dir / "camera_params.jsonl")

    frame_ids = [int(row["frame_id"]) for row in frames if "frame_id" in row]
    expected_ids = list(range(frame_ids[0], frame_ids[0] + len(frame_ids))) if frame_ids else []
    frame_ids_continuous = frame_ids == expected_ids
    frame_times = [float(row["pts_seconds"]) for row in frames if "pts_seconds" in row]
    imu_times = [float(row["t_seconds"]) for row in imu if "t_seconds" in row]
    snapshot_count = sum(1 for row in camera_params if row.get("kind") == "snapshot")
    initial_count = sum(1 for row in camera_params if row.get("kind") == "initial")

    frame_stats = interval_stats(frame_times)
    imu_stats = interval_stats(imu_times)

    status = "pass"
    warnings: list[str] = []
    if missing:
        status = "fail"
    if frames and not frame_ids_continuous:
        status = "fail"
        warnings.append("frame_ids_not_continuous")
    if initial_count != 1:
        status = "fail"
        warnings.append("camera_params_initial_count_not_one")
    if snapshot_count == 0:
        status = "warn" if status == "pass" else status
        warnings.append("camera_params_has_no_snapshots")

    report: dict[str, Any] = {
        "overall_status": status,
        "missing_files": missing,
        "warnings": warnings,
        "frames": {
            "line_count": len(frames),
            "frame_ids_continuous": frame_ids_continuous,
            "intervals": frame_stats,
        },
        "imu": {
            "line_count": len(imu),
            "intervals": imu_stats,
        },
        "camera_params": {
            "line_count": len(camera_params),
            "initial_count": initial_count,
            "snapshot_count": snapshot_count,
        },
        "media": {
            "video_bytes": (session_dir / "video.mp4").stat().st_size if (session_dir / "video.mp4").exists() else 0,
            "audio_bytes": (session_dir / "audio.m4a").stat().st_size if (session_dir / "audio.m4a").exists() else 0,
        },
    }
    (session_dir / "session_health_report.json").write_text(json.dumps(report, indent=2, sort_keys=True), encoding="utf-8")
    return report


def main(argv: list[str]) -> int:
    if len(argv) != 2:
        print("Usage: check_session.py <session_dir>", file=sys.stderr)
        return 2
    report = check_session(Path(argv[1]))
    print(json.dumps(report, indent=2, sort_keys=True))
    return 0 if report["overall_status"] in {"pass", "warn"} else 1


if __name__ == "__main__":
    raise SystemExit(main(sys.argv))
```

- [ ] **Step 4: Run Python tests**

Run:

```bash
python3 -m pytest postprocess/tests/test_check_session.py
```

Expected: tests pass.

- [ ] **Step 5: Run checker on a generated fixture**

Run:

```bash
python3 postprocess/check_session.py "$(python3 - <<'PY'
import json, tempfile
from pathlib import Path
d = Path(tempfile.mkdtemp())
(d / "session.json").write_text(json.dumps({"schema_version": 1}))
(d / "device_capabilities.json").write_text(json.dumps({"formats": []}))
(d / "video.mp4").write_bytes(b"video")
(d / "audio.m4a").write_bytes(b"audio")
(d / "frames.jsonl").write_text('{"frame_id":0,"pts_seconds":0.0}\\n{"frame_id":1,"pts_seconds":0.008333}\\n')
(d / "imu.jsonl").write_text('{"t_seconds":10.0}\\n{"t_seconds":10.005}\\n')
(d / "camera_params.jsonl").write_text('{"kind":"initial","t_seconds":0.0}\\n{"kind":"snapshot","t_seconds":1.0}\\n')
print(d)
PY
)"
```

Expected: output JSON includes `"overall_status": "pass"`.

- [ ] **Step 6: Commit checker**

```bash
git add postprocess/check_session.py postprocess/tests/test_check_session.py
git commit -m "feat: add session health checker"
```

## Task 10: Real-Device Build And v0.1 Acceptance

**Files:**
- Modify only if required by signing: `project.yml`
- Use generated: `RigCapture.xcodeproj`

- [ ] **Step 1: Open project in Xcode**

Run:

```bash
open RigCapture.xcodeproj
```

Expected: Xcode opens the project.

- [ ] **Step 2: Configure signing**

In Xcode:

```text
Target: RigCapture
Signing & Capabilities:
  Team: select the available Apple Developer team
  Bundle Identifier: use a unique identifier if com.rigcapture.app is unavailable
```

Expected: Xcode shows signing as valid for a connected iPhone.

- [ ] **Step 3: Run on a real iPhone**

In Xcode:

```text
Select a connected iPhone as the run destination.
Press Run.
Accept camera, microphone, and motion permission prompts.
```

Expected: app launches and Device section shows nonzero formats on the real iPhone.

- [ ] **Step 4: Complete 30-second session test**

In the app:

```text
Tap Scan.
Confirm a recommended format appears.
Tap Record.
Record for 30 seconds.
Tap Stop.
Export the completed session.
```

Expected exported session contains:

```text
session.json
device_capabilities.json
video.mp4
audio.m4a
frames.jsonl
imu.jsonl
camera_params.jsonl
```

- [ ] **Step 5: Run the checker on exported session**

Run:

```bash
SESSION_DIR="$(osascript -e 'POSIX path of (choose folder with prompt "Select exported RigCapture session folder")')"
python3 postprocess/check_session.py "$SESSION_DIR"
```

Expected: `session_health_report.json` is created and `overall_status` is `pass` or `warn`. A `warn` is acceptable only when the warning matches a known device limitation recorded in `session.json`.

- [ ] **Step 6: Complete high-fps baseline when supported**

On a device that supports 1080p120:

```text
Tap Scan.
Confirm 1080p120 or another 120fps format is selected.
Record for 60 seconds.
Export the session.
Run check_session.py.
```

Expected:

```text
frames.jsonl line count is close to 7200
frame interval mean is close to 0.008333 seconds
imu.jsonl is present and monotonic
audio.m4a exists and has nonzero bytes
camera_params.jsonl has one initial record and many snapshots
```

- [ ] **Step 7: Generate real-device validation notes**

Run:

```bash
export SESSION_DIR="$(osascript -e 'POSIX path of (choose folder with prompt "Select exported RigCapture session folder for validation notes")')"
python3 - <<'PY'
import json
import os
from pathlib import Path

session_dir = Path(os.environ["SESSION_DIR"])
manifest = json.loads((session_dir / "session.json").read_text(encoding="utf-8"))
report = json.loads((session_dir / "session_health_report.json").read_text(encoding="utf-8"))
selected = manifest.get("selected_format", {})
stats = manifest.get("recording_stats", {})
frames = report.get("frames", {})
imu = report.get("imu", {})
camera_params = report.get("camera_params", {})
intervals = frames.get("intervals", {})
lines = [
    "# RigCapture v0.1 Validation",
    "",
    "## Device",
    "",
    f"- Session path: `{session_dir}`",
    f"- Device label: {manifest.get('device_label', 'unknown')}",
    f"- Selected format: {selected.get('width', 'unknown')}x{selected.get('height', 'unknown')} @ {selected.get('target_fps', 'unknown')}fps",
    f"- Selection reason: {selected.get('selection_reason', 'unknown')}",
    "",
    "## Session Health",
    "",
    f"- Checker status: {report.get('overall_status', 'unknown')}",
    f"- Manifest status: {manifest.get('status', 'unknown')}",
    f"- Duration seconds: {stats.get('duration_seconds', 'unknown')}",
    f"- Frame count: {frames.get('line_count', 'unknown')}",
    f"- Mean frame interval: {intervals.get('mean', 'unknown')}",
    f"- IMU sample count: {imu.get('line_count', 'unknown')}",
    f"- Camera parameter snapshots: {camera_params.get('snapshot_count', 'unknown')}",
    f"- Warnings: {report.get('warnings', [])}",
    "",
    "## Capture Quality Observations",
    "",
    "- Brightness stability: not measured by automatic checker",
    "- Focus stability: not measured by automatic checker",
    "- White-balance stability: not measured by automatic checker",
]
Path("docs/superpowers/specs/2026-06-04-rigcapture-v0.1-validation.md").write_text("\n".join(lines) + "\n", encoding="utf-8")
PY
```

Expected: `docs/superpowers/specs/2026-06-04-rigcapture-v0.1-validation.md` is created with session values from the exported files.

- [ ] **Step 8: Commit real-device validation notes**

Run:

```bash
git add docs/superpowers/specs/2026-06-04-rigcapture-v0.1-validation.md
git commit -m "test: record rigcapture v0.1 device validation"
```

## Self-Review Checklist

- Spec coverage:
  - Device capability scan: Tasks 4 and 5.
  - Format recommendation: Task 4.
  - Video output and frame timestamps: Tasks 6 and 8.
  - IMU logging: Task 7.
  - Audio recording: Task 7.
  - Camera parameter records: Tasks 2, 6, and 8.
  - Session manifest and JSONL files: Tasks 2 and 3.
  - UI status and export: Tasks 5 and 8.
  - Mac checker: Task 9.
  - Real-device acceptance: Task 10.
- Red-flag scan: this plan must not contain incomplete implementation instructions.
- Type consistency:
  - `CaptureFormatOption`, `CaptureConfig`, `SessionManifest`, `FrameRecord`, `IMURecord`, `CameraParamRecord`, and `RecordingStats` names are consistent across tests and implementation tasks.
  - `frames.jsonl`, `imu.jsonl`, `camera_params.jsonl`, `session.json`, `device_capabilities.json`, `video.mp4`, and `audio.m4a` names match the spec.
