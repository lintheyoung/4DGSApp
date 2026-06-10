# Hybrid Dashboard UI Design

Date: 2026-06-10

## Goal

Redesign RigCapture's first screen from a long settings list into a camera-oriented hybrid dashboard while preserving all current capture functionality and data outputs.

The UI should feel like a practical capture instrument:

- live preview is visible immediately;
- only essential status is shown on the main screen;
- manual controls and detailed telemetry are available through sheets;
- the primary recording path supports synchronized multi-iPhone capture;
- all existing capture behavior, files, settings, and exports remain available.

## Non-Goals

- Do not change the video, audio, IMU, frame timestamp, camera parameter, session manifest, or export pipelines.
- Do not change 1080p120 selection behavior, PeerClock scheduling behavior, or manual camera parameter application.
- Do not remove any current setting or diagnostic value.
- Do not introduce a new navigation architecture beyond what is needed for sheets and dashboard presentation.

## Approved Direction

The approved direction is **B1. Compact Status Cards**:

- a hybrid dashboard rather than a full-screen camera-only UI;
- a live preview at the top;
- four compact status cards below the preview;
- a large primary recording button at the bottom;
- detailed controls opened only when the user taps a card or toolbar action.

## Main Screen Layout

The first screen is a single dashboard surface:

1. Header
   - App title: `RigCapture`
   - Compact readiness pill: `Ready`, `Waiting`, `Recording`, `Completed`, or `Error`
   - Optional small action icons for scan/permissions when needed

2. Live Preview
   - Uses the existing `CameraPreviewView(session:)`
   - Keeps a stable 16:9 area
   - Should remain visible without scrolling on typical iPhone screens

3. Status Cards
   - Two-column grid
   - Four cards: Camera, Sync, Recording, Manual
   - Each card shows a compact summary and opens a dedicated sheet

4. Primary Action
   - One large button
   - Idle/ready: `Start Recording`
   - Sync armed: countdown state
   - Recording: `Stop Recording`
   - Preparing/stopping: disabled progress state
   - Completed: keep `Start Recording` available and expose export action

5. Secondary Actions
   - Export appears after completion
   - Scan/request access remain available but should not dominate the main screen

## Status Cards

### Camera Card

Summary content:

- camera position and lens, for example `Back Wide`;
- selected resolution and FPS, for example `1920x1080 · 120fps`;
- short readiness text if no format is selected.

Tap action:

- opens a Camera sheet containing the existing capture mode picker and selected format details.

The sheet preserves:

- capture mode selection;
- selected format details;
- output summary;
- device status values that matter for choosing a camera format.

### Sync Card

Summary content:

- PeerClock status: `Synced`, `Waiting`, `Syncing`, `Local`, or `Error`;
- peer count;
- RTT and confidence when available;
- countdown when a synchronized recording is armed.

Tap action:

- opens a Sync sheet containing the existing synchronized recording controls.

The sheet preserves:

- duration picker;
- Arm Sync Recording;
- Cancel Sync Recording;
- coordinator/local peer IDs;
- offset, RTT, confidence, slot, countdown.

### Recording Card

Summary content:

- state: `Idle`, `Preparing`, `Countdown`, `Recording`, `Stopping`, `Completed`, or `Failed`;
- frame count;
- dropped frame estimate;
- short failure text if failed.

Tap action:

- opens a Recording details sheet.

The sheet preserves:

- current recording state;
- frames;
- dropped estimate;
- readiness reason;
- export action when completed.

### Manual Card

Summary content:

- shutter preset/current shutter;
- ISO mode/value;
- white balance mode/value;
- focus mode/lens position;
- zoom.

Tap action:

- opens a Manual Controls sheet containing the existing manual controls.

The sheet preserves:

- shutter picker;
- manual ISO toggle and slider;
- manual white balance toggle, temperature, tint;
- manual focus toggle and lens position;
- zoom;
- auto settle toggle.

## Primary Recording Button Behavior

The approved behavior is **sync-first**:

1. If the camera is currently recording, the button stops recording.
2. If the app is preparing or stopping, the button is disabled.
3. If PeerClock is synced and at least one peer is available, the button triggers synchronized recording:
   - compute the shared schedule;
   - broadcast the command;
   - start scheduled recording locally;
   - show countdown on the dashboard.
4. If PeerClock is not synced or no peer is available, the button falls back to local immediate recording.
5. If readiness checks fail, the button is disabled and the dashboard shows the reason.

This changes only the UI entry point. It reuses the existing `armSynchronizedRecording()`, `toggleRecording()`, and scheduled recording code paths.

## Recording State Visualization

The dashboard must make the current state visible without opening a sheet:

- `Idle`: neutral dashboard, button enabled only if ready.
- `Ready`: readiness pill is green, button enabled.
- `Preparing`: button disabled, progress label shown.
- `Countdown`: Sync card shows countdown; primary button can offer cancel through the Sync sheet.
- `Recording`: button becomes `Stop Recording`; Recording card shows live frame and dropped counts.
- `Stopping`: button disabled.
- `Completed`: Recording card shows completed; Export action becomes available.
- `Failed`: readiness pill or Recording card shows failure component and message.

## Readiness and Permissions

Readiness remains based on the current logic:

- camera format selected;
- disk space above threshold;
- camera permission authorized;
- microphone permission authorized;
- microphone available.

The main dashboard shows a short readiness reason. Full permission details can live in a sheet or diagnostics section. If permissions are not determined, the request access action must remain discoverable.

## Data and State Flow

The redesigned UI should keep using the current state owned by `ContentView`:

- `ManualCameraController`
- `PeerClockSyncProvider`
- `DeviceCapabilities`
- `CaptureFormatSelection`
- manual capture setting state
- synchronized recording duration and schedule

Recommended structure:

- keep capture operations in `ContentView` initially;
- extract dashboard presentation into small SwiftUI views;
- add lightweight presentation structs only where they reduce formatting logic in views.

Possible new UI components:

- `CaptureDashboardView`
- `DashboardStatusCard`
- `CameraSettingsSheet`
- `SyncSettingsSheet`
- `RecordingDetailsSheet`
- `ManualControlsSheet`
- `DashboardRecordingButton`

These components should call existing closures from `ContentView` rather than owning capture logic.

## Existing Functionality Preservation Checklist

The UI refactor must preserve:

- device scan;
- permission request;
- capture mode picker;
- selected format display;
- live preview;
- camera telemetry display;
- manual shutter, ISO, white balance, focus, zoom, auto settle controls;
- local immediate recording;
- synchronized PeerClock recording;
- sync duration selection;
- sync countdown;
- cancel synchronized recording;
- stop recording;
- recording state display;
- frame count and dropped estimate;
- readiness display;
- export session after completion.

The output data contract must remain unchanged:

- `video.mp4`
- `audio.m4a`
- `frames.jsonl`
- `imu.jsonl`
- `camera_params.jsonl`
- `depth_frames.jsonl`
- `device_capabilities.json`
- `session.json`

## Error Handling

The UI should surface errors in the dashboard:

- if recording fails, show `Failed` in the Recording card and expose details in the Recording sheet;
- if permissions are missing, show a short readiness reason and a request action;
- if PeerClock is not synced, Sync card should explain whether it is local-only, discovering, syncing, or waiting for peers;
- if export is unavailable, Export action should be hidden or disabled with a short explanation.

## Testing Strategy

Unit tests should cover any new presentation logic:

- primary button chooses sync-first when PeerClock is synced and peers are present;
- primary button falls back to local recording when sync is unavailable;
- card summaries format key state correctly;
- readiness text remains consistent with existing readiness rules;
- completed and failed states expose expected actions.

Manual device verification should cover:

- app launches into the dashboard;
- preview renders;
- settings sheets open and preserve current controls;
- local recording still works;
- synchronized two-phone recording still works;
- recording state transitions are visible;
- export still appears after completion.

## Implementation Boundary

This spec authorizes only a UI refactor and presentation-layer additions.

Any change to capture timing, writer startup, PeerClock scheduling, camera format selection, or output file schema is out of scope unless a separate bug is found and explicitly approved.
