# PeerClock Scheduled Recording Design

Date: 2026-06-09

Status: design approved for planning. Not implemented yet.

## Goal

Add a synchronized recording mode to RigCapture so multiple iPhones can record onto the same high-precision software time axis.

The first version uses the user-approved "A" workflow:

```text
Each iPhone is opened and configured separately.
Each iPhone is manually armed by tapping Start.
Each iPhone schedules recording against the shared PeerClock timeline.
Captured frames store timestamps in that shared timeline.
```

This mode is for two or more iPhones in a rigid capture rig. It does not create hardware-level simultaneous exposure. It makes every captured frame expressible in the same shared time coordinate, which is the useful input for downstream LED/audio fusion and 4DGS.

## Important Timing Correction

The naive version of workflow A would be:

```text
scheduled_start = peerclock_now_at_button_tap + 5 seconds
```

That is not enough for true multi-phone alignment. If phone A is tapped 700 ms before phone B, their scheduled starts will differ by 700 ms.

To make manual arming robust, RigCapture should use a shared future start slot:

```text
scheduled_start = next_peerclock_slot_after(peerclock_now + minimum_lead_time)
```

Recommended first version:

| Parameter | Value |
|---|---:|
| Minimum lead time | 5 s |
| Start slot interval | 10 s |
| Supported durations | 5 s, 10 s, 20 s, 30 s, Manual |

With this model, devices tapped within the same arming window select the same future `scheduled_start_peerclock_ns`. If one phone is armed too late and selects a different slot, the UI will show a different slot ID and the operator can cancel and re-arm.

## User Workflow

1. Open RigCapture on each iPhone.
2. Confirm PeerClock status is `synced`.
3. Select camera mode and manual camera parameters on each phone.
4. Select a recording duration, for example `10s`.
5. Tap `Arm Sync Recording` on each phone.
6. Each phone displays:
   - countdown to the shared start slot
   - start slot ID
   - coordinator peer ID
   - RTT
   - confidence
7. When the shared start time arrives, each phone begins accepting capture samples.
8. If the selected duration is fixed, each phone automatically stops at `scheduled_start + duration`.
9. Exported session data includes shared-time metadata for postprocess and 4DGS.

## Scope

### In Scope

- Add PeerClock as the online shared clock provider.
- Add synchronized recording UI controls.
- Add fixed-duration capture choices: `5s`, `10s`, `20s`, `30s`, plus `Manual`.
- Add shared start-slot scheduling with a 5 s minimum lead.
- Add auto-stop for fixed durations.
- Record PeerClock state in `session.json`.
- Record per-frame shared timestamps in `frames.jsonl`.
- Keep existing single-device recording usable.

### Out of Scope for This Version

- Remote command broadcast from one master phone.
- Hardware trigger.
- LED/audio sync detection inside the phone app.
- PCM audio sample timestamping.
- Guaranteed hardware simultaneous exposure.
- Automatic verification that all phones chose the same start slot.

Those are still part of the larger 4DGS roadmap, but this feature should remain focused on the first practical shared-time capture mode.

## Architecture

Add three small layers around the current recording path.

| Layer | Responsibility |
|---|---|
| `SyncClockProvider` | Provides current shared time, sync status, and quality snapshots. |
| `SynchronizedRecordingScheduler` | Converts user arm actions into shared start and stop times. |
| `ScheduledCaptureGate` | Decides when captured samples become valid recording samples. |

The existing `ManualCameraController` remains responsible for camera configuration, video writing, audio recording, IMU logging, and manifest finalization.

## Sync Clock Provider

Define a small app-facing abstraction:

```swift
protocol SyncClockProvider {
    var status: SyncClockStatus { get }
    var nowNs: UInt64 { get }
    func snapshot() -> SyncClockSnapshot
}
```

First implementations:

| Implementation | Purpose |
|---|---|
| `PeerClockSyncProvider` | Wraps PeerClock and exposes shared time plus quality. |
| `LocalHostClockProvider` | Local fallback for single-device recording and tests. |

The app should prefer PeerClock for synchronized recording. The local fallback should not claim cross-device sync.

## PeerClock Status Model

Suggested app model:

```swift
struct SyncClockSnapshot: Codable, Equatable {
    let source: String
    let status: String
    let localPeerID: String?
    let coordinatorPeerID: String?
    let isCoordinator: Bool
    let offsetMs: Double?
    let rttMs: Double?
    let confidence: Double?
    let capturedAtPeerClockNs: UInt64
}
```

UI status should distinguish:

| UI Label | Meaning |
|---|---|
| `Synced` | PeerClock has a coordinator and current sync snapshot. |
| `Discovering` | PeerClock is running but no peer is synced yet. |
| `Local Only` | Fallback mode, not valid for multi-iPhone synchronized recording. |
| `Stale` | Last PeerClock sync update is too old. |

## Start Slot Algorithm

Inputs:

```text
now_ns
minimum_lead_ns = 5_000_000_000
slot_interval_ns = 10_000_000_000
```

Algorithm:

```text
earliest = now_ns + minimum_lead_ns
scheduled_start_ns = ceil(earliest / slot_interval_ns) * slot_interval_ns
slot_id = scheduled_start_ns / slot_interval_ns
```

Fixed-duration stop time:

```text
scheduled_stop_ns = scheduled_start_ns + duration_ns
```

Manual duration:

```text
scheduled_stop_ns = null
```

This makes phones that are armed within the same slot window choose the same start time, even when the operator taps them at slightly different moments.

## Recording State Flow

Add a scheduled path next to the existing immediate recording path:

```text
Idle
  -> SyncArming
  -> SyncArmed(countdown)
  -> Preparing
  -> Recording
  -> Stopping
  -> Completed
```

Operational details:

1. On `Arm Sync Recording`, compute the start slot immediately from the shared clock.
2. Start camera preparation right away.
3. Configure camera format, frame duration, exposure, ISO, white balance, focus, and zoom.
4. Start the capture session before the scheduled start so auto settle and camera warmup do not shift the effective recording start.
5. Discard samples until their mapped PeerClock timestamp reaches `scheduled_start_peerclock_ns`.
6. Start writing the first valid video sample at or after the scheduled start.
7. Record `global_time_seconds` relative to the scheduled start.
8. Stop automatically at `scheduled_stop_peerclock_ns` for fixed durations.

## Sample Timestamp Mapping

Every accepted video frame should include both the existing timestamps and the shared-time mapping.

Existing fields:

```json
{
  "frame_id": 123,
  "pts_seconds": 42.183,
  "host_time_seconds": 468650.123,
  "duration_seconds": 0.008333
}
```

New fields:

```json
{
  "peerclock_time_ns": 468650123456789,
  "global_time_seconds": 1.024123,
  "sync_offset_ms": 311842565.39,
  "sync_rtt_ms": 5.8,
  "sync_confidence": 0.5
}
```

Formula:

```text
global_time_seconds =
  (peerclock_time_ns - scheduled_start_peerclock_ns) / 1_000_000_000
```

Implementation detail:

- Prefer the sample buffer presentation timestamp as the capture-time anchor.
- Validate that the timestamp base matches the clock used by PeerClock.
- Keep `host_time_seconds` for compatibility, but do not use callback time as the final frame capture time if sample PTS is available.

## Session Manifest Additions

Extend `session.json` sync metadata with scheduled recording fields:

```json
{
  "sync": {
    "status": "peerclock_synced",
    "source": "peerclock",
    "time_model_id": "peerclock_live_v1",
    "peerclock": {
      "local_peer_id": "e516751e",
      "coordinator_peer_id": "87c1c48f",
      "is_coordinator": false,
      "offset_ms": 311842565.39,
      "rtt_ms": 5.8,
      "confidence": 0.5,
      "transport": "mesh"
    },
    "schedule": {
      "mode": "shared_slot",
      "minimum_lead_seconds": 5.0,
      "slot_interval_seconds": 10.0,
      "slot_id": 46865012,
      "scheduled_start_peerclock_ns": 468650120000000,
      "scheduled_stop_peerclock_ns": 468650130000000,
      "duration_seconds": 10.0
    }
  }
}
```

Warnings should include sync degradation, for example:

- `peerclock_not_synced_at_arm`
- `peerclock_became_stale_during_recording`
- `recording_started_after_scheduled_start`
- `fixed_duration_auto_stop_late`

## UI Design

Add a new `Sync Recording` section.

Controls:

| Control | Type | Values |
|---|---|---|
| Duration | Picker | `5s`, `10s`, `20s`, `30s`, `Manual` |
| Countdown mode | Fixed label | `Shared slot, min lead 5s` |
| Arm button | Button | `Arm Sync Recording` |
| Cancel button | Button | Visible while armed/preparing |

Read-only status:

| Field | Meaning |
|---|---|
| Sync status | `Synced`, `Discovering`, `Local Only`, `Stale` |
| Coordinator | Peer ID of the current coordinator |
| Local peer | This phone's peer ID |
| RTT | Latest PeerClock round-trip delay |
| Confidence | Latest PeerClock quality |
| Slot ID | Shared start slot chosen by this phone |
| Countdown | Time remaining until `scheduled_start_peerclock_ns` |

The UI should keep the existing immediate recording button available for single-device tests, but synchronized mode should require PeerClock `Synced`.

## Error Handling

| Condition | Behavior |
|---|---|
| PeerClock not synced | Disable `Arm Sync Recording`; show reason. |
| PeerClock becomes stale while armed | Cancel arming before recording starts. |
| Camera preparation misses scheduled start | Continue recording, add warning, and record actual first frame global time. |
| Auto-stop task fires late | Stop as soon as possible and add warning. |
| Device picks different slot | User-visible slot ID makes this detectable; first version does not coordinate across devices automatically. |
| App enters background while armed or recording | Cancel if armed; stop safely if recording. |

## Testing Plan

Unit tests:

- Start-slot calculation chooses the same slot for taps inside the same arming window.
- Start-slot calculation moves to the next slot when minimum lead cannot be met.
- Duration picker maps to expected stop times.
- Frame record encoding includes PeerClock fields.
- Manifest encoding includes PeerClock and schedule fields.
- Recording presentation shows armed/countdown states correctly.

Real-device tests:

1. Run PeerClock on iPhone 17 and iPhone 12 mini.
2. Confirm both show the same coordinator and compatible slot IDs.
3. Arm both devices within the same slot window for 5 s duration.
4. Pull both sessions.
5. Verify each `session.json` contains the same `scheduled_start_peerclock_ns`.
6. Verify `frames.jsonl` has monotonic `global_time_seconds`.
7. Compare frame groups by `global_time_seconds` instead of frame ID.
8. Confirm warmup frames before start are not included in exported valid frames.

## Product Decision

First implementation should be workflow A with shared start slots:

```text
Manual arm on each phone.
Same PeerClock-derived start slot.
Fixed duration auto-stop.
Shared timestamps in exported data.
```

The master-phone broadcast workflow remains a later feature. It can reuse the same scheduler by sending `scheduled_start_peerclock_ns` and `duration_seconds` over PeerClock commands.
