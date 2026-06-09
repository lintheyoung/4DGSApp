# PeerClock Two-iPhone Time Axis Test

Date: 2026-06-09

Status: validated as an external prototype. Not yet integrated into RigCapture.

## Goal

Evaluate whether [hakaru/PeerClock](https://github.com/hakaru/PeerClock) can create a shared software clock across two iPhones that is useful for the multi-iPhone 4DGS capture pipeline.

This test is about a shared software time axis. It does not make camera exposure hardware-synchronous.

## Devices

| Device | CoreDevice Identifier | Model | PeerClock Role in Test | Peer ID in Test |
|---|---|---|---|---|
| iPhone 17 | `FE007244-860D-5985-83B6-E635597F221E` | `iPhone18,3` | coordinator | `87c1c48f` |
| iPhone 12 mini | `A31FBBE8-8615-534A-9DB9-6D3D1E7B850B` | `iPhone13,1` | follower | `e516751e` |

PeerClock elected the lowest peer ID as the coordinator. In this run, iPhone 17 was the coordinator and iPhone 12 mini synchronized to it.

## PeerClock Demo Local Patch

The upstream PeerClock demo was temporarily patched under `/tmp/PeerClock` for this test. The patched files were:

| File | Purpose |
|---|---|
| `Examples/PeerClockDemo/Info.plist` | Added Bonjour service names required by the current PeerClock transport setup. |
| `Examples/PeerClockDemo/PeerClockDemo/ContentView.swift` | Auto-started the demo on launch so both phones begin discovery without manual tapping. |
| `Examples/PeerClockDemo/PeerClockDemo/PeerClockViewModel.swift` | Updated demo transport selection for PeerClock v0.4.3 topology APIs and added CSV sync logging. |

Important local changes:

- Replaced the demo's old `wifi / mc / auto` transport choices with `mesh / star / auto`.
- Used `PeerClock(topology: .mesh)` for the default run.
- Added a `peerclock_sync_log.csv` file in the app Documents directory.
- Logged `start`, `peers:N`, `synced`, and once-per-second `snapshot:*` rows.
- Logged `wall_time`, local peer ID, coordinator ID, coordinator flag, offset, RTT, confidence, peer count, active transport, and `clock_now_ns`.

This patch was for external research only and has not been copied into the RigCapture iOS app.

## Build and Run Commands

The demo was built with the user's Apple Development team:

```bash
xcodebuild build \
  -project /tmp/PeerClock/Examples/PeerClockDemo/PeerClockDemo.xcodeproj \
  -scheme PeerClockDemo \
  -configuration Debug \
  -destination 'generic/platform=iOS' \
  DEVELOPMENT_TEAM=7PFV5LQYXG \
  PRODUCT_BUNDLE_IDENTIFIER=com.rigcapture.peerclockdemo \
  GENERATE_INFOPLIST_FILE=NO \
  INFOPLIST_FILE=/tmp/PeerClock/Examples/PeerClockDemo/Info.plist \
  CODE_SIGN_STYLE=Automatic \
  -allowProvisioningUpdates
```

The built app was installed and launched on both devices with `xcrun devicectl`.

Logs were pulled from each app container:

```bash
xcrun devicectl device copy from \
  --device <device-id> \
  --domain-type appDataContainer \
  --domain-identifier com.rigcapture.peerclockdemo \
  --source Documents/peerclock_sync_log.csv \
  --destination <local-output-path>
```

## Measured Results

| Metric | Result |
|---|---:|
| iPhone 17 peer discovery | 1 peer found |
| iPhone 12 mini peer discovery | 1 peer found |
| iPhone 12 mini synced rows | 5 direct `synced` events plus 42 `snapshot:synced` rows |
| RTT range | 5.44 ms to 6.29 ms |
| RTT mean | 5.78 ms |
| Follower offset range | `311842564.50 ms` to `311842566.59 ms` |
| Follower offset standard deviation | about 0.68 ms |
| PeerClock confidence | 0.50 in this run |

## Why the Offset Number Is Huge

The displayed value such as:

```text
+311842563.97 ms
```

is not the synchronization error.

It is the absolute translation between the two devices' local monotonic clocks. Each iPhone has its own monotonic clock origin, so the origins can differ by days. PeerClock uses the offset like this:

```text
shared_time = local_monotonic_time + clock_offset
```

In this run:

```text
311842563.97 ms ~= 311842.56 s ~= 86.6 hours ~= 3.61 days
```

That is normal. The quality signal is not the absolute offset magnitude. The useful signals are:

- offset drift over time
- offset jitter
- RTT
- confidence
- whether both devices agree on the same coordinator

In the screenshot, two nearby offset estimates differed by about `0.24 ms`, which is the kind of value that matters for shared-time stability.

## Interpretation for RigCapture

PeerClock looks useful as a software time-axis layer for RigCapture.

Recommended integration fields:

| Destination | Field | Meaning |
|---|---|---|
| `session.json` | `sync.peerclock.local_peer_id` | PeerClock peer ID for this phone. |
| `session.json` | `sync.peerclock.coordinator_peer_id` | Elected coordinator peer ID. |
| `session.json` | `sync.peerclock.is_coordinator` | Whether this device is the current time-axis source. |
| `session.json` | `sync.peerclock.transport` | PeerClock transport/topology used for the run. |
| `session.json` | `sync.peerclock.offset_ms` | Latest fitted clock offset. |
| `session.json` | `sync.peerclock.rtt_ms` | Latest round-trip delay. |
| `session.json` | `sync.peerclock.confidence` | Current PeerClock quality score. |
| `frames.jsonl` | `peerclock_time_ns` | Frame timestamp mapped into the shared PeerClock timeline. |
| `frames.jsonl` | `peerclock_offset_ms` | Offset used when mapping this frame. |
| `frames.jsonl` | `peerclock_rtt_ms` | RTT near this frame. |
| `frames.jsonl` | `peerclock_confidence` | Sync confidence near this frame. |

## Expected Role in the 4DGS Pipeline

PeerClock can provide a live shared software clock before LED/audio postprocess. It should be treated as one layer of the sync stack:

1. PeerClock provides an online shared time coordinate.
2. LED visual timecode provides video-observable event anchors.
3. Audio chirps provide high-rate audio-observable event anchors.
4. IMU provides motion consistency checks and drift diagnostics.
5. Postprocess fuses all available measurements into final `global_time_seconds` and residual metadata.

For 4DGS, this is valuable because asynchronous iPhone frames can be placed on a common timeline instead of being aligned by frame index.

## Next Step

Integrate PeerClock into RigCapture behind a small `SyncClockProvider` abstraction:

```text
Capture code asks for:
  local_capture_time_ns
  peerclock_time_ns
  peerclock_quality

Writers store:
  session-level sync state
  per-frame mapped shared time
  per-sample mapped shared time when feasible
```

The integration should not replace LED/audio sync. It should make the capture app produce better live metadata and give the postprocess stage a stronger initial time model.
