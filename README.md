# RigCapture

RigCapture is a native iOS capture app for multi-iPhone 4D Gaussian Splatting
(4DGS) and dynamic-scene reconstruction experiments.

It focuses on collecting reliable raw data from real iPhones: high-FPS video,
audio, IMU telemetry, camera parameter snapshots, device capability metadata,
and per-frame timestamps mapped onto a shared PeerClock time axis when multiple
phones are synchronized.

> Status: active research prototype. The current stable capture profile is
> 1920x1080 at 120 fps on real devices.

## Documentation

- [Chinese documentation / 中文文档](docs/README.zh-CN.md)
- [Multi-iPhone 4DGS capture design](docs/superpowers/specs/2026-06-04-multi-iphone-4dgs-capture-design.md)
- [PeerClock scheduled recording design](docs/superpowers/specs/2026-06-09-peerclock-scheduled-recording-design.md)
- [ZIP export package design](docs/superpowers/specs/2026-06-10-zip-export-package-design.md)
- [Internal TestFlight release guide](docs/testflight-internal.md)

## What It Records

RigCapture records each completed session as a self-contained dataset:

| Data | File | Notes |
| --- | --- | --- |
| Video | `video.mp4` | H.264 camera video, normally 1080p/120 fps for the stable high-FPS profile. |
| Audio | `audio.m4a` | AAC mono microphone audio, commonly 44.1 kHz. |
| Frame timeline | `frames.jsonl`, `frames.csv` | Per-frame IDs, local timestamps, and PeerClock synchronized timestamps when available. |
| IMU | `imu.jsonl` | Gyro, acceleration, gravity, and attitude quaternion samples. |
| Camera parameters | `camera_params.jsonl`, `camera_params.csv` | Exposure, ISO, white balance, focus, lens position, and zoom snapshots. |
| Depth metadata | `depth_frames.jsonl` | Depth-frame metadata when a depth-capable capture mode is enabled; empty for normal 120 fps back-camera capture. |
| Device capabilities | `device_capabilities.json` | Supported camera formats, FPS ranges, and depth capabilities. |
| Session manifest | `session.json` | Capture configuration, sync plan, stats, warnings, and file map. |
| Export summary | `export_manifest.json` | Compact machine-readable summary for post-processing scripts. |

## Current Capabilities

- Native AVFoundation capture pipeline.
- Stable 1920x1080 / 120 fps recording profile on real iPhones.
- Real-time preview and compact camera dashboard.
- Manual camera controls for shutter, ISO, white balance, focus, lens position,
  and zoom.
- Focus dial UI with live adjustment and lock-current-value workflow.
- PeerClock-based shared software timeline for synchronized multi-iPhone
  recording.
- Fixed-duration synchronized recording slots, including countdown and
  scheduled stop.
- Torch flash cues at recording start and stop.
- ZIP export with raw data, CSV convenience files, manifest, and session README.

## Requirements

- macOS with Xcode installed.
- iOS 17.0 or newer deployment target.
- One or more real iPhones. The simulator is useful for unit tests but cannot
  validate real camera timing.
- Apple Developer signing configured in Xcode.
- XcodeGen if you want to regenerate `RigCapture.xcodeproj` from `project.yml`.

Swift package dependencies are resolved by Xcode:

- [PeerClock](https://github.com/hakaru/PeerClock)
- [ZIPFoundation](https://github.com/weichsel/ZIPFoundation)

## Quick Start

```bash
git clone https://github.com/lintheyoung/4DGSApp.git
cd 4DGSApp
open RigCapture.xcodeproj
```

In Xcode:

1. Select the `RigCapture` scheme.
2. Select a real iPhone target.
3. Confirm the signing team and bundle identifier.
4. Build and run.
5. Grant camera, microphone, and motion permissions on the device.

If you edit `project.yml`, regenerate the project:

```bash
xcodegen generate
```

## Capture Workflow

Single-device recording:

1. Open RigCapture.
2. Confirm the app is ready to record.
3. Choose the camera and capture settings.
4. Adjust manual exposure, ISO, white balance, focus, and zoom as needed.
5. Start recording.
6. Stop recording or wait for the fixed duration to end.
7. Export the completed session ZIP.

Multi-iPhone synchronized recording:

1. Open RigCapture on every iPhone in the rig.
2. Put all phones on the same local network.
3. Wait for the Sync card to show PeerClock peers and synchronized status.
4. Configure the same capture profile on every phone.
5. Arm synchronized recording on each phone before the same future start slot.
6. Let the scheduled countdown start recording on the shared PeerClock timeline.
7. Export one ZIP per phone.

For first-pass post-processing, drop the first `0.2` seconds of every exported
session before comparing frame timing. At 120 fps this is roughly the first 24
frames, but filtering by `sync_time_from_start_seconds >= 0.2` is more robust
than dropping a fixed frame count.

## Export Package

After a recording reaches `Completed`, tapping **Export Session ZIP** creates a
ZIP package from a temporary staging copy of the session. The original on-device
session directory is left unchanged, and CSV/README/manifest generation does
not run during active capture.

Each ZIP contains one top-level session folder:

```text
session_xxx.zip
  session_xxx/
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

The session-local `README.md` inside the ZIP explains the files and timestamp
columns for that specific capture.

## Synchronization Notes

RigCapture does not create hardware-level simultaneous exposure. Instead, it
records enough timing metadata to express every accepted frame on a shared
software timeline.

For synchronized multi-iPhone recordings:

- Use `frames.csv` column `sync_time_from_start_seconds` as the primary shared
  frame timeline.
- Align frames by nearest synchronized time, not by frame index.
- At 120 fps, nearest-real-frame selection has a half-frame quantization limit
  of about +/-4.17 ms.
- The PeerClock shared timeline is useful for post-processing and 4DGS, but
  LED/audio beacon fusion is still planned for tighter offline synchronization.

The long-term target is a combined synchronization pipeline:

```text
PeerClock shared software timeline
+ LED visual timecode / rolling-shutter cue
+ audio chirp detection
+ IMU consistency checks
= fitted global rig timeline with residuals
```

## Repository Layout

```text
RigCapture/
  App/          SwiftUI app entry and Info.plist
  Capture/      AVFoundation capture, camera control, writers, warmup gates
  Models/       Codable session, frame, telemetry, and presentation models
  Sensors/      CoreMotion IMU logging
  Storage/      JSONL, CSV, session, and ZIP export logic
  Sync/         PeerClock and scheduled recording support
  UI/           Dashboard, preview, controls, export, and sync views

RigCaptureTests/  Unit tests
docs/             Design notes, plans, and Chinese documentation entry
postprocess/      Offline analysis and post-processing utilities
project.yml       XcodeGen project source
```

## Development Commands

Install fastlane for internal TestFlight uploads:

```bash
brew install fastlane
cp fastlane/.env.example fastlane/.env
```

Fill `fastlane/.env` with your App Store Connect API key values, then run:

```bash
fastlane doctor
fastlane beta
```

See [Internal TestFlight release guide](docs/testflight-internal.md) for the
manual Apple login, App Store Connect app setup, and internal tester group
steps.

Run the focused export tests:

```bash
xcodebuild test \
  -scheme RigCapture \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' \
  -only-testing:RigCaptureTests/FileExportManagerTests
```

Build for real iOS devices:

```bash
xcodebuild build \
  -scheme RigCapture \
  -destination 'generic/platform=iOS'
```

Install a built app to a connected device:

```bash
xcrun devicectl device install app \
  --device <device-uuid> \
  ~/Library/Developer/Xcode/DerivedData/RigCapture-*/Build/Products/Debug-iphoneos/RigCapture.app
```

## Known Limitations

- This is a research prototype, not a production camera app.
- Hardware simultaneous exposure is not implemented.
- LED/audio offline synchronization is designed but not fully integrated into
  the app/postprocess pipeline yet.
- The current audio file is AAC/M4A. Future precise audio sync should use
  timestamped PCM/sample-buffer capture.
- Depth capture and 120 fps high-FPS capture are separate device capability
  trade-offs on current iPhones.
- Custom rig camera labels are planned so exported sessions can distinguish
  devices as `iphone12_left`, `iphone17_right`, and similar stable names.

## Privacy and Data

RigCapture records camera video, microphone audio, and motion data. Make sure
you have permission to record the scene and people involved before collecting
or sharing datasets.

## License

No open-source license has been selected yet. Add a `LICENSE` file before making
this repository public.
