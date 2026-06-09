# Multi-iPhone 4DGS Capture Design

Date: 2026-06-04

Status: implementation in progress. Phase 1 is validated; Phase 2 has a stable 1080p/120 fps baseline on two real iPhones. Phase 3 LED timecode work is next.

## Current Implementation Progress

As of 2026-06-04:

| Area | Current Result | Notes |
|---|---|---|
| Data integrity | Passed on real-device sessions | `video.mp4`, `frames.jsonl`, `imu.jsonl`, `audio.m4a`, `camera_params.jsonl`, `device_capabilities.json`, and `session.json` are present and validated. |
| iPhone 12 mini baseline | 1920x1080 H.264, about 119.86 fps, 1527 frames over about 12.74 s | IMU about 99.84 Hz; audio AAC mono 44.1 kHz; one opening interval around 25 ms should be removed during export/postprocess. |
| iPhone 17 baseline | 1920x1080 H.264, about 119.93 fps, 1530 frames over about 12.76 s | IMU about 99.89 Hz; audio AAC mono 44.1 kHz; one opening interval around 25 ms should be removed during export/postprocess. |
| Camera controls | Manual exposure, white balance, focus, and zoom are locked for capture | Tested around ISO 50, shutter about 1/240 s, locked white balance, lens position 1.0, zoom 1.0x. |
| 240 fps | Deferred | Current priority is stable 1080p/120 fps. 240 fps remains important for stricter residual targets, but needs a separate thermal/drop-frame validation pass. |
| Sync metadata | Initial manifest schema groundwork | Sessions should carry `camera_id`, optional `rig_id`, and initial `sync` fields so LED/audio postprocess can later write fitted time models. |
| PeerClock shared clock | External two-iPhone prototype validated | See `docs/superpowers/specs/2026-06-09-peerclock-two-iphone-time-axis-test.md`. PeerClock can provide an online software shared time axis, but LED/audio postprocess remains required for final sync residuals. |
| PeerClock scheduled recording | Design ready for implementation planning | See `docs/superpowers/specs/2026-06-09-peerclock-scheduled-recording-design.md`. First version uses manual per-device arming with shared PeerClock start slots and fixed-duration auto-stop. |

Postprocess rule for the current stable 120 fps baseline: discard the known opening write-start interval before computing the stable-frame timing summary and before exporting 4DGS-ready frames.

## 1. Goal

Build a multi-iPhone capture system for 4D Gaussian Splatting. The system should not rely on perfect simultaneous exposure across iPhones. Instead, every captured frame should be assigned to a shared rig timeline with a measurable synchronization residual and confidence score.

The desired downstream data unit is:

```json
{
  "camera_id": "iphone_03",
  "frame_id": 1434,
  "phone_pts_seconds": 15250.279854,
  "global_time_seconds": 11.975041,
  "sync_residual_ms": 0.7,
  "camera_pose": {
    "format": "camera_to_world_4x4",
    "matrix": [
      [1.0, 0.0, 0.0, 0.0],
      [0.0, 1.0, 0.0, 0.0],
      [0.0, 0.0, 1.0, 0.0],
      [0.0, 0.0, 0.0, 1.0]
    ]
  },
  "exposure_seconds": 0.004159,
  "confidence": 0.98
}
```

The key shift is:

- Do not require every iPhone to expose at the same physical instant.
- Do require every image, IMU sample, audio sample, and camera parameter snapshot to be expressible in the same global time coordinate.

## 2. Core Feasibility Judgment

This is feasible and valuable for 4DGS.

4DGS models a dynamic scene as a function of space and time:

```text
scene = F(x, y, z, t)
```

If each iPhone frame has an accurate `global_time`, 4DGS can treat asynchronous frames as observations at their true timestamps instead of incorrectly assuming that matching frame indices are simultaneous.

This does not create hardware-level simultaneous exposure. It turns an unknown synchronization error into a measured, modeled, and filterable timing residual.

## 3. Physical Limits

### 3.1 Frame Quantization

If only real captured frames are used, nearest-frame selection has a discrete sampling limit:

```text
frame_period = 1 / fps
nearest_frame_max_error = frame_period / 2
```

| Capture FPS | Frame Period | Nearest-Frame Max Error |
|---:|---:|---:|
| 120 fps | 8.33 ms | +/- 4.17 ms |
| 240 fps | 4.17 ms | +/- 2.08 ms |

This limit applies when the goal is to pick a real frame closest to a desired global time.

### 3.2 Exposure Integration

An image is not an instantaneous sample. If shutter is about `1/240s`, each frame integrates light over about `4.17 ms`. Even if timestamp estimation reaches sub-millisecond precision, fast dynamic objects may still have temporal blur inside the exposure window.

### 3.3 Rolling Shutter

iPhone cameras are expected to behave as rolling-shutter sensors. Different rows expose at slightly different times. This matters for fast motion and for LED sync detection. It can also be exploited: a short LED pulse can appear as a bright band, and the band position can estimate the LED event time within the frame.

## 4. System Architecture

| Module | Responsibility |
|---|---|
| Multi-iPhone cage | Rigidly fixes iPhones and keeps inter-camera extrinsics constant. |
| Rig Sync Beacon | Emits visual LED timecode and audio chirps from one controller clock. |
| RigCapture iPhone App | Captures video, frame timestamps, IMU, audio, camera params, and session metadata. |
| Sync Postprocess | Detects LED/audio sync events and fits each iPhone time model. |
| Calibration | Estimates camera intrinsics and cage-relative extrinsics. |
| Pose Estimation | Produces per-frame camera pose using calibration, visual features, IMU, and optional VIO. |
| Dataset Export | Produces 4DGS-ready images, poses, global times, and residual metadata. |
| 4DGS Training | Trains dynamic scene representation using images at true global timestamps. |

## 5. Recommended Capture Strategy

| Item | Recommendation |
|---|---|
| Video FPS | Prefer 240 fps when targeting <2 ms frame residual; 120 fps is acceptable for early tests. |
| Resolution | Start with 1920x1080 for stability, heat, and bandwidth. |
| Exposure | Lock custom exposure. Target about `1/240s` or shorter when light allows. |
| White balance | Lock before recording; record applied values. |
| Focus | Lock before recording. |
| Audio | Replace AAC-only recorder with timestamped audio sample buffers or PCM capture for accurate sync. |
| IMU | Record at least 100 Hz; prefer 200 Hz if the device delivers it reliably. |
| Start sequence | All devices enter armed/pre-roll state first; drop warm-up frames. |
| Sync signal | Use continuous LED visual timecode plus periodic audio chirp. |

## 6. Sync Beacon Design

The sync beacon should be controlled by one microcontroller clock.

Recommended hardware:

- ESP32, Raspberry Pi Pico, Arduino, or similar microcontroller.
- High-brightness LED or small LED panel visible to every iPhone.
- Small speaker or buzzer for chirp output.
- Optional multiple LEDs for binary or Gray-code visual timecode.

### 6.1 LED Visual Timecode

Do not rely on a single flash. Use a continuous code.

Options:

| LED Pattern | Description | Pros | Cons |
|---|---|---|---|
| Single flash | One flash at start. | Very simple. | Only estimates offset; fragile. |
| Start/end flash | Flash sequence at beginning and end. | Estimates offset and drift. | No continuous correction. |
| PRBS blink code | Pseudo-random binary sequence over time. | Robust correlation; works with one LED. | Needs decoder. |
| Multi-LED binary code | Several LEDs encode event IDs. | Event identity is explicit. | More hardware and visual footprint. |
| Rolling-shutter short pulse | Very short pulses create bright bands. | Can estimate sub-frame event time. | Needs per-device rolling-shutter calibration. |

Recommended first production design: one or more LEDs running a repeated PRBS or Gray-code sequence, visible in a reserved image ROI.

### 6.2 Audio Chirp

The same controller should emit chirps or tone codes at known rig times.

Audio sync is useful because 44.1 kHz sampling has about `22.7 us` sample spacing. However, the current AAC/AVAudioRecorder path is not enough for the most accurate timing. The app should eventually record timestamped audio sample buffers or PCM.

Important correction: sound propagation matters. Air propagation is about `343 m/s`, so a 1 m distance difference introduces about `2.9 ms` delay. For sub-millisecond sync, speaker-to-phone distances must be measured or the audio signal should be used as an auxiliary constraint rather than the sole ground truth.

## 7. Time Model

Each iPhone should have a fitted mapping from its local capture timeline to rig global time:

```text
global_time = a_i * phone_time + b_i
```

Where:

- `phone_time` is video PTS, audio sample PTS, or IMU timestamp from that iPhone.
- `b_i` is offset.
- `a_i` captures clock rate difference or drift.

For longer recordings:

```text
global_time = spline_i(phone_time)
```

or piecewise linear models should be considered.

## 8. Sync Postprocess

The sync postprocess should:

1. Read each iPhone session.
2. Extract LED ROI brightness per frame.
3. Decode or correlate visual timecode events.
4. Decode audio chirp events.
5. Match detected events to beacon event IDs.
6. Fit each iPhone time model.
7. Estimate residuals for every event.
8. Convert every frame PTS into `global_time`.
9. Export per-frame `sync_residual_ms` and confidence.

Suggested event record:

```json
{
  "event_id": 124,
  "event_type": "led_prbs_edge",
  "rig_time_seconds": 12.400000,
  "iphone_id": "iphone_03",
  "phone_pts_seconds": 15320.144312,
  "detection_error_ms": 0.4,
  "confidence": 0.96
}
```

Suggested per-device model:

```json
{
  "iphone_id": "iphone_03",
  "time_model": {
    "type": "linear",
    "global_time = a * phone_time + b": {
      "a": 1.0000002,
      "b": -15307.6231
    }
  },
  "fit": {
    "event_count": 240,
    "rms_residual_ms": 0.8,
    "max_residual_ms": 2.1
  }
}
```

## 9. Image Frame Alignment

For 4DGS, the preferred output is not a forced simultaneous frame group. It is a list of frames with true global timestamps.

When a synchronous frame group is needed, use nearest-frame selection:

```text
target global time T
for each iPhone:
  choose frame with min(abs(frame.global_time - T))
```

Export residuals:

```json
{
  "global_time_seconds": 12.500000,
  "frames": [
    {
      "camera_id": "iphone_00",
      "frame_id": 1500,
      "residual_ms": 0.3
    },
    {
      "camera_id": "iphone_01",
      "frame_id": 1498,
      "residual_ms": -1.7
    }
  ]
}
```

For 120 fps, strict `<2 ms` filtering may discard many multi-phone groups. For many iPhones, 240 fps is strongly preferred if the target is `<2 ms`.

## 10. Pose and IMU Compensation

For static objects or static scenes, exact simultaneous exposure is less important if every frame has:

- accurate `global_time`,
- accurate camera intrinsics,
- accurate camera pose at that time.

Rigid cage model:

```text
T_cam_i(t) = T_rig(t) * T_cam_i_rig
```

Where:

- `T_cam_i_rig` is the fixed extrinsic transform from rig to camera i.
- `T_rig(t)` is a continuous rig trajectory.

The continuous trajectory can be represented using SE(3) splines or another smooth pose model. Visual features, IMU, and rigid cage constraints can jointly optimize `T_rig(t)`.

For dynamic objects, pose/IMU compensation cannot recover the object state at a different time. It only corrects camera motion. Dynamic object reconstruction still needs accurate `global_time`, high frame rate, residual-aware training, and a 4D model.

## 11. 4DGS Dataset Format

The dataset exporter should produce:

```text
dataset/
  cameras.json
  sync_models.json
  frames.jsonl
  images/
    iphone_00/frame_000001.jpg
    iphone_01/frame_000001.jpg
  imu/
    iphone_00.jsonl
  audio/
    iphone_00.wav
```

Example frame row:

```json
{
  "camera_id": "iphone_03",
  "frame_id": 1434,
  "image_path": "images/iphone_03/frame_001434.jpg",
  "phone_pts_seconds": 15250.279854,
  "global_time_seconds": 11.975041,
  "sync_residual_ms": 0.7,
  "sync_confidence": 0.98,
  "intrinsics_id": "iphone_03_main",
  "pose_id": "iphone_03_frame_001434",
  "exposure_seconds": 0.004159,
  "iso": 49.9,
  "white_balance_temperature": 4224.4
}
```

4DGS should train using:

```text
image_i
camera_pose_i
global_time_i
sync_confidence_i
```

Frames with large residuals should be down-weighted or removed.

## 12. Quality Metrics

| Metric | Target |
|---|---:|
| Required files present | 100% |
| Frame IDs continuous | true |
| 120 fps stable segment interval | about 8.33 ms |
| 240 fps stable segment interval | about 4.17 ms |
| LED event decode rate | > 99% |
| Audio chirp decode rate | > 99% |
| Time model RMS residual | < 2 ms first target; < 1 ms stretch target |
| Per-frame sync confidence | recorded for every frame |
| IMU rate | >= 100 Hz stable; 200 Hz preferred |
| Camera extrinsic reprojection error | preferably < 1 px |
| Dropped frame count | logged per session and per camera |

## 13. Dynamic Scene Implications

Accurate global time is highly beneficial for 4DGS:

- It prevents different physical times from being incorrectly treated as the same frame index.
- It lets 4DGS train on asynchronous observations at their true timestamps.
- It enables residual-aware weighting.
- It helps distinguish sync error from actual scene motion.

However:

- 4DGS does not replace synchronization.
- Fast motion still requires high FPS and low timing residual.
- If the object changes significantly within a few milliseconds, unsynchronized frames can still conflict.
- Dynamic reconstruction quality depends on scene motion speed, number of cameras, frame rate, exposure, and model capacity.

Practical guidance:

| Scene Type | Recommendation |
|---|---|
| Static object | 120 fps is acceptable; pose interpolation matters more. |
| Slow dynamic object | 120 fps may work with accurate global time. |
| Human motion / hand motion | 240 fps strongly recommended. |
| Fast motion / collisions / cloth / hair | iPhone setup is challenging; use 240 fps and strict residual filtering. |
| Production-grade dynamic capture | Hardware-synchronized cameras remain the ideal. |

## 14. Development Phases

| Phase | Goal | Success Standard |
|---|---|---|
| Phase 1 | Single-iPhone data integrity | video, frames, IMU, audio, camera params, session manifest pass validation. |
| Phase 2 | Stable single-iPhone high FPS | 120 fps stable; then test 240 fps thermal and storage behavior. |
| Phase 3 | Two-iPhone LED timecode | Establish shared timeline from visual events. |
| Phase 4 | Audio sync upgrade | Capture timestamped audio sample buffers or PCM and detect chirps. |
| Phase 5 | LED + audio fused time model | Fit `phone_time -> global_time` with measured residuals. |
| Phase 6 | Multi-iPhone cage calibration | Intrinsics and rigid extrinsics for every iPhone. |
| Phase 7 | Static 3DGS validation | Reconstruct static scene using global times and poses. |
| Phase 8 | Slow dynamic 4DGS | Train 4DGS with `global_time` per frame. |
| Phase 9 | Residual-aware dynamic capture | Use 240 fps, residual filtering, and confidence weighting. |

## 15. Immediate Next Steps

Recommended next implementation target:

1. Keep the 1080p/120 fps app path as the stable baseline for multi-iPhone tests.
2. Extend session metadata with `camera_id`, `rig_id`, and sync fields.
3. Build a two-iPhone LED visual timecode prototype.
4. Add a simple postprocess that extracts LED ROI brightness and fits linear time offset.
5. Add a synchronized export step that drops warm-up/opening intervals and emits per-frame `global_time`, residual, and confidence.
6. Revisit 240 fps only after the 120 fps LED-sync pipeline is producing measurable residuals.

After those steps, the project can evaluate whether LED-only sync already reaches the required timing quality before adding PCM/chirp audio.

## 16. Main Risks

| Risk | Mitigation |
|---|---|
| 240 fps overheats or drops frames | Start with 1080p; monitor frame drops; allow 120 fps fallback. |
| LED not visible in all cameras | Reserve a visible ROI or use multiple LED boards. |
| LED affects exposure | Place LED at edge, use controlled brightness, mask it in training. |
| Audio propagation delay | Measure speaker-to-phone distances or treat audio as secondary constraint. |
| AAC timing not precise enough | Move to timestamped audio sample buffers or PCM. |
| Time model drift | Use continuous LED/audio events, not only start/end markers. |
| Dynamic motion too fast | Use 240 fps, shorter exposure, residual filtering, and 4DGS time modeling. |

## 17. References

- [3D Gaussian Splatting for Real-Time Radiance Field Rendering](https://arxiv.org/abs/2308.04079)
- [4D Gaussian Splatting for Real-Time Dynamic Scene Rendering](https://arxiv.org/abs/2310.08528)
- [Dynamic Gaussian Scene Reconstruction from Unsynchronized Videos](https://ojs.aaai.org/index.php/AAAI/article/view/38129)
- [Unified Temporal and Spatial Calibration for Multi-Sensor Systems](https://furgalep.github.io/bib/furgale_iros13.pdf)
