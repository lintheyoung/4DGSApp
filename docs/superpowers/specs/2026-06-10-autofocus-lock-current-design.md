# Autofocus Lock Current Design

## Goal

Show the current autofocus lens position while previewing, then let the user lock that exact value and continue adjusting it with the existing focus wheel.

## User Experience

- When Manual Focus is off, the focus card shows the live autofocus lens value as `Auto Lens 0.xx`.
- A `Lock Current` control is visible in autofocus mode.
- Tapping `Lock Current` copies the latest measured lens position into `manualLensPosition`, enables Manual Focus, and immediately locks the preview focus at that value.
- Once locked, the existing wheel remains the manual adjustment control.

## Architecture

- `ManualCameraController` already publishes `latestCameraParam` and can read `AVCaptureDevice.lensPosition`.
- Preview mode needs a lightweight parameter ticker so `latestCameraParam.lensPosition` follows autofocus changes without recording.
- Dashboard presentation receives the observed lens value separately from the manual requested value.
- `ContentView` owns the lock action because it already owns `usesManualFocus`, `manualLensPosition`, and the camera controller.

## Non-Goals

- No capture file schema changes.
- No change to recording-side camera parameter snapshots.
- No new focus algorithm; this only exposes and locks AVFoundation's current lens position.

## Testing

- Presentation tests cover autofocus display with an observed value, fallback display without an observed value, and manual display.
- Full XCTest run verifies no regression in recording, sync, and dashboard presentation logic.
