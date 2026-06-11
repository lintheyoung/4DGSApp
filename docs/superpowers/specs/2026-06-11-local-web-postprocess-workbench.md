# Local Web Postprocess Workbench

Date: 2026-06-11

Status: MVP implementation approved. Updated architecture: deployable web UI
plus local worker.

Repository: `https://github.com/lintheyoung/rigcapture-local-web`

## Goal

Build a local-first web workbench for RigCapture post-processing.

The operator exports one `session_*.zip` from each iPhone, copies those ZIP files
to the Mac, opens a web UI, chooses processing parameters, and generates a paired
dataset suitable for 4DGS experiments.

Capture ZIP files must not be uploaded to a cloud backend. The heavy processing
must run in a local worker on the user's computer and use the user's local
`ffmpeg`.

## Why Web

The capture app should stay focused on reliable real-time recording. Heavy
post-processing is better on the Mac because it needs disk IO, ffmpeg, larger
previews, and iterative parameter tuning.

A web UI plus local worker gives us:

- clearer parameter controls than a command-line script;
- session health checks before processing;
- visible timing residual reports;
- sampled side-by-side frame previews;
- a repeatable export manifest for later training.
- a Vercel-deployable UI without sending private capture data to Vercel.

## Architecture

```text
RigCapture iPhone app
  -> session_*.zip per phone

Web UI, deployable to Vercel or served locally
  -> TanStack React UI
  -> talks to http://127.0.0.1:4317

Local worker on the user's computer
  -> Node.js HTTP API
  -> reads uploaded ZIPs from local staging
  -> uses local ffmpeg for video frame extraction
  -> writes paired dataset directory and ZIP locally
```

Recommended stack:

| Layer | Tool | Responsibility |
| --- | --- | --- |
| Web UI | TanStack React | Parameter UI, status pages, result report. |
| Client state | TanStack Query | Poll job status and refresh scan results. |
| Tables | TanStack Table | Session and residual report tables. |
| Forms | TanStack Form | Processing parameter form. |
| Local worker | Node.js | ZIP parsing, timestamp pairing, manifest writing, job API. |
| Media | local ffmpeg | Extract selected frames from `video.mp4`. |

## Local-Only Boundary

The deployed web UI is allowed to load from Vercel, but private capture files
must only be sent to the local worker:

```text
http://127.0.0.1:4317
```

The first version supports two input styles:

| Input Style | Description |
| --- | --- |
| Browser upload to worker | The user selects ZIP files in the web page. The browser sends them to `127.0.0.1`, not to Vercel. |
| Local folder path | Advanced/developer mode; the worker scans a local folder directly. |

The worker should bind to:

```text
127.0.0.1
```

The worker should restrict direct folder scanning to a configured capture
workspace root when possible, defaulting to:

```text
~/RigCaptureSessions
```

## Inputs

The workbench scans for two or more RigCapture session ZIP files.

Each ZIP should contain:

```text
session_xxx/
  video.mp4
  audio.m4a
  frames.jsonl
  frames.csv
  imu.jsonl
  camera_params.jsonl
  camera_params.csv
  depth_frames.jsonl
  device_capabilities.json
  session.json
  export_manifest.json
  README.md
```

The MVP primarily uses:

- `session.json`
- `frames.jsonl`
- `video.mp4`

Other files are validated and preserved for quality reporting.

## Processing Parameters

| Parameter | Default | Notes |
| --- | ---: | --- |
| Input source | uploaded ZIP set | User-selected ZIPs copied to local worker staging. |
| Output name | derived from input folder | Result directory and ZIP name. |
| Target FPS | `60` | Common exports: 30, 60, 120. |
| Drop initial seconds | `0.2` | Removes warmup/start gate edge effects. |
| Timeline mode | `reference-camera` | Best current mode for minimizing cross-camera deltas. |
| Reference camera | first sorted camera | User-selectable after scan. |
| Max residual ms | auto | Can be manually set to strict thresholds like 2 or 3 ms. |
| JPEG quality | `2` | ffmpeg `-q:v`; lower means higher quality. |
| Make ZIP | true | Output directory plus downloadable archive. |

## Outputs

```text
dataset_name/
  images/
    camera_00_xxxx/
      000000.jpg
      000001.jpg
    camera_01_yyyy/
      000000.jpg
      000001.jpg
  frame_pairs.csv
  dataset_manifest.json
  README.md

dataset_name.zip
```

`frame_pairs.csv` is the primary table for downstream processing. It records:

- target shared time;
- source frame ID per camera;
- selected frame shared time per camera;
- residual per camera;
- pair delta and spread in milliseconds;
- exported image paths.

`dataset_manifest.json` records:

- source ZIP paths;
- camera summaries;
- processing parameters;
- pair count;
- residual summary;
- output paths.

## Quality Report

The UI should show:

| Metric | Purpose |
| --- | --- |
| Source frame count | Detect incomplete recordings. |
| Actual FPS estimate | Confirm 120 fps capture stability. |
| Dropped frame estimate | Catch capture instability. |
| PeerClock status | Confirm shared software timeline. |
| Start slot ID | Confirm synchronized recording plan. |
| Pair count | Confirm usable training frames. |
| `pair_delta_ms` mean/p95/p99/max | Cross-camera timing quality. |
| `max_abs_residual_ms` mean/p95/p99/max | How far each selected frame is from the target time. |

The initial quality label can be:

| Label | Rule |
| --- | --- |
| `good` | p95 pair delta <= 3 ms and no failed source sessions. |
| `usable` | p95 pair delta <= 4.17 ms at 120 fps. |
| `review` | Higher residuals or warnings. |

## Future Extensions

The workbench should be designed so these can be added later without changing
the capture ZIP format:

- LED visual timecode detection from a user-selected ROI;
- audio chirp correlation from PCM or decoded audio;
- fitted global rig time model;
- residual-aware frame filtering;
- camera calibration import;
- COLMAP/4DGS-specific export formats;
- sampled side-by-side preview generation;
- train/validation split.

## MVP Scope

The first implementation should:

1. Start a local worker with `npx --yes --package github:lintheyoung/rigcapture-local-web rigcapture-local-worker`.
2. Let the browser upload multiple session ZIPs to `127.0.0.1`.
3. Summarize each ZIP without extracting the whole archive.
4. Let the user choose post-processing parameters.
5. Start a local job that pairs frames and calls local `ffmpeg`.
6. Poll job status from the UI.
7. Show `dataset_manifest.json` timing summary after completion.
8. Link to the output dataset directory and ZIP path.

The MVP deliberately does not include cloud upload, authentication, database
storage, or remote processing.

## User-Facing Startup

The intended user flow is:

```bash
brew install ffmpeg
npx --yes --package github:lintheyoung/rigcapture-local-web rigcapture-local-worker
```

Then open the web UI, either:

```text
http://127.0.0.1:3000
```

for local development, or a future deployed UI such as:

```text
https://rigcapture-web.vercel.app
```

The page checks `http://127.0.0.1:4317/health`. If the worker is offline, it
shows the startup command. If the worker is online, uploaded ZIPs are sent only
to the local worker.
