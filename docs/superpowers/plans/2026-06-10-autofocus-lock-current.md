# Autofocus Lock Current Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Display live autofocus lens values and allow one-tap locking into manual focus.

**Architecture:** Keep capture recording unchanged. Add preview-only camera parameter refresh, pass observed lens position into dashboard presentation, and add a lock action that copies the observed value into the existing manual focus state.

**Tech Stack:** Swift 5, SwiftUI, AVFoundation, XCTest.

---

### Task 1: Presentation Tests

**Files:**
- Modify: `RigCaptureTests/CaptureDashboardPresentationTests.swift`
- Modify: `RigCapture/Models/CaptureDashboardPresentation.swift`

- [x] **Step 1: Write failing tests**

Add tests proving autofocus display uses an observed lens value and manual mode still uses the manual value.

- [x] **Step 2: Run focused tests**

Run: `xcodebuild test -project RigCapture.xcodeproj -scheme RigCapture -destination 'platform=iOS Simulator,id=9E171F12-2C76-4FC1-BF22-F7F46799E7FE' -only-testing:RigCaptureTests/CaptureDashboardPresentationTests`

Expected: fail because `CaptureDashboardFocusControlPresentation` does not accept `observedLensPosition`.

- [x] **Step 3: Implement presentation changes**

Update `CaptureDashboardFocusControlPresentation` to accept `observedLensPosition: Double?` and show `Auto Lens 0.xx` when Manual Focus is off.

- [x] **Step 4: Run focused tests**

Run the same focused test command.

Expected: pass.

### Task 2: Lock Current UI and State

**Files:**
- Modify: `RigCapture/UI/ContentView.swift`
- Modify: `RigCapture/UI/CaptureDashboardView.swift`
- Modify: `RigCapture/UI/DashboardSheets.swift`
- Modify: `RigCapture/UI/ContentView.swift` manual control section

- [x] **Step 1: Wire observed lens values**

Pass `camera.latestCameraParam?.lensPosition` into focus presentation.

- [x] **Step 2: Add lock action**

Add a `lockCurrentFocus()` action in `ContentView` that sets `manualLensPosition` to the latest observed value, enables `usesManualFocus`, and calls `updatePreviewFocusIfPossible()`.

- [x] **Step 3: Add UI button**

Show `Lock Current` beside the focus status when Manual Focus is off. Keep the existing wheel enabled only after locking/manual mode.

- [x] **Step 4: Share lock action with manual sheet**

Let the Manual sheet also lock current focus before manual adjustment.

### Task 3: Preview Parameter Refresh

**Files:**
- Modify: `RigCapture/Capture/ManualCameraController.swift`

- [x] **Step 1: Add preview snapshot ticker**

Start a lightweight timer during preview that snapshots `activeDevice.lensPosition` at 5-10Hz and publishes `latestCameraParam`.

- [x] **Step 2: Stop ticker when preview stops or recording starts**

Invalidate the preview ticker when stopping preview and before recording configuration takes ownership.

### Task 4: Verification and Git Backup

**Files:**
- Commit all changed source, test, spec, and plan files.

- [x] **Step 1: Run full tests**

Run: `xcodebuild test -project RigCapture.xcodeproj -scheme RigCapture -destination 'platform=iOS Simulator,id=9E171F12-2C76-4FC1-BF22-F7F46799E7FE'`

Expected: all tests pass.

- [x] **Step 2: Build for real devices**

Run: `xcodebuild build -project RigCapture.xcodeproj -scheme RigCapture -configuration Debug -destination 'generic/platform=iOS' DEVELOPMENT_TEAM=7PFV5LQYXG PRODUCT_BUNDLE_IDENTIFIER=com.rigcapture.app CODE_SIGN_STYLE=Automatic -allowProvisioningUpdates`

Expected: build succeeds.

- [x] **Step 3: Install and launch**

Install and launch `com.rigcapture.app` on available iPhones through `devicectl`.

- [ ] **Step 4: Commit**

Commit with message `feat: lock current autofocus value`.
