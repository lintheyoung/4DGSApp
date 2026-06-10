# Hybrid Dashboard UI Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace the current long-list RigCapture home screen with the approved B1 hybrid dashboard while preserving all existing capture, sync, manual-control, telemetry, and export behavior.

**Architecture:** Add a small presentation layer for dashboard summaries and sync-first primary-button policy, then introduce focused SwiftUI dashboard components that receive state and closures from `ContentView`. Keep `ManualCameraController`, PeerClock scheduling, capture settings, writer startup, file outputs, and export paths unchanged.

**Tech Stack:** Swift 5, SwiftUI, AVFoundation preview, XCTest, XcodeGen-managed iOS project.

---

## File Structure

Create:

- `RigCapture/Models/CaptureDashboardPresentation.swift`
  - Pure formatting and primary-action policy for the dashboard.
  - No SwiftUI and no capture side effects.

- `RigCapture/UI/DashboardStatusCard.swift`
  - Reusable compact card for Camera, Sync, Recording, and Manual summaries.

- `RigCapture/UI/CaptureDashboardView.swift`
  - Main B1 dashboard layout: header, preview, four cards, primary button, export/diagnostic entry points.

- `RigCapture/UI/DashboardSheets.swift`
  - Sheet wrappers that reuse existing content views and controls.

- `RigCaptureTests/CaptureDashboardPresentationTests.swift`
  - Unit tests for summaries and sync-first primary-button selection.

Modify:

- `RigCapture/UI/ContentView.swift`
  - Replace the main `List` with `CaptureDashboardView`.
  - Add sheet routing.
  - Add sync-first primary action.
  - Keep existing capture and sync methods as the source of truth.

- `RigCapture/UI/CaptureConfigView.swift`
  - Keep existing view available for the Camera sheet.

- `RigCapture/UI/RecordingView.swift`
  - Keep existing view available for the Recording sheet.

- `RigCapture/UI/SynchronizedRecordingView.swift`
  - Keep existing view available for the Sync sheet.

- `RigCapture.xcodeproj`
  - Regenerate with `xcodegen generate` after adding Swift files.

Do not modify:

- `RigCapture/Capture/ManualCameraController.swift`
- `RigCapture/Sync/*`
- `RigCapture/Storage/*`
- output schemas or postprocess tools

---

### Task 1: Add Dashboard Presentation Tests

**Files:**

- Create: `RigCaptureTests/CaptureDashboardPresentationTests.swift`
- Create later in Task 2: `RigCapture/Models/CaptureDashboardPresentation.swift`

- [ ] **Step 1: Write failing tests for dashboard summaries and primary action**

Create `RigCaptureTests/CaptureDashboardPresentationTests.swift`:

```swift
import XCTest
@testable import RigCapture

final class CaptureDashboardPresentationTests: XCTestCase {
    func testCameraSummaryUsesSelectedFormat() {
        let selection = CaptureFormatSelection(
            format: CaptureFormatOption(
                cameraPosition: "back",
                lens: "wide",
                width: 1920,
                height: 1080,
                minFPS: 1,
                maxFPS: 120,
                supportsCustomExposure: true,
                supportsWhiteBalanceLock: true,
                supportsFocusLock: true
            ),
            targetFPS: 120,
            reason: "best_available_120fps_format"
        )

        let summary = CaptureDashboardCameraSummary(selection: selection)

        XCTAssertEqual(summary.title, "Camera")
        XCTAssertEqual(summary.primaryText, "Back Wide")
        XCTAssertEqual(summary.secondaryText, "1920x1080 · 120 fps")
        XCTAssertEqual(summary.symbolName, "camera.fill")
    }

    func testCameraSummaryShowsMissingFormat() {
        let summary = CaptureDashboardCameraSummary(selection: nil)

        XCTAssertEqual(summary.primaryText, "No format")
        XCTAssertEqual(summary.secondaryText, "Scan device")
        XCTAssertEqual(summary.symbolName, "camera.fill")
    }

    func testManualSummaryFormatsRequestedSettings() {
        let summary = CaptureDashboardManualSummary(
            exposurePreset: .oneThreeTwentieth,
            usesManualISO: true,
            manualISO: 100,
            usesManualWhiteBalance: true,
            manualWhiteBalanceTemperature: 5200,
            manualWhiteBalanceTint: 0,
            usesManualFocus: true,
            manualLensPosition: 0.8,
            manualZoomFactor: 1.25
        )

        XCTAssertEqual(summary.primaryText, "1/320 s · ISO 100")
        XCTAssertEqual(summary.secondaryText, "WB 5200K · Focus 0.80 · 1.25x")
        XCTAssertEqual(summary.symbolName, "slider.horizontal.3")
    }

    func testManualSummaryFormatsAutoAndLockedSettings() {
        let summary = CaptureDashboardManualSummary(
            exposurePreset: .auto,
            usesManualISO: false,
            manualISO: 100,
            usesManualWhiteBalance: false,
            manualWhiteBalanceTemperature: 5200,
            manualWhiteBalanceTint: 0,
            usesManualFocus: false,
            manualLensPosition: 1,
            manualZoomFactor: 1
        )

        XCTAssertEqual(summary.primaryText, "Auto shutter · Auto ISO")
        XCTAssertEqual(summary.secondaryText, "WB lock · Focus lock · 1.00x")
    }

    func testRecordingSummaryShowsCompletedExportAvailability() {
        let summary = CaptureDashboardRecordingSummary(
            state: .completed(sessionURL: URL(fileURLWithPath: "/tmp/session")),
            frameCount: 1198,
            droppedFrameEstimate: 1
        )

        XCTAssertEqual(summary.primaryText, "Completed")
        XCTAssertEqual(summary.secondaryText, "1198 frames · 1 dropped")
        XCTAssertTrue(summary.canExport)
        XCTAssertEqual(summary.symbolName, "checkmark.circle.fill")
    }

    func testRecordingSummaryShowsFailureDetails() {
        let summary = CaptureDashboardRecordingSummary(
            state: .failed(component: "video", message: "writer failed"),
            frameCount: 10,
            droppedFrameEstimate: 0
        )

        XCTAssertEqual(summary.primaryText, "Failed: video")
        XCTAssertEqual(summary.secondaryText, "writer failed")
        XCTAssertFalse(summary.canExport)
        XCTAssertEqual(summary.symbolName, "exclamationmark.triangle.fill")
    }

    func testSyncSummaryShowsCountdownWhenArmed() {
        let schedule = SynchronizedRecordingSchedule(
            scheduledStartPeerClockNs: 110_000_000_000,
            scheduledStopPeerClockNs: 120_000_000_000,
            slotID: 11,
            durationSeconds: 10,
            minimumLeadSeconds: 5,
            slotIntervalSeconds: 10
        )
        let presentation = SynchronizedRecordingPresentation(
            snapshot: SyncClockSnapshot(
                source: "peerclock",
                status: .synced,
                localPeerID: "local",
                coordinatorPeerID: "coord",
                isCoordinator: false,
                offsetMs: 0.5,
                rttMs: 6.25,
                confidence: 0.75,
                capturedAtPeerClockNs: 105_500_000_000,
                peerCount: 1
            ),
            schedule: schedule,
            nowNs: 105_500_000_000
        )

        let summary = CaptureDashboardSyncSummary(presentation: presentation)

        XCTAssertEqual(summary.primaryText, "Synced · 1 peer")
        XCTAssertEqual(summary.secondaryText, "Countdown 4.50 s · RTT 6.25 ms")
        XCTAssertEqual(summary.symbolName, "timer")
    }

    func testPrimaryActionPrefersSynchronizedRecordingWhenAvailable() {
        let action = CaptureDashboardPrimaryActionPresentation(
            recordingControl: RecordingControlPresentation(
                state: .idle,
                canStartRecording: true
            ),
            syncCanArm: true
        )

        XCTAssertEqual(action.mode, .armSynchronizedRecording)
        XCTAssertEqual(action.title, "Start Sync Recording")
        XCTAssertEqual(action.systemImage, "timer")
        XCTAssertTrue(action.isEnabled)
    }

    func testPrimaryActionFallsBackToLocalRecordingWhenSyncUnavailable() {
        let action = CaptureDashboardPrimaryActionPresentation(
            recordingControl: RecordingControlPresentation(
                state: .idle,
                canStartRecording: true
            ),
            syncCanArm: false
        )

        XCTAssertEqual(action.mode, .startLocalRecording)
        XCTAssertEqual(action.title, "Start Recording")
        XCTAssertEqual(action.systemImage, "record.circle")
        XCTAssertTrue(action.isEnabled)
    }

    func testPrimaryActionKeepsStopRecordingPriority() {
        let action = CaptureDashboardPrimaryActionPresentation(
            recordingControl: RecordingControlPresentation(
                state: .recording(startedAt: Date(timeIntervalSince1970: 0)),
                canStartRecording: false
            ),
            syncCanArm: true
        )

        XCTAssertEqual(action.mode, .stopRecording)
        XCTAssertEqual(action.title, "Stop Recording")
        XCTAssertEqual(action.systemImage, "stop.circle")
        XCTAssertTrue(action.isEnabled)
    }

    func testPrimaryActionRemainsDisabledWhenReadinessFails() {
        let action = CaptureDashboardPrimaryActionPresentation(
            recordingControl: RecordingControlPresentation(
                state: .idle,
                canStartRecording: false
            ),
            syncCanArm: true
        )

        XCTAssertEqual(action.mode, .disabled)
        XCTAssertEqual(action.title, "Start Recording")
        XCTAssertFalse(action.isEnabled)
    }
}
```

- [ ] **Step 2: Run the new test to verify it fails**

Run:

```bash
xcodegen generate
xcodebuild test -project RigCapture.xcodeproj -scheme RigCapture -destination 'platform=iOS Simulator,id=698953CB-E83F-4BBC-ABAF-16CF971E8E08' -only-testing:RigCaptureTests/CaptureDashboardPresentationTests
```

Expected:

- Build fails because `CaptureDashboardCameraSummary`, `CaptureDashboardManualSummary`, `CaptureDashboardRecordingSummary`, `CaptureDashboardSyncSummary`, and `CaptureDashboardPrimaryActionPresentation` do not exist yet.

- [ ] **Step 3: Commit the failing test only if using a strict red-green commit style**

For this repository, keep the failing test uncommitted until Task 2 makes it pass. Do not commit a failing build to the shared branch.

---

### Task 2: Implement Dashboard Presentation Models

**Files:**

- Create: `RigCapture/Models/CaptureDashboardPresentation.swift`
- Test: `RigCaptureTests/CaptureDashboardPresentationTests.swift`

- [ ] **Step 1: Add pure presentation structs**

Create `RigCapture/Models/CaptureDashboardPresentation.swift`:

```swift
import Foundation

struct CaptureDashboardCameraSummary: Equatable {
    let title = "Camera"
    let primaryText: String
    let secondaryText: String
    let symbolName = "camera.fill"

    init(selection: CaptureFormatSelection?) {
        guard let selection else {
            primaryText = "No format"
            secondaryText = "Scan device"
            return
        }

        let format = selection.format
        primaryText = "\(Self.capitalized(format.cameraPosition)) \(Self.capitalized(format.lens))"
        secondaryText = "\(format.width)x\(format.height) · \(Self.formattedFPS(selection.targetFPS)) fps"
    }

    private static func formattedFPS(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(0...1)))
    }

    private static func capitalized(_ value: String) -> String {
        value
            .replacingOccurrences(of: "_", with: " ")
            .split(separator: " ")
            .map { $0.prefix(1).uppercased() + $0.dropFirst() }
            .joined(separator: " ")
    }
}

struct CaptureDashboardManualSummary: Equatable {
    let title = "Manual"
    let primaryText: String
    let secondaryText: String
    let symbolName = "slider.horizontal.3"

    init(
        exposurePreset: ExposurePreset,
        usesManualISO: Bool,
        manualISO: Double,
        usesManualWhiteBalance: Bool,
        manualWhiteBalanceTemperature: Double,
        manualWhiteBalanceTint: Double,
        usesManualFocus: Bool,
        manualLensPosition: Double,
        manualZoomFactor: Double
    ) {
        let shutterText = exposurePreset == .auto ? "Auto shutter" : exposurePreset.title
        let isoText = usesManualISO ? "ISO \(manualISO.formatted(.number.precision(.fractionLength(0))))" : "Auto ISO"
        let whiteBalanceText = usesManualWhiteBalance
            ? "WB \(manualWhiteBalanceTemperature.formatted(.number.precision(.fractionLength(0))))K"
            : "WB lock"
        let focusText = usesManualFocus
            ? "Focus \(manualLensPosition.formatted(.number.precision(.fractionLength(2))))"
            : "Focus lock"
        let zoomText = "\(manualZoomFactor.formatted(.number.precision(.fractionLength(2))))x"

        primaryText = "\(shutterText) · \(isoText)"
        secondaryText = "\(whiteBalanceText) · \(focusText) · \(zoomText)"
    }
}

struct CaptureDashboardRecordingSummary: Equatable {
    let title = "Recording"
    let primaryText: String
    let secondaryText: String
    let symbolName: String
    let canExport: Bool

    init(state: RecordingState, frameCount: Int, droppedFrameEstimate: Int) {
        canExport = {
            if case .completed = state {
                return true
            }
            return false
        }()

        switch state {
        case .idle:
            primaryText = "Idle"
            symbolName = "record.circle"
        case .preparing:
            primaryText = "Preparing"
            symbolName = "hourglass"
        case .recording:
            primaryText = "Recording"
            symbolName = "record.circle.fill"
        case .stopping:
            primaryText = "Stopping"
            symbolName = "hourglass"
        case .completed:
            primaryText = "Completed"
            symbolName = "checkmark.circle.fill"
        case .failed(let component, let message):
            primaryText = "Failed: \(component)"
            secondaryText = message
            symbolName = "exclamationmark.triangle.fill"
            return
        }

        secondaryText = "\(frameCount) frames · \(droppedFrameEstimate) dropped"
    }
}

struct CaptureDashboardSyncSummary: Equatable {
    let title = "Sync"
    let primaryText: String
    let secondaryText: String
    let symbolName: String

    init(presentation: SynchronizedRecordingPresentation) {
        primaryText = "\(presentation.statusText) · \(presentation.peerCountText) peer"

        if presentation.slotText != "--" {
            secondaryText = "Countdown \(presentation.countdownText) · RTT \(presentation.rttText)"
            symbolName = "timer"
        } else {
            secondaryText = "RTT \(presentation.rttText) · \(presentation.confidenceText)"
            symbolName = presentation.canArm ? "point.3.connected.trianglepath.dotted" : "antenna.radiowaves.left.and.right"
        }
    }
}

enum CaptureDashboardPrimaryActionMode: Equatable {
    case armSynchronizedRecording
    case startLocalRecording
    case stopRecording
    case disabled
}

struct CaptureDashboardPrimaryActionPresentation: Equatable {
    let title: String
    let systemImage: String
    let isEnabled: Bool
    let mode: CaptureDashboardPrimaryActionMode

    init(recordingControl: RecordingControlPresentation, syncCanArm: Bool) {
        if recordingControl.title == "Stop Recording" {
            title = recordingControl.title
            systemImage = recordingControl.systemImage
            isEnabled = recordingControl.isEnabled
            mode = .stopRecording
            return
        }

        guard recordingControl.isEnabled else {
            title = recordingControl.title
            systemImage = recordingControl.systemImage
            isEnabled = false
            mode = .disabled
            return
        }

        if syncCanArm {
            title = "Start Sync Recording"
            systemImage = "timer"
            isEnabled = true
            mode = .armSynchronizedRecording
        } else {
            title = recordingControl.title
            systemImage = recordingControl.systemImage
            isEnabled = true
            mode = .startLocalRecording
        }
    }
}
```

- [ ] **Step 2: Regenerate the Xcode project**

Run:

```bash
xcodegen generate
```

Expected:

- `RigCapture.xcodeproj` updates to include `CaptureDashboardPresentation.swift` and `CaptureDashboardPresentationTests.swift`.

- [ ] **Step 3: Run dashboard presentation tests**

Run:

```bash
xcodebuild test -project RigCapture.xcodeproj -scheme RigCapture -destination 'platform=iOS Simulator,id=698953CB-E83F-4BBC-ABAF-16CF971E8E08' -only-testing:RigCaptureTests/CaptureDashboardPresentationTests
```

Expected:

- `CaptureDashboardPresentationTests` passes.

- [ ] **Step 4: Run existing presentation tests**

Run:

```bash
xcodebuild test -project RigCapture.xcodeproj -scheme RigCapture -destination 'platform=iOS Simulator,id=698953CB-E83F-4BBC-ABAF-16CF971E8E08' -only-testing:RigCaptureTests/RecordingControlPresentationTests -only-testing:RigCaptureTests/SynchronizedRecordingPresentationTests -only-testing:RigCaptureTests/CameraTelemetryPresentationTests
```

Expected:

- Existing presentation tests pass.

- [ ] **Step 5: Commit presentation layer**

Run:

```bash
git add RigCapture/Models/CaptureDashboardPresentation.swift RigCaptureTests/CaptureDashboardPresentationTests.swift RigCapture.xcodeproj
git commit -m "feat: add dashboard presentation models"
```

---

### Task 3: Build Reusable Dashboard UI Components

**Files:**

- Create: `RigCapture/UI/DashboardStatusCard.swift`
- Create: `RigCapture/UI/CaptureDashboardView.swift`
- Modify: `RigCapture.xcodeproj`

- [ ] **Step 1: Create `DashboardStatusCard`**

Create `RigCapture/UI/DashboardStatusCard.swift`:

```swift
import SwiftUI

struct DashboardStatusCard: View {
    let title: String
    let primaryText: String
    let secondaryText: String
    let symbolName: String
    let tint: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Image(systemName: symbolName)
                        .font(.headline)
                        .foregroundStyle(tint)
                    Text(title)
                        .font(.caption)
                        .fontWeight(.semibold)
                        .foregroundStyle(.secondary)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }

                Text(primaryText)
                    .font(.subheadline)
                    .fontWeight(.semibold)
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)

                Text(secondaryText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .minimumScaleFactor(0.75)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

#Preview {
    HStack {
        DashboardStatusCard(
            title: "Camera",
            primaryText: "Back Wide",
            secondaryText: "1920x1080 · 120 fps",
            symbolName: "camera.fill",
            tint: .blue,
            action: {}
        )
        DashboardStatusCard(
            title: "Recording",
            primaryText: "Ready",
            secondaryText: "0 frames · 0 dropped",
            symbolName: "record.circle",
            tint: .red,
            action: {}
        )
    }
    .padding()
}
```

- [ ] **Step 2: Create `CaptureDashboardView`**

Create `RigCapture/UI/CaptureDashboardView.swift`:

```swift
import SwiftUI
import AVFoundation

struct CaptureDashboardView: View {
    let captureSession: AVCaptureSession
    let readinessText: String
    let canStartRecording: Bool
    let cameraSummary: CaptureDashboardCameraSummary
    let syncSummary: CaptureDashboardSyncSummary
    let recordingSummary: CaptureDashboardRecordingSummary
    let manualSummary: CaptureDashboardManualSummary
    let primaryAction: CaptureDashboardPrimaryActionPresentation
    let isPreviewVisible: Bool
    let requestAccessAction: (() -> Void)?
    let scanAction: () -> Void
    let primaryActionHandler: () -> Void
    let exportAction: () -> Void
    let cameraCardAction: () -> Void
    let syncCardAction: () -> Void
    let recordingCardAction: () -> Void
    let manualCardAction: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                header
                preview
                cardGrid
                actionArea
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
        }
        .background(Color(.systemGroupedBackground))
    }

    private var header: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 4) {
                Text("RigCapture")
                    .font(.largeTitle)
                    .fontWeight(.bold)
                Text(readinessText)
                    .font(.subheadline)
                    .foregroundStyle(canStartRecording ? .green : .secondary)
                    .lineLimit(2)
            }

            Spacer()

            Button(action: scanAction) {
                Image(systemName: "camera.viewfinder")
                    .font(.headline)
            }
            .buttonStyle(.bordered)

            if let requestAccessAction {
                Button(action: requestAccessAction) {
                    Image(systemName: "lock.open")
                        .font(.headline)
                }
                .buttonStyle(.bordered)
            }
        }
    }

    @ViewBuilder
    private var preview: some View {
        if isPreviewVisible {
            CameraPreviewView(session: captureSession)
                .aspectRatio(16.0 / 9.0, contentMode: .fit)
                .frame(maxWidth: .infinity)
                .background(Color.black)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        } else {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.black)
                .aspectRatio(16.0 / 9.0, contentMode: .fit)
                .overlay {
                    Text("Preview hidden")
                        .foregroundStyle(.secondary)
                }
        }
    }

    private var cardGrid: some View {
        LazyVGrid(
            columns: [
                GridItem(.flexible(), spacing: 10),
                GridItem(.flexible(), spacing: 10)
            ],
            spacing: 10
        ) {
            DashboardStatusCard(
                title: cameraSummary.title,
                primaryText: cameraSummary.primaryText,
                secondaryText: cameraSummary.secondaryText,
                symbolName: cameraSummary.symbolName,
                tint: .blue,
                action: cameraCardAction
            )
            DashboardStatusCard(
                title: syncSummary.title,
                primaryText: syncSummary.primaryText,
                secondaryText: syncSummary.secondaryText,
                symbolName: syncSummary.symbolName,
                tint: .purple,
                action: syncCardAction
            )
            DashboardStatusCard(
                title: recordingSummary.title,
                primaryText: recordingSummary.primaryText,
                secondaryText: recordingSummary.secondaryText,
                symbolName: recordingSummary.symbolName,
                tint: recordingSummary.canExport ? .green : .red,
                action: recordingCardAction
            )
            DashboardStatusCard(
                title: manualSummary.title,
                primaryText: manualSummary.primaryText,
                secondaryText: manualSummary.secondaryText,
                symbolName: manualSummary.symbolName,
                tint: .orange,
                action: manualCardAction
            )
        }
    }

    private var actionArea: some View {
        VStack(spacing: 10) {
            Button(action: primaryActionHandler) {
                Label(primaryAction.title, systemImage: primaryAction.systemImage)
                    .font(.headline)
                    .frame(maxWidth: .infinity, minHeight: 54)
            }
            .buttonStyle(.borderedProminent)
            .disabled(!primaryAction.isEnabled)

            if recordingSummary.canExport {
                Button(action: exportAction) {
                    Label("Export Session", systemImage: "square.and.arrow.up")
                        .font(.headline)
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.bordered)
            }
        }
    }
}
```

- [ ] **Step 3: Regenerate project and build**

Run:

```bash
xcodegen generate
xcodebuild build -project RigCapture.xcodeproj -scheme RigCapture -destination 'platform=iOS Simulator,id=698953CB-E83F-4BBC-ABAF-16CF971E8E08'
```

Expected:

- Build succeeds.

- [ ] **Step 4: Commit dashboard components**

Run:

```bash
git add RigCapture/UI/DashboardStatusCard.swift RigCapture/UI/CaptureDashboardView.swift RigCapture.xcodeproj
git commit -m "feat: add hybrid dashboard components"
```

---

### Task 4: Add Dashboard Sheets and Reusable Existing Controls

**Files:**

- Create: `RigCapture/UI/DashboardSheets.swift`
- Modify: `RigCapture/UI/ContentView.swift`
- Modify: `RigCapture.xcodeproj`

- [ ] **Step 1: Make existing picker/control structs reusable outside `ContentView.swift`**

In `RigCapture/UI/ContentView.swift`, change:

```swift
private struct CaptureModePickerView: View {
```

to:

```swift
struct CaptureModePickerView: View {
```

Also change:

```swift
private struct ManualCaptureControlsView: View {
```

to:

```swift
struct ManualCaptureControlsView: View {
```

No other logic should change in this step.

- [ ] **Step 2: Create dashboard sheet wrappers**

Create `RigCapture/UI/DashboardSheets.swift`:

```swift
import SwiftUI

struct CameraDashboardSheet: View {
    @Binding var selectedCaptureMode: CaptureModePreset
    let capabilities: DeviceCapabilities?
    let selection: CaptureFormatSelection?
    let freeDiskBytes: Int64?
    let minimumFreeBytes: Int64
    let isDisabled: Bool

    var body: some View {
        NavigationStack {
            List {
                CaptureModePickerView(selectedMode: $selectedCaptureMode)
                    .disabled(isDisabled)
                CaptureConfigView(selection: selection)
                DeviceStatusView(
                    capabilities: capabilities,
                    selection: selection,
                    freeDiskBytes: freeDiskBytes,
                    minimumFreeBytes: minimumFreeBytes
                )
            }
            .navigationTitle("Camera")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}

struct SyncDashboardSheet: View {
    let presentation: SynchronizedRecordingPresentation
    @Binding var duration: SynchronizedRecordingDuration
    let isArmed: Bool
    let isBusy: Bool
    let armAction: () -> Void
    let cancelAction: () -> Void

    var body: some View {
        NavigationStack {
            List {
                SynchronizedRecordingView(
                    presentation: presentation,
                    duration: $duration,
                    isArmed: isArmed,
                    isBusy: isBusy,
                    armAction: armAction,
                    cancelAction: cancelAction
                )
            }
            .navigationTitle("Sync")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}

struct RecordingDashboardSheet: View {
    let state: RecordingState
    let frameCount: Int
    let droppedFrameEstimate: Int
    let readinessText: String

    var body: some View {
        NavigationStack {
            List {
                RecordingView(
                    state: state,
                    frameCount: frameCount,
                    droppedFrameEstimate: droppedFrameEstimate
                )

                Section("Readiness") {
                    Text(readinessText)
                        .foregroundStyle(.secondary)
                }

                ExportView(state: state)
            }
            .navigationTitle("Recording")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}

struct ManualDashboardSheet: View {
    @Binding var exposurePreset: ExposurePreset
    @Binding var usesManualISO: Bool
    @Binding var manualISO: Double
    @Binding var usesManualWhiteBalance: Bool
    @Binding var manualWhiteBalanceTemperature: Double
    @Binding var manualWhiteBalanceTint: Double
    @Binding var usesManualFocus: Bool
    @Binding var manualLensPosition: Double
    @Binding var manualZoomFactor: Double
    @Binding var autoParameterSettleEnabled: Bool
    let telemetryPresentation: CameraTelemetryPresentation
    let isDisabled: Bool

    var body: some View {
        NavigationStack {
            List {
                CameraTelemetryView(presentation: telemetryPresentation)
                ManualCaptureControlsView(
                    exposurePreset: $exposurePreset,
                    usesManualISO: $usesManualISO,
                    manualISO: $manualISO,
                    usesManualWhiteBalance: $usesManualWhiteBalance,
                    manualWhiteBalanceTemperature: $manualWhiteBalanceTemperature,
                    manualWhiteBalanceTint: $manualWhiteBalanceTint,
                    usesManualFocus: $usesManualFocus,
                    manualLensPosition: $manualLensPosition,
                    manualZoomFactor: $manualZoomFactor,
                    autoParameterSettleEnabled: $autoParameterSettleEnabled
                )
                .disabled(isDisabled)
            }
            .navigationTitle("Manual")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}
```

- [ ] **Step 3: Regenerate and build**

Run:

```bash
xcodegen generate
xcodebuild build -project RigCapture.xcodeproj -scheme RigCapture -destination 'platform=iOS Simulator,id=698953CB-E83F-4BBC-ABAF-16CF971E8E08'
```

Expected:

- Build succeeds.

- [ ] **Step 4: Commit sheet wrappers**

Run:

```bash
git add RigCapture/UI/ContentView.swift RigCapture/UI/DashboardSheets.swift RigCapture.xcodeproj
git commit -m "feat: add dashboard settings sheets"
```

---

### Task 5: Replace `ContentView` Main List with the Dashboard

**Files:**

- Modify: `RigCapture/UI/ContentView.swift`
- Test: existing presentation tests plus full test suite

- [ ] **Step 1: Add sheet routing enum to `ContentView.swift`**

Inside `struct ContentView`, add:

```swift
    @State private var activeDashboardSheet: DashboardSheet?
```

Below `ContentView`, add:

```swift
private enum DashboardSheet: Identifiable {
    case camera
    case sync
    case recording
    case manual

    var id: String {
        switch self {
        case .camera:
            return "camera"
        case .sync:
            return "sync"
        case .recording:
            return "recording"
        case .manual:
            return "manual"
        }
    }
}
```

- [ ] **Step 2: Add dashboard summary computed properties**

Inside `ContentView`, add:

```swift
    private var cameraSummary: CaptureDashboardCameraSummary {
        CaptureDashboardCameraSummary(selection: selection)
    }

    private var syncSummary: CaptureDashboardSyncSummary {
        CaptureDashboardSyncSummary(presentation: synchronizedRecordingPresentation)
    }

    private var recordingSummary: CaptureDashboardRecordingSummary {
        CaptureDashboardRecordingSummary(
            state: camera.state,
            frameCount: camera.frameCount,
            droppedFrameEstimate: camera.droppedFrameEstimate
        )
    }

    private var manualSummary: CaptureDashboardManualSummary {
        CaptureDashboardManualSummary(
            exposurePreset: exposurePreset,
            usesManualISO: usesManualISO,
            manualISO: manualISO,
            usesManualWhiteBalance: usesManualWhiteBalance,
            manualWhiteBalanceTemperature: manualWhiteBalanceTemperature,
            manualWhiteBalanceTint: manualWhiteBalanceTint,
            usesManualFocus: usesManualFocus,
            manualLensPosition: manualLensPosition,
            manualZoomFactor: manualZoomFactor
        )
    }

    private var dashboardPrimaryAction: CaptureDashboardPrimaryActionPresentation {
        CaptureDashboardPrimaryActionPresentation(
            recordingControl: recordingControl,
            syncCanArm: synchronizedRecordingPresentation.canArm
        )
    }
```

- [ ] **Step 3: Add sync-first primary action handler**

Inside `ContentView`, add:

```swift
    private func performDashboardPrimaryAction() {
        switch dashboardPrimaryAction.mode {
        case .stopRecording:
            camera.stop()
        case .armSynchronizedRecording:
            armSynchronizedRecording()
        case .startLocalRecording:
            toggleRecording()
        case .disabled:
            return
        }
    }
```

- [ ] **Step 4: Replace `body` list content with `CaptureDashboardView`**

Replace the current `NavigationStack { List { ... } ... }` body with this shape:

```swift
    var body: some View {
        NavigationStack {
            CaptureDashboardView(
                captureSession: camera.captureSession,
                readinessText: readinessText,
                canStartRecording: canStartRecording,
                cameraSummary: cameraSummary,
                syncSummary: syncSummary,
                recordingSummary: recordingSummary,
                manualSummary: manualSummary,
                primaryAction: dashboardPrimaryAction,
                isPreviewVisible: isPreviewVisible,
                requestAccessAction: needsPermissionRequest ? requestPermissions : nil,
                scanAction: scanDevice,
                primaryActionHandler: performDashboardPrimaryAction,
                exportAction: {
                    activeDashboardSheet = .recording
                },
                cameraCardAction: {
                    activeDashboardSheet = .camera
                },
                syncCardAction: {
                    activeDashboardSheet = .sync
                },
                recordingCardAction: {
                    activeDashboardSheet = .recording
                },
                manualCardAction: {
                    activeDashboardSheet = .manual
                }
            )
            .navigationTitle("RigCapture")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button("Scan", systemImage: "camera.viewfinder") {
                        scanDevice()
                    }

                    if needsPermissionRequest {
                        Button("Request Access", systemImage: "lock.open") {
                            requestPermissions()
                        }
                    }
                }
            }
            .sheet(item: $activeDashboardSheet) { sheet in
                dashboardSheetView(for: sheet)
            }
            .onAppear {
                if capabilities == nil {
                    scanDevice()
                }
                startSyncClock()
                startSyncCommandListener()
            }
            .onDisappear {
                stopSyncClock()
                stopSyncCommandListener()
            }
            .onChange(of: selectedCaptureMode) { _, _ in
                scanDevice()
            }
            .onChange(of: camera.state) { _, newState in
                switch newState {
                case .idle, .completed, .failed:
                    syncSchedule = nil
                case .preparing, .recording, .stopping:
                    break
                }
            }
        }
    }
```

- [ ] **Step 5: Add sheet builder**

Inside `ContentView`, add:

```swift
    @ViewBuilder
    private func dashboardSheetView(for sheet: DashboardSheet) -> some View {
        switch sheet {
        case .camera:
            CameraDashboardSheet(
                selectedCaptureMode: $selectedCaptureMode,
                capabilities: capabilities,
                selection: selection,
                freeDiskBytes: freeDiskBytes,
                minimumFreeBytes: diskSpaceMonitor.minimumFreeBytes,
                isDisabled: isRecording || isBusy
            )
        case .sync:
            SyncDashboardSheet(
                presentation: synchronizedRecordingPresentation,
                duration: $syncDuration,
                isArmed: syncSchedule != nil,
                isBusy: isBusy,
                armAction: armSynchronizedRecording,
                cancelAction: cancelSynchronizedRecording
            )
        case .recording:
            RecordingDashboardSheet(
                state: camera.state,
                frameCount: camera.frameCount,
                droppedFrameEstimate: camera.droppedFrameEstimate,
                readinessText: readinessText
            )
        case .manual:
            ManualDashboardSheet(
                exposurePreset: $exposurePreset,
                usesManualISO: $usesManualISO,
                manualISO: $manualISO,
                usesManualWhiteBalance: $usesManualWhiteBalance,
                manualWhiteBalanceTemperature: $manualWhiteBalanceTemperature,
                manualWhiteBalanceTint: $manualWhiteBalanceTint,
                usesManualFocus: $usesManualFocus,
                manualLensPosition: $manualLensPosition,
                manualZoomFactor: $manualZoomFactor,
                autoParameterSettleEnabled: $autoParameterSettleEnabled,
                telemetryPresentation: telemetryPresentation,
                isDisabled: isRecording || isBusy
            )
        }
    }
```

- [ ] **Step 6: Build**

Run:

```bash
xcodebuild build -project RigCapture.xcodeproj -scheme RigCapture -destination 'platform=iOS Simulator,id=698953CB-E83F-4BBC-ABAF-16CF971E8E08'
```

Expected:

- Build succeeds.

- [ ] **Step 7: Commit ContentView dashboard integration**

Run:

```bash
git add RigCapture/UI/ContentView.swift
git commit -m "feat: replace home list with capture dashboard"
```

---

### Task 6: Polish Dashboard States and Run Full Verification

**Files:**

- Verify:
  - `RigCapture/UI/CaptureDashboardView.swift`
  - `RigCapture/UI/DashboardStatusCard.swift`
  - `RigCapture/Models/CaptureDashboardPresentation.swift`
  - `RigCaptureTests/CaptureDashboardPresentationTests.swift`

- [ ] **Step 1: Check small-screen layout in SwiftUI Preview or Simulator**

Run:

```bash
xcodebuild build -project RigCapture.xcodeproj -scheme RigCapture -destination 'platform=iOS Simulator,id=698953CB-E83F-4BBC-ABAF-16CF971E8E08'
```

Expected:

- Build succeeds.
- The dashboard compiles for iOS simulator.

Manual check:

- Live preview area remains 16:9.
- Four cards fit in two columns without text overlap.
- Primary button remains reachable.
- Sheets open for Camera, Sync, Recording, and Manual.

- [ ] **Step 2: Run the full test suite**

Run:

```bash
xcodebuild test -project RigCapture.xcodeproj -scheme RigCapture -destination 'platform=iOS Simulator,id=698953CB-E83F-4BBC-ABAF-16CF971E8E08'
```

Expected:

- All unit tests pass.

- [ ] **Step 3: Build for real devices**

Run:

```bash
xcodebuild build -project RigCapture.xcodeproj -scheme RigCapture -configuration Debug -destination 'generic/platform=iOS' DEVELOPMENT_TEAM=7PFV5LQYXG PRODUCT_BUNDLE_IDENTIFIER=com.rigcapture.app CODE_SIGN_STYLE=Automatic -allowProvisioningUpdates
```

Expected:

- Build succeeds.
- Existing orientation warning is acceptable if it remains unchanged.

- [ ] **Step 4: Install and launch on both connected iPhones**

Run:

```bash
xcrun devicectl device install app --device FE007244-860D-5985-83B6-E635597F221E /Users/dede/Library/Developer/Xcode/DerivedData/RigCapture-aphtbhdmjlwzxjafjlbugoqongpp/Build/Products/Debug-iphoneos/RigCapture.app
xcrun devicectl device install app --device A31FBBE8-8615-534A-9DB9-6D3D1E7B850B /Users/dede/Library/Developer/Xcode/DerivedData/RigCapture-aphtbhdmjlwzxjafjlbugoqongpp/Build/Products/Debug-iphoneos/RigCapture.app
xcrun devicectl device process launch --device FE007244-860D-5985-83B6-E635597F221E --terminate-existing com.rigcapture.app
xcrun devicectl device process launch --device A31FBBE8-8615-534A-9DB9-6D3D1E7B850B --terminate-existing com.rigcapture.app
```

Expected:

- App launches on both devices.
- Main screen is the hybrid dashboard.
- Preview renders.
- Scan and permissions remain accessible.

- [ ] **Step 5: Manual smoke test on device**

On device:

1. Open Camera card.
2. Change capture mode and verify selection updates.
3. Open Manual card.
4. Change shutter/ISO/WB/focus values and verify the dashboard summary updates.
5. Open Sync card and verify PeerClock status, duration picker, Arm Sync Recording, and Cancel Sync Recording remain available.
6. Tap main button with both phones connected and PeerClock synced.
7. Verify it arms synchronized recording rather than local recording.
8. Stop or let recording finish.
9. Open Recording card and verify frame/dropped counts and export action.

Expected:

- No crash.
- Existing recording path still produces session folders with the same output files.

- [ ] **Step 6: Commit final polish if verification required UI adjustments**

Run:

```bash
git add RigCapture/UI RigCapture/Models RigCaptureTests RigCapture.xcodeproj
git status --short
git commit -m "feat: polish hybrid dashboard UI"
```

Expected:

- If Step 5 did not require additional edits, skip this commit.
- If Step 5 required layout or formatting edits, commit only those source and test changes.
- Do not stage captured data or files under ignored/generated directories.

---

## Self-Review

### Spec Coverage

- Main dashboard with preview: Task 3 and Task 5.
- Four compact cards: Task 2, Task 3, Task 5.
- Sync-first primary button: Task 1, Task 2, Task 5.
- Existing settings preserved in sheets: Task 4 and Task 5.
- Existing capture functionality unchanged: explicitly constrained in File Structure and Task 5.
- Recording state visualization: Task 2 and Task 5.
- Export availability: Task 2, Task 3, Task 4, Task 5.
- Tests and verification: Task 1, Task 2, Task 6.

### Placeholder Scan

This plan contains no placeholder implementation steps. Every code-changing step includes concrete file paths and code snippets.

### Type Consistency

The plan uses these new types consistently:

- `CaptureDashboardCameraSummary`
- `CaptureDashboardManualSummary`
- `CaptureDashboardRecordingSummary`
- `CaptureDashboardSyncSummary`
- `CaptureDashboardPrimaryActionPresentation`
- `CaptureDashboardPrimaryActionMode`
- `DashboardStatusCard`
- `CaptureDashboardView`
- `CameraDashboardSheet`
- `SyncDashboardSheet`
- `RecordingDashboardSheet`
- `ManualDashboardSheet`

All new files are included through `project.yml` source glob after running `xcodegen generate`.
