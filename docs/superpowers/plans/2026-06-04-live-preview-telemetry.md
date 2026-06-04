# Live Preview And Telemetry Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add a live camera preview and low-frequency telemetry display to RigCapture without adding another recording pipeline.

**Architecture:** Reuse `ManualCameraController`'s existing `AVCaptureSession` for preview via `AVCaptureVideoPreviewLayer`. Expose the latest once-per-second `CameraParamRecord` through the controller and format it with a testable presentation model.

**Tech Stack:** SwiftUI, UIKit `UIViewRepresentable`, AVFoundation, XCTest, XcodeGen.

---

### Task 1: Telemetry Presentation Model

**Files:**
- Create: `RigCapture/Models/CameraTelemetryPresentation.swift`
- Create: `RigCaptureTests/CameraTelemetryPresentationTests.swift`

- [ ] **Step 1: Write failing tests**

Add tests covering formatted target FPS, frame counts, ISO, exposure, white balance, lens position, zoom, and placeholder values when there is no camera parameter record.

- [ ] **Step 2: Run test to verify failure**

Run:

```bash
xcodegen generate
xcodebuild -project RigCapture.xcodeproj -scheme RigCapture -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' -only-testing:RigCaptureTests/CameraTelemetryPresentationTests test
```

Expected: build fails because `CameraTelemetryPresentation` does not exist.

- [ ] **Step 3: Implement model**

Create `CameraTelemetryPresentation` with deterministic string formatting and no device dependencies.

- [ ] **Step 4: Verify green**

Run the same targeted test. Expected: all tests in `CameraTelemetryPresentationTests` pass.

### Task 2: Preview And Telemetry UI

**Files:**
- Create: `RigCapture/UI/CameraPreviewView.swift`
- Create: `RigCapture/UI/CameraTelemetryView.swift`
- Modify: `RigCapture/Capture/ManualCameraController.swift`
- Modify: `RigCapture/UI/ContentView.swift`

- [ ] **Step 1: Expose session and latest telemetry**

Add a read-only `captureSession` property and a `@Published private(set)` latest camera parameter record to `ManualCameraController`.

- [ ] **Step 2: Add preview view**

Create a `UIViewRepresentable` wrapper around a `UIView` whose layer class is `AVCaptureVideoPreviewLayer`.

- [ ] **Step 3: Add telemetry view**

Render the `CameraTelemetryPresentation` values as `LabeledContent` rows.

- [ ] **Step 4: Wire content view**

Place `Live Preview` and `Camera Parameters` sections near the capture controls. Keep a `Show Preview` toggle defaulting to enabled.

### Task 3: Verification And Device Install

**Files:**
- Regenerate: `RigCapture.xcodeproj/project.pbxproj`

- [ ] **Step 1: Run full tests**

Run:

```bash
xcodebuild -project RigCapture.xcodeproj -scheme RigCapture -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' test
```

Expected: all tests pass.

- [ ] **Step 2: Build for iPhone**

Run:

```bash
xcodebuild -project RigCapture.xcodeproj -scheme RigCapture -destination 'platform=iOS,id=00008150-000225C214E1401C' build
```

Expected: build succeeds.

- [ ] **Step 3: Install and launch**

Run:

```bash
xcrun devicectl device install app --device 00008150-000225C214E1401C /Users/dede/Library/Developer/Xcode/DerivedData/RigCapture-aphtbhdmjlwzxjafjlbugoqongpp/Build/Products/Debug-iphoneos/RigCapture.app
xcrun devicectl device process launch --device 00008150-000225C214E1401C --terminate-existing com.rigcapture.app
```

Expected: the app installs and launches on the phone.

- [ ] **Step 4: Commit**

Commit the feature after verification:

```bash
git add docs/superpowers/specs/2026-06-04-live-preview-telemetry-design.md docs/superpowers/plans/2026-06-04-live-preview-telemetry.md RigCapture RigCaptureTests RigCapture.xcodeproj/project.pbxproj
git commit -m "feat: add live preview telemetry"
```
