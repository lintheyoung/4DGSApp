# RigCapture Local Worker Install

The local worker runs RigCapture post-processing on the user's own computer. It
does not upload session ZIP files to a cloud backend.

## Requirements

- Node.js 22.12 or newer.
- Local `ffmpeg`.
- macOS command line `zip` and `unzip`.

Install ffmpeg on macOS:

```bash
brew install ffmpeg
```

## Run From GitHub

After this repository is pushed to GitHub, the worker can be started directly:

```bash
npx --yes --package github:<owner>/<repo> rigcapture-local-worker
```

For this repository name, the command will look like:

```bash
npx --yes --package github:lintheyoung/4DGSApp rigcapture-local-worker
```

If the package is later published to npm, the shorter command will be:

```bash
npx rigcapture-local-worker
```

The worker listens on:

```text
http://127.0.0.1:4317
```

## Output Location

By default, the worker writes outputs relative to the directory where the command
was launched:

```text
./rigcapture_outputs/
./.rigcapture-worker/uploads/
```

Run the command from the folder where you want output datasets to appear.

## Optional Environment Variables

```bash
RIGCAPTURE_WORKER_PORT=4317
RIGCAPTURE_WORKER_HOST=127.0.0.1
RIGCAPTURE_WORKSPACE_ROOT=/Users/me/Captures
RIGCAPTURE_UPLOAD_ROOT=/Users/me/Captures/.worker/uploads
RIGCAPTURE_OUTPUT_ROOT=/Users/me/Captures/outputs
```

`RIGCAPTURE_WORKSPACE_ROOT` limits direct folder scanning. Browser uploads do
not need direct folder scanning because files are sent to the local worker.

## Web UI

Open the RigCapture web UI and confirm it shows:

```text
Local worker online
```

Then select multiple `session_*.zip` files. The browser sends those files to
`127.0.0.1`, not to Vercel or another cloud backend.
