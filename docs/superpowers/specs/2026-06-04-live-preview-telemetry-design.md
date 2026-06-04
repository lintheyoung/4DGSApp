# Live Preview And Telemetry Design

## Goal

Add an on-device live camera preview and a low-frequency camera telemetry panel so the operator can verify framing and basic capture parameters while recording.

## Scope

- Show a 16:9 live preview backed by the existing `AVCaptureSession`.
- Keep the preview optional through a UI toggle so it can be disabled if it causes measurable capture pressure.
- Display lightweight telemetry already available from the current capture path: frames, dropped frame estimate, target FPS, ISO, shutter, white balance, lens position, and zoom.
- Update camera parameter telemetry from the existing once-per-second camera parameter snapshot path.

## Architecture

`ManualCameraController` remains the owner of the capture session and recording state. A new SwiftUI/UIViewRepresentable preview view reads that session and attaches it to an `AVCaptureVideoPreviewLayer`; it does not create another camera input or another writer. A small telemetry presentation model formats `CameraParamRecord` values for display, and a SwiftUI telemetry view renders those values.

## Performance Position

The preview layer reuses the active session and should be less expensive than adding a second video output. Telemetry display updates at the existing camera parameter snapshot cadence, about once per second, instead of per frame. The UI also exposes a preview toggle so the operator can turn preview off during a performance-sensitive run.

## Verification

- Unit-test telemetry formatting.
- Run the full simulator test suite.
- Build for the connected iPhone.
- Install and launch the updated app on the connected iPhone for manual recording verification.
