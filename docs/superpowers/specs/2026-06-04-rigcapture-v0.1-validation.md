# RigCapture v0.1 Real Device Validation

Date: 2026-06-04

Device: iPhone 17, iOS 26.5

Session: `session_2026_06_04_132420_5936`

## Summary

The first real-device v0.1 recording produced a complete session bundle. The local checker passed with no missing files and no checker warnings.

Generated files:

- `video.mp4`
- `audio.m4a`
- `frames.jsonl`
- `imu.jsonl`
- `camera_params.jsonl`
- `device_capabilities.json`
- `session.json`

## Integrity Check

`python3 postprocess/check_session.py device_pull/RigCaptureSessions/session_2026_06_04_132420_5936`

Result:

- Overall status: `pass`
- Missing files: none
- Checker warnings: none
- Frame IDs continuous: true
- Video bytes: 18,533,406
- Audio bytes: 142,155

JSONL counts:

- `frames.jsonl`: 2,083 lines
- `imu.jsonl`: 1,094 lines
- `camera_params.jsonl`: 11 lines

## Media Probe

Video:

- Codec: H.264
- Resolution: 1920x1080
- Duration: 10.445 s
- Frames: 2,083
- Average FPS: about 199.43
- Bitrate: about 14.20 Mbps

Audio:

- Codec: AAC
- Channels: mono
- Sample rate: 44.1 kHz
- Duration: 10.797 s
- Frames: 465
- Bitrate: about 105 kbps

## Timeline Stats

Frames:

- First/last frame ID: 0 / 2082
- PTS span: 10.439551958 s
- Interval min/mean/max: 0.004160667 / 0.005014194 / 0.049929375 s
- Mean FPS from PTS: about 199.43
- Dropped-frame estimate: 11

IMU:

- Sample count: 1,094
- Time span: 10.942782125 s
- Interval min/mean/max: 0.010010833 / 0.010011695 / 0.010012542 s
- Mean sample rate: about 99.88 Hz

Camera parameters:

- Initial record count: 1
- Snapshot count: 10
- Last exposure duration: 0.004038 s, about 1/248 s
- Last ISO: about 49.89
- White balance: about 4224 K, tint 11.71
- Lens position: 1.00
- Zoom factor: 1.00x

## Findings

The data-integrity path is working for a short real-device capture: every expected artifact exists, frame IDs are continuous, media files are non-empty, and the checker passes.

The selected format requested 1920x1080 at 120 fps, but the recorded video averaged about 199 fps. The format likely allows higher frame rates, and the runtime frame-duration lock did not constrain the output to exactly 120 fps. This is usable for early 3DGS data tests, but exact 120 fps enforcement should be tightened if fixed-rate capture is important.

The app requested high-rate motion updates, but the real device produced about 100 Hz IMU samples. This is still useful telemetry, but the manifest and readiness checks should not assume 200 Hz unless the device actually delivers it.

The manifest includes `white_balance_pending_confirmation` and `custom_exposure_pending_confirmation`. Later camera-parameter snapshots show the camera settled to about 1/248 s at ISO 50 with locked white balance, so the locks appear to apply after startup. A future pass can distinguish startup-settling warnings from final-state warnings.

A video frame extracted at t=2 s contains real camera imagery, so recording works even when the user interface preview is toggled or obscured.
