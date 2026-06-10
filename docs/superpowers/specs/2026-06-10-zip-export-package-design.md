# ZIP Export Package Design

## Goal

RigCapture should export each completed recording as a self-contained ZIP package that is easy to share and easy to process in Python, MATLAB, Excel, ffmpeg, OpenCV, COLMAP, 3DGS, and 4DGS pipelines.

The exported package must preserve the current raw capture files and add convenience files for post-processing. Export must not affect capture performance, capture timing, recorded media, telemetry, or the original on-device session data.

## Non-Negotiable Capture-Safety Requirements

- ZIP creation only starts after the recording state is completed.
- No ZIP work, CSV generation, README generation, or manifest generation runs during warmup, countdown, recording, or final camera/audio/IMU writer shutdown.
- The export pipeline treats the completed session directory as read-only input.
- Convenience files are generated in a temporary staging directory, not directly inside the original session directory.
- The original files remain unchanged: `video.mp4`, `audio.m4a`, `frames.jsonl`, `imu.jsonl`, `camera_params.jsonl`, `depth_frames.jsonl`, `device_capabilities.json`, and `session.json`.
- If export packaging fails, the completed recording remains available in the app and can be exported again.

## Output Shape

Exporting `session_2026_06_10_162747_f2b9` produces:

```text
session_2026_06_10_162747_f2b9.zip
  session_2026_06_10_162747_f2b9/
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

The top-level folder inside the ZIP uses the session ID so multiple exports can be extracted into the same directory without scattering files.

## Raw Data Layer

| File | Format | Content |
|---|---|---|
| `video.mp4` | H.264 MP4 | Captured camera video, usually 1920x1080 at target 120 fps for the current high-fps mode. |
| `audio.m4a` | AAC M4A | Microphone audio, usually mono 44.1 kHz. |
| `frames.jsonl` | JSON Lines | One record per video frame with `frame_id`, local timestamps, PeerClock timestamp, scheduled start timestamp, and synchronized time from start. |
| `imu.jsonl` | JSON Lines | One record per IMU sample with gyro, accel, gravity, and quaternion. |
| `camera_params.jsonl` | JSON Lines | Initial and periodic camera parameter snapshots: ISO, exposure duration, white balance, lens position, zoom, and lock modes. |
| `depth_frames.jsonl` | JSON Lines | Depth/video pairing metadata when depth capture is enabled. It is expected to be empty for normal back-camera 120 fps recordings. |
| `device_capabilities.json` | JSON | Camera/depth capability scan for the current device. |
| `session.json` | JSON | Authoritative session manifest: selected format, sync metadata, schedule, stats, warnings, file names, and status. |

## Convenience Post-Processing Layer

### `export_manifest.json`

Machine-readable export summary for scripts that need one small file before opening the larger logs.

Fields:

- `schema_version`
- `export_created_at_wall_time`
- `session_id`
- `source_session_manifest`
- `files`
- `video`
  - `width`
  - `height`
  - `target_fps`
  - `actual_fps_estimate`
  - `frame_count`
- `audio`
  - `file`
  - `format_hint`
- `telemetry`
  - `imu_sample_count`
  - `camera_param_sample_count`
- `sync`
  - `status`
  - `time_axis`
  - `scheduled_start_peerclock_ns`
  - `scheduled_stop_peerclock_ns`
  - `slot_id`
  - `duration_seconds`
  - `primary_frame_time_column`
- `recommended_postprocess`
  - `drop_initial_seconds`
  - `use_sync_time_from_start_seconds`
- `warnings`

### `frames.csv`

Tabular frame timeline for Pandas, MATLAB, Excel, and quick inspection.

Columns:

```text
frame_id,pts_seconds,host_time_seconds,duration_seconds,peerclock_time_ns,scheduled_start_peerclock_ns,sync_time_from_start_seconds
```

The primary cross-iPhone alignment column is `sync_time_from_start_seconds`.

### `camera_params.csv`

Tabular camera parameter snapshots for checking capture consistency.

Columns:

```text
kind,t_seconds,requested_iso,applied_iso,requested_exposure_duration_seconds,applied_exposure_duration_seconds,white_balance_temperature,white_balance_tint,lens_position,zoom_factor,focus_mode,exposure_mode,white_balance_mode
```

### `README.md`

Human-readable session guide included inside every ZIP. It explains:

- What each file contains.
- Which timestamp columns to use.
- How to align multiple iPhones with `sync_time_from_start_seconds`.
- Why the first warmup segment may be discarded.
- How to inspect camera parameter stability.
- That `depth_frames.jsonl` can be empty in normal 120 fps back-camera capture.

## Data Flow

1. Recording completes and the app finalizes the original session.
2. The user taps Export Session.
3. The export pipeline creates a temporary staging directory.
4. The original session files are copied into `staging/<session_id>/`.
5. The exporter reads `session.json`, `frames.jsonl`, and `camera_params.jsonl` from the original session.
6. The exporter writes `export_manifest.json`, `frames.csv`, `camera_params.csv`, and `README.md` into the staging session folder.
7. The staging session folder is zipped into `<session_id>.zip`.
8. The SwiftUI exporter shares the ZIP file.
9. Temporary staging files are cleaned up when possible.

## Error Handling

- Missing optional files are listed in `export_manifest.json` warnings when possible.
- If a raw file copy fails, export fails and reports an error without changing the original session.
- If a convenience file cannot be generated, export fails rather than producing a misleading partial ZIP.
- Empty JSONL files are valid and produce CSV files with headers only.
- CSV output uses stable column order and basic CSV escaping.

## Testing

Unit tests should cover:

- `frames.jsonl` to `frames.csv` conversion with full PeerClock fields.
- `camera_params.jsonl` to `camera_params.csv` conversion with optional requested values and lock modes.
- Empty JSONL conversion writes headers only.
- `export_manifest.json` includes sync schedule, selected format, frame count, IMU count, warnings, and recommended postprocess fields.
- Packaging builds a ZIP with a single top-level session folder and all expected raw plus convenience files.
- Packaging does not mutate the source session directory.

## README Update

The repository README should document:

- Export button behavior.
- ZIP folder structure.
- Raw data layer and convenience post-processing layer.
- Cross-iPhone alignment using `sync_time_from_start_seconds`.
- Recommended first-pass post-processing: drop the first 0.2 seconds, then align by PeerClock time.

## Out Of Scope

- Changing capture timing or camera recording code.
- Re-encoding video or audio.
- Extracting individual image frames inside the app.
- Converting data into COLMAP/NeRF/4DGS dataset layouts inside the app.
- Adding audio buffer timestamp JSONL. That can be a later enhancement.
