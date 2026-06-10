# Torch Recording Cues Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Flash the iPhone torch three times before synchronized recording starts and three times after recording completes.

**Architecture:** Add a pure cue timing model with unit tests, an AVFoundation torch controller that can be cancelled safely, and small `ContentView` hooks for scheduled start and completed end events. Recording data formats and capture timing stay unchanged.

**Tech Stack:** Swift 5, SwiftUI state ownership, AVFoundation torch APIs, XCTest.

---

### Task 1: Cue Timing Model

**Files:**
- Create: `RigCapture/Models/TorchCuePattern.swift`
- Test: `RigCaptureTests/TorchCuePatternTests.swift`

- [ ] **Step 1: Write failing tests**

- [x] **Step 1: Write failing tests**

Add tests that expect `TorchCuePattern.threeFlashes()` to produce three on/off pairs and `TorchCueTiming.delayNs` to place the cue before scheduled start or skip when the start is too close.

- [x] **Step 2: Run focused tests**

Run: `xcodebuild test -project RigCapture.xcodeproj -scheme RigCapture -destination 'platform=iOS Simulator,id=9E171F12-2C76-4FC1-BF22-F7F46799E7FE' -only-testing:RigCaptureTests/TorchCuePatternTests`

Expected: fail because `TorchCuePattern` is not defined. Initial run exposed that the new test file was not yet wired into the Xcode test target, so the project file was updated before continuing.

- [x] **Step 3: Implement the model**

Create `TorchCueStep`, `TorchCuePattern`, and `TorchCueTiming` with a deterministic 3-flash pattern.

- [x] **Step 4: Run focused tests**

Run the same focused command.

Expected: pass.

### Task 2: Torch Controller

**Files:**
- Create: `RigCapture/Capture/TorchCueController.swift`

- [x] **Step 1: Implement AVFoundation torch playback**

Create a main-actor `TorchCueController` that cancels any existing cue, plays a pattern in a `Task`, and always turns the torch off on completion or cancellation.

- [x] **Step 2: Keep failure non-blocking**

If no back wide torch device exists, or lock/configuration fails, return without throwing.

### Task 3: ContentView Integration

**Files:**
- Modify: `RigCapture/UI/ContentView.swift`

- [x] **Step 1: Add state object and pending start task**

Add `@StateObject private var torchCueController = TorchCueController()` and a cancellable start cue task.

- [x] **Step 2: Schedule start cue for synchronized recording**

When `startScheduledRecording` is called, compute the cue start delay from the current PeerClock snapshot and schedule `torchCueController.play(.threeFlashes())` only when the cue can finish before recording starts with safety margin.

- [x] **Step 3: Play end cue after completion**

On synchronized `.completed`, cancel pending start cue and play the end cue.

- [x] **Step 4: Cancel cues when cancelled or disappearing**

Cancel pending start cue in `cancelSynchronizedRecording` and `onDisappear`.

### Task 4: Verification and Git Backup

**Files:**
- Commit source, tests, spec, and plan files.

- [x] **Step 1: Run full tests**

Run: `xcodebuild test -project RigCapture.xcodeproj -scheme RigCapture -destination 'platform=iOS Simulator,id=9E171F12-2C76-4FC1-BF22-F7F46799E7FE'`

Expected: all tests pass.

- [x] **Step 2: Build for real devices**

Run: `xcodebuild build -project RigCapture.xcodeproj -scheme RigCapture -configuration Debug -destination 'generic/platform=iOS' DEVELOPMENT_TEAM=7PFV5LQYXG PRODUCT_BUNDLE_IDENTIFIER=com.rigcapture.app CODE_SIGN_STYLE=Automatic -allowProvisioningUpdates`

Expected: build succeeds.

- [x] **Step 3: Install and launch**

Install and launch `com.rigcapture.app` on available iPhones through `devicectl`.

Result: installed on iPhone 12 mini and iPhone 17. iPhone 12 mini launched successfully; iPhone 17 launch was blocked by iOS because the device was locked.

- [x] **Step 4: Commit**

Commit with message `feat: add torch recording cues`.
