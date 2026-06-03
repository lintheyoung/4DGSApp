# RigCapture v0.1 Single-Device Capture Design

## Purpose

RigCapture v0.1 is the first shippable slice of the multi-iPhone dynamic 3DGS/4DGS capture system. It focuses on one iPhone only: detect device capabilities, select a usable high-quality capture format, lock key camera parameters, record video/IMU/audio/metadata into a complete session folder, and verify that folder with a minimal Mac-side checker.

The v0.1 priority is data integrity plus image-control readiness:

- Produce a complete session every time: `video.mp4`, `frames.jsonl`, `imu.jsonl`, `audio.m4a`, `camera_params.jsonl`, `session.json`, and `device_capabilities.json`.
- Lock or explicitly record applied exposure, ISO, shutter, white balance, focus, and zoom settings so captures are suitable for later 3DGS experiments.
- Prefer the best format available on the current device rather than hard-coding assumptions about iPhone models.
- Keep the capture loop lightweight enough to support high frame rates.

## Scope

### Included

- Native SwiftUI iOS app.
- Permissions for camera, microphone, motion sensors, and local file export.
- Device capability scanning for rear cameras, available formats, frame-rate ranges, supported dimensions, camera controls, and disk space.
- Automatic capture format recommendation.
- Manual high-fps video capture using AVFoundation.
- Default video output as `video.mp4`.
- Per-frame timestamp metadata in `frames.jsonl`.
- CoreMotion IMU logging in `imu.jsonl`.
- Audio recording in `audio.m4a`.
- Camera parameter recording in `camera_params.jsonl`.
- Stable session folder creation and export.
- Minimal Mac-side `postprocess/check_session.py`.

### Excluded From v0.1

- MultipeerConnectivity.
- Host/client multi-device control.
- Cross-device synchronization.
- ARKit pose capture.
- LiDAR or depth export.
- Calibration capture.
- COLMAP export.
- 3DGS/4DGS export.
- Realtime 3D reconstruction.
- Default independent image-frame export.

Independent image-frame export may be represented as an interface or future configuration option, but it is not a v0.1 acceptance requirement.

## Architecture

The app is split into three areas:

- `UI`: SwiftUI views that display device status, capture configuration, recording state, and export options.
- `Capture`, `Sensors`, and `Storage`: capture controllers, camera parameter control, file writers, motion logging, audio recording, session management, and JSONL writing.
- `postprocess`: a minimal Mac-side checker that validates exported sessions.

The capture path must be lightweight. The video sample-buffer callback records timestamps, increments frame IDs, passes buffers to the video writer, and avoids image processing, synchronization work, network operations, or heavy file writes.

## Default Capture Policy

The default v0.1 preset targets high-fps reliability before image resolution:

- Preferred camera: rear wide camera.
- Preferred format: at least 1920x1080 at 120fps.
- Fallback format: 3840x2160 at 60fps when no stable 120fps format is available.
- Exposure preset: custom exposure duration near 1/240s for 120fps, clamped to the device-supported range.
- IMU target rate: 200Hz when available, otherwise the highest stable available rate.
- Camera parameter snapshot rate: 1Hz.
- Minimum free space before recording: 5GB.

If the selected device cannot meet these defaults, the app records the applied fallback and the reason in `session.json`.

## Proposed File Structure

```text
RigCapture/
  App/
    RigCaptureApp.swift

  UI/
    DeviceStatusView.swift
    CaptureConfigView.swift
    RecordingView.swift
    ExportView.swift

  Capture/
    DeviceCapabilityScanner.swift
    CaptureFormatSelector.swift
    ManualCameraController.swift
    CameraParameterController.swift
    VideoFileWriter.swift
    AudioRecorder.swift

  Sensors/
    MotionLogger.swift

  Storage/
    SessionManager.swift
    JSONLWriter.swift
    FileExportManager.swift
    DiskSpaceMonitor.swift

  Models/
    DeviceCapabilities.swift
    CaptureFormatOption.swift
    CaptureConfig.swift
    SessionManifest.swift
    FrameRecord.swift
    IMURecord.swift
    CameraParamRecord.swift
    RecordingStats.swift

postprocess/
  check_session.py
```

## Component Responsibilities

### DeviceCapabilityScanner

Enumerates rear camera devices, lens types, formats, resolutions, supported frame-rate ranges, exposure/ISO ranges, focus and white-balance capabilities, microphone availability, motion availability, and free disk space. It writes the data needed for `device_capabilities.json`.

### CaptureFormatSelector

Chooses the recommended format from scanned capabilities. The selection priority is:

1. A stable 120fps-capable format at 1920x1080 or higher.
2. 4K60 when 120fps is unavailable or unsuitable.
3. The highest usable fallback format on the current device.

The selector records the chosen format and `selection_reason` in `session.json`.

### ManualCameraController

Configures the AVFoundation capture session, active camera device, active format, and frame duration. It starts video sample-buffer capture, sends buffers to `VideoFileWriter`, and writes `FrameRecord` entries for each frame.

### CameraParameterController

Applies capture parameters before recording begins. It supports auto-once setup followed by locked or custom exposure, ISO, shutter duration, white balance, focus, and zoom. It writes one initial full record and then one status snapshot per second.

When a requested value is outside the device-supported range, the controller applies the nearest valid value and records both requested and applied values.

### VideoFileWriter

Writes the captured video stream to `video.mp4`. It must avoid blocking the sample-buffer callback and must surface write failures to the recording state.

### MotionLogger

Uses CoreMotion to record device motion data, including timestamp, rotation rate, user acceleration, gravity, and attitude quaternion. It writes `imu.jsonl` and estimates actual IMU sample rate for the recording stats.

### AudioRecorder

Records microphone audio to `audio.m4a`, mainly to preserve future beep synchronization signals. v0.1 only needs recording and existence checks, not audio analysis.

### SessionManager

Creates the session folder, assigns `session_id`, manages file paths, writes `session.json`, and marks session status as completed, failed, or interrupted.

### JSONLWriter

Provides append-only line-based JSON writing for frames, IMU samples, and camera parameter records. It flushes safely on stop and keeps already-written JSONL readable if recording is interrupted.

### FileExportManager

Exposes the completed session folder through the app's export flow.

### DiskSpaceMonitor

Checks free storage before and during recording. It prevents recording when free space is below the configured threshold.

### check_session.py

Validates an exported session on macOS. It checks required files, parses JSONL, estimates frame timing, estimates dropped frames, estimates IMU frequency, counts camera parameter snapshots, checks audio/video file existence, and writes `session_health_report.json`.

## Session Directory

Each recording creates:

```text
session_YYYY_MM_DD_HHMMSS_<short_id>/
  session.json
  device_capabilities.json
  video.mp4
  audio.m4a
  frames.jsonl
  imu.jsonl
  camera_params.jsonl
```

## Data Schemas

### session.json

```json
{
  "schema_version": 1,
  "app_version": "0.1.0",
  "session_id": "session_2026_06_04_143012_a1b2",
  "status": "completed",
  "capture_mode": "manual_high_fps",
  "device_label": "iphone_00",
  "started_at_wall_time": "2026-06-04T14:30:12+08:00",
  "ended_at_wall_time": "2026-06-04T14:31:12+08:00",
  "selected_format": {
    "camera_position": "back",
    "lens": "wide",
    "width": 1920,
    "height": 1080,
    "target_fps": 120,
    "actual_fps_estimate": 119.8,
    "selection_reason": "best_available_120fps_format"
  },
  "files": {
    "video": "video.mp4",
    "audio": "audio.m4a",
    "frames": "frames.jsonl",
    "imu": "imu.jsonl",
    "camera_params": "camera_params.jsonl",
    "device_capabilities": "device_capabilities.json"
  },
  "recording_stats": {
    "duration_seconds": 60.0,
    "frame_count": 7188,
    "dropped_frame_estimate": 12,
    "imu_sample_count": 11980
  },
  "warnings": []
}
```

### frames.jsonl

Each line records one captured video frame:

```json
{"frame_id":0,"pts_seconds":0.000000,"host_time_seconds":123456.0001,"duration_seconds":0.008333}
{"frame_id":1,"pts_seconds":0.008333,"host_time_seconds":123456.0084,"duration_seconds":0.008333}
```

### imu.jsonl

Each line records one CoreMotion sample:

```json
{"t_seconds":12345.001,"gyro":[0.01,0.02,-0.03],"accel":[0.1,0.0,9.8],"gravity":[0.0,0.0,-9.8],"quat":[0,0,0,1]}
```

### camera_params.jsonl

The first line is a full initial record. Later lines are one-second snapshots:

```json
{"kind":"initial","t_seconds":0.000,"requested_iso":200,"applied_iso":200,"requested_exposure_duration_seconds":0.004167,"applied_exposure_duration_seconds":0.004167,"white_balance_temperature":5200,"white_balance_tint":0,"lens_position":0.72,"zoom_factor":1.0,"focus_mode":"locked","exposure_mode":"custom","white_balance_mode":"locked"}
{"kind":"snapshot","t_seconds":1.000,"applied_iso":200,"applied_exposure_duration_seconds":0.004167,"white_balance_temperature":5200,"white_balance_tint":0,"lens_position":0.72,"zoom_factor":1.0}
```

## Capture Data Flow

```text
Start Recording
  -> SessionManager creates the session folder
  -> DeviceCapabilityScanner writes device_capabilities.json
  -> CameraParameterController applies and records initial camera parameters
  -> VideoFileWriter starts writing video.mp4
  -> ManualCameraController starts video sample-buffer capture
  -> ManualCameraController writes FrameRecord for each frame
  -> MotionLogger writes imu.jsonl in parallel
  -> AudioRecorder writes audio.m4a in parallel
  -> CameraParameterController writes one camera parameter snapshot per second

Stop Recording
  -> Stop video capture, motion logging, and audio recording
  -> Flush and close JSONL writers
  -> Finalize video.mp4 and audio.m4a
  -> Write final recording_stats to session.json
  -> Mark session status as completed
  -> ExportView exposes the session folder
```

## Error Handling And Degradation

- If 120fps is unavailable, the selector falls back to 4K60 or the highest usable device format and records the reason.
- If requested exposure, ISO, or shutter duration is outside supported range, the nearest valid value is applied and both requested and applied values are recorded.
- If white balance or focus cannot be locked, recording may continue with a warning recorded in `session.json`.
- If free disk space is below the threshold, recording cannot start.
- If video writing fails, recording stops and `session.json` records `status: "failed"` and `failed_component: "video"`.
- If audio recording fails or IMU is unavailable, the UI displays a clear warning or error and the session records the affected component.
- If recording is interrupted, existing JSONL remains readable and `session.json` records `status: "interrupted"`.

## UI Requirements

Before recording, the app displays:

- Device capabilities.
- Recommended capture format.
- Free disk space.
- Camera parameter configuration.
- Permission status.

During recording, the app displays:

- Recording duration.
- Current estimated fps.
- Frame count.
- Dropped-frame estimate.
- IMU Hz.
- Audio recording status.
- Remaining storage.

After recording, the app displays:

- Session file list.
- Session status.
- Export action.

The v0.1 UI should be functional and legible. Visual polish is secondary to capture reliability and clear status reporting.

## Acceptance Tests

### 1. Permission And Capability Detection

- Launch the app on a real iPhone.
- Camera, microphone, and motion permissions are requested and handled.
- `device_capabilities.json` is generated.
- The UI shows the recommended capture format and fallback reason when applicable.

### 2. Complete Session Test

- Record for 30 seconds.
- The session folder contains `session.json`, `device_capabilities.json`, `video.mp4`, `audio.m4a`, `frames.jsonl`, `imu.jsonl`, and `camera_params.jsonl`.
- `video.mp4` is playable.
- `frames.jsonl` has continuous `frame_id` values.
- `imu.jsonl` timestamps are monotonic.
- `camera_params.jsonl` contains one `initial` record and multiple `snapshot` records.

### 3. Image-Control Test

- Record for 30 seconds.
- Exposure, ISO, shutter duration, white balance, focus, and zoom are recorded as applied values.
- The image does not show obvious automatic brightness jumps.
- Focus does not visibly hunt.
- White balance does not visibly drift.

### 4. High-Fps Stability Test

- On a device that supports it, record 1080p120 for 60 seconds.
- `frames.jsonl` contains at least 99% of the expected frames for the selected duration and fps.
- Median frame interval is within 5% of the target interval.
- No continuous dropped-frame span exceeds 250 ms.
- IMU sample count is at least 90% of the configured target rate over the recording duration.
- `audio.m4a` exists and contains recorded audio.

### 5. Mac Session Checker Test

- Export a session to macOS.
- Run `python postprocess/check_session.py <session_dir>`.
- The script writes `session_health_report.json`.
- The report includes required-file checks, frame count, frame interval statistics, dropped-frame estimate, IMU frequency, camera parameter snapshot count, and overall `pass`, `warn`, or `fail` status.

## Success Criteria

v0.1 is successful when one iPhone can repeatedly produce complete, exportable, inspectable sessions with playable video, metadata files aligned on the device-local timeline, recorded audio, IMU samples, camera parameter snapshots, and a Mac-side health report. It does not need multi-device synchronization or reconstruction to be considered complete.
