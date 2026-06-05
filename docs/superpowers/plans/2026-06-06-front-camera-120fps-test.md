# Front Camera 120fps Test Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build a temporary RigCapture variant that prefers the front camera and only selects 1080p-or-better formats that can cover 120 fps.

**Architecture:** Keep the stable back-camera baseline intact on `feature/rigcapture-v0.1`. On this branch, make camera preference explicit in the format selector, scanner, and capture controller; add tests proving front formats are preferred and unsupported front 120 fps does not silently fall back to 60 fps or a back camera.

**Tech Stack:** Swift, AVFoundation, XCTest, Xcode command-line build/test, real-device deployment through `xcodebuild` and `devicectl`.

---

### Task 1: Protect Front-Camera Format Selection

**Files:**
- Modify: `RigCaptureTests/CaptureFormatSelectorTests.swift`
- Modify: `RigCapture/Capture/CaptureFormatSelector.swift`

- [x] **Step 1: Write failing selector tests**

Add tests for default front-camera preference and strict 120 fps behavior.

- [x] **Step 2: Run selector tests and verify red**

Run:

```bash
xcodebuild test -scheme RigCapture -destination id=6A05AD00-8749-49BA-9603-9A9CBB2E2F6F -only-testing:RigCaptureTests/CaptureFormatSelectorTests
```

Expected: the new tests fail because the selector still prefers back-camera formats.

- [x] **Step 3: Implement explicit front-camera preference**

Change `CaptureFormatSelector` so the default preferred position is `"front"` and unsupported front 120 fps returns `nil` unless lower-FPS fallback is explicitly enabled.

- [x] **Step 4: Run selector tests and verify green**

Run the same selector test command. Expected: all selector tests pass.

### Task 2: Make Runtime Capture Use Front Camera

**Files:**
- Modify: `RigCapture/Capture/DeviceCapabilityScanner.swift`
- Modify: `RigCapture/Capture/ManualCameraController.swift`
- Modify: `RigCaptureTests/CaptureFormatSelectorTests.swift`

- [x] **Step 1: Write failing discovery preference test**

Add a test asserting the runtime discovery preference uses `.front` with `.builtInTrueDepthCamera` and `.builtInWideAngleCamera`.

- [x] **Step 2: Implement shared discovery preference**

Add `CaptureCameraDiscoveryPreference` and use it in both scanner and capture controller.

- [x] **Step 3: Run tests**

Run:

```bash
xcodebuild test -scheme RigCapture -destination id=6A05AD00-8749-49BA-9603-9A9CBB2E2F6F
```

Expected: all tests pass.

### Task 3: Build and Launch Test App

**Files:**
- No source changes expected.

- [x] **Step 1: Build generic iOS app**

Run:

```bash
xcodebuild build -scheme RigCapture -destination 'generic/platform=iOS'
```

Expected: `BUILD SUCCEEDED`.

- [x] **Step 2: Install and launch on connected iPhones**

Use `xcrun devicectl list devices` to identify connected devices, then install and launch the built app.

- [ ] **Step 3: Manual validation**

On each iPhone, verify the UI shows `front true_depth` or `front wide`, `1920x1080`, and `120 fps`. If it shows no usable format, the device front camera does not expose a 1080p120 format through AVFoundation.
