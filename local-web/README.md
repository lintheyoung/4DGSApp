# RigCapture Local Web Workbench

Local-first post-processing UI for RigCapture session ZIP files.

The web UI can be served locally or later deployed as a static/Vercel-facing UI,
but capture ZIP files are processed by a local worker on the user's computer.
The worker uses the user's local `ffmpeg`.

## Local Run

Install ffmpeg:

```bash
brew install ffmpeg
```

Start the worker:

```bash
cd local-web
npm run worker
```

Start the UI:

```bash
cd local-web
npm run dev
```

Open:

```text
http://127.0.0.1:3000
```

## Future User Flow

After pushing the repository to GitHub:

```bash
brew install ffmpeg
npx --yes --package github:lintheyoung/4DGSApp rigcapture-local-worker
```

After publishing the worker to npm:

```bash
npx rigcapture-local-worker
```

Then open the web UI and select multiple `session_*.zip` files. The browser
sends those ZIPs to:

```text
http://127.0.0.1:4317
```

It does not upload them to a cloud backend.

## Worker API

- `GET /health`
- `POST /uploads`
- `PUT /uploads/:uploadId/:fileName`
- `POST /scan`
- `POST /jobs`
- `GET /jobs`
- `GET /jobs/:jobId`
- `GET /jobs/:jobId/download`

## Output

Completed jobs write to the directory where the worker command was launched:

```text
./rigcapture_outputs/<output-name>/
./rigcapture_outputs/<output-name>.zip
```

Each dataset contains:

```text
images/<camera_id>/<pair_id>.jpg
frame_pairs.csv
dataset_manifest.json
README.md
```
