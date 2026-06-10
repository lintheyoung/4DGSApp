# Torch Recording Cues Design

## Goal

Use the iPhone torch as a human-visible cue around synchronized recording: flash three times before the scheduled start and flash three times after recording completes.

## Behavior

- Start cue: when a synchronized recording is armed, schedule a three-flash torch cue to finish before `scheduled_start_peerclock_ns`.
- If the remaining lead time cannot fit the whole start cue plus a 100ms safety margin, skip the start cue instead of flashing across the recording boundary.
- End cue: when a synchronized recording reaches `.completed`, play the same three-flash cue.
- The cue is not intended to be recorded as a video marker. It is a human confirmation signal.
- If the device has no torch or AVFoundation cannot lock the torch device, recording continues and the cue is skipped.
- Cancelling a synchronized recording cancels any pending start cue.

## Architecture

- `TorchCuePattern` is a pure model that defines the three-flash timing and computes how long before scheduled start the cue should begin, or returns no cue when the start is too close.
- `TorchCueController` owns AVFoundation torch operations and ensures the torch is turned off after completion or cancellation.
- `ContentView` schedules start cues when synchronized recording is armed or received from a peer, tracks whether the active recording is synchronized, and plays end cues only for synchronized `.completed` sessions.

## Non-Goals

- No screen flash fallback in this pass.
- No new video/audio/data schema fields.
- No torch marker intended for post-processing synchronization.

## Testing

- Unit tests cover the three-flash pattern and scheduled cue delay math.
- Full XCTest and a real-device build verify integration.
