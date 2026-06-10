# Focus Dial UI Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace the manual focus slider with a camera-style dial/ruler that adjusts the existing normalized lens position precisely.

**Architecture:** Keep the capture pipeline unchanged: `manualLensPosition` still feeds `ManualCaptureSettings.FocusMode.manual` and AVFoundation `setFocusModeLocked(lensPosition:)`. Add a small pure presentation model for snapping/formatting/ticks, then bind a SwiftUI dial control to the same `Double`.

**Tech Stack:** Swift 5, SwiftUI, XCTest, XcodeGen, AVFoundation.

---

### Task 1: Focus Dial Presentation Model

**Files:**
- Create: `RigCapture/Models/FocusDialPresentation.swift`
- Test: `RigCaptureTests/FocusDialPresentationTests.swift`

- [x] **Step 1: Write the failing tests**

```swift
import XCTest
@testable import RigCapture

final class FocusDialPresentationTests: XCTestCase {
    func testSnapsAndClampsLensPositionValues() {
        XCTAssertEqual(FocusDialValue.snapped(-0.2), 0)
        XCTAssertEqual(FocusDialValue.snapped(0.804), 0.8)
        XCTAssertEqual(FocusDialValue.snapped(1.2), 1)
    }

    func testFormatsLensPositionWithTwoDecimals() {
        XCTAssertEqual(FocusDialValue.formatted(0.8), "0.80")
        XCTAssertEqual(FocusDialValue.formatted(1), "1.00")
    }

    func testBuildsOnePercentTicksWithMajorMarks() {
        let presentation = FocusDialPresentation(value: 0.8)

        XCTAssertEqual(presentation.valueText, "0.80")
        XCTAssertEqual(presentation.ticks.count, 101)
        XCTAssertTrue(presentation.ticks[0].isMajor)
        XCTAssertFalse(presentation.ticks[1].isMajor)
        XCTAssertTrue(presentation.ticks[10].isMajor)
        XCTAssertEqual(presentation.ticks[80].value, 0.8)
    }
}
```

- [x] **Step 2: Run the test and verify red**

Run: `xcodegen generate && xcodebuild test -project RigCapture.xcodeproj -scheme RigCapture -destination 'platform=iOS Simulator,id=9E171F12-2C76-4FC1-BF22-F7F46799E7FE' -only-testing:RigCaptureTests/FocusDialPresentationTests`

Expected: fail because `FocusDialValue` and `FocusDialPresentation` are not defined.

- [x] **Step 3: Implement the minimal model**

Create a value helper that clamps to `0...1`, snaps to `0.01`, formats two decimals, and produces 101 ticks with major marks every 10 ticks.

- [x] **Step 4: Run the model test and verify green**

Run the same focused test command. Expected: pass.

### Task 2: Manual Focus Dial UI

**Files:**
- Create: `RigCapture/UI/FocusDialView.swift`
- Modify: `RigCapture/UI/ContentView.swift`
- Modify: `RigCapture/UI/DashboardSheets.swift`

- [x] **Step 1: Add the SwiftUI dial**

Create a horizontal ruler with tick marks, a center indicator, two-decimal readout, near/far labels, and drag gesture that writes snapped values back to the binding.

- [x] **Step 2: Replace the manual focus slider**

Inside `ManualCaptureControlsView`, keep `Toggle("Manual Focus")`; when enabled, render `FocusDialView(value: $manualLensPosition)` instead of the old `LabeledContent` plus `Slider`.

- [x] **Step 3: Make the Manual sheet focus-friendly**

Apply medium/large detents and visible drag indicator to `ManualDashboardSheet` so users can adjust focus while still seeing the camera preview behind the sheet.

- [x] **Step 4: Verify build and tests**

Run: `xcodegen generate`, focused tests, full tests, and a device build.

### Task 3: Device Smoke Test and Git Backup

**Files:**
- Git commit all code and project changes.

- [x] **Step 1: Install and launch the updated app on available devices**

Build Debug for generic iOS, install to connected devices, and launch `com.rigcapture.app`. Completed on iPhone 12 mini; iPhone 17 was still listed as `unavailable` by `devicectl`.

- [x] **Step 2: Commit**

Commit with message: `feat: add manual focus dial`.
