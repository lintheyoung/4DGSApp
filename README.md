# RigCapture

RigCapture is an iOS capture app for multi-iPhone 4DGS experiments. It records high-FPS video, audio, IMU telemetry, camera parameter snapshots, device capabilities, and synchronized frame timing metadata.

## Export Package

After a recording reaches `Completed`, tapping **Export Session ZIP** creates a ZIP package from a temporary staging copy of the session. The original on-device session directory is left unchanged, and CSV/README/manifest generation does not run during active capture.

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

| Layer | File | Contents |
| --- | --- | --- |
| Raw data | `video.mp4` | Actual captured video, H.264, normally 1080p/120 fps for the current stable profile. |
| Raw data | `audio.m4a` | Microphone audio, AAC mono, commonly 44.1 kHz. |
| Raw data | `frames.jsonl` | Authoritative per-frame timestamps, frame IDs, and synchronized PeerClock columns when available. |
| Raw data | `imu.jsonl` | Gyro, accel, gravity, and quaternion samples. |
| Raw data | `camera_params.jsonl` | Exposure, ISO, white balance, focus, and zoom records. |
| Raw data | `depth_frames.jsonl` | Depth-frame metadata; empty for normal 120 fps back-camera recording. |
| Raw data | `device_capabilities.json` | Supported camera formats, FPS ranges, and depth capabilities for the device. |
| Raw data | `session.json` | Full manifest: capture configuration, sync schedule, stats, warnings, and file map. |
| Post-processing | `export_manifest.json` | Compact machine-readable summary for scripts. |
| Post-processing | `frames.csv` | Per-frame time-axis table for Pandas, Matlab, or spreadsheets. |
| Post-processing | `camera_params.csv` | Camera parameter table for checking stability. |
| Post-processing | `README.md` | Session-local field guide and post-processing notes. |

For synchronized multi-iPhone recordings, use `frames.csv` column `sync_time_from_start_seconds` as the primary shared frame timeline. For first-pass 4DGS preprocessing, drop the first 0.2 seconds and then align frames by nearest synchronized time.
