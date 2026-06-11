#!/usr/bin/env node
import { spawn, execFile } from "node:child_process";
import { createReadStream, createWriteStream } from "node:fs";
import { mkdir, readdir, readFile, rm, stat, writeFile, copyFile } from "node:fs/promises";
import http from "node:http";
import os from "node:os";
import path from "node:path";
import { pipeline } from "node:stream/promises";
import { fileURLToPath } from "node:url";

const WORKER_VERSION = "0.1.0";
const HOST = process.env.RIGCAPTURE_WORKER_HOST || "127.0.0.1";
const PORT = Number(process.env.RIGCAPTURE_WORKER_PORT || 4317);
const __dirname = path.dirname(fileURLToPath(import.meta.url));
const appRoot = path.resolve(__dirname, "..");
const repoRoot = path.resolve(appRoot, "..");
const launchRoot = process.cwd();
const workspaceRoot = path.resolve(process.env.RIGCAPTURE_WORKSPACE_ROOT || launchRoot);
const uploadRoot = path.resolve(process.env.RIGCAPTURE_UPLOAD_ROOT || path.join(launchRoot, ".rigcapture-worker", "uploads"));
const outputRoot = path.resolve(process.env.RIGCAPTURE_OUTPUT_ROOT || path.join(launchRoot, "rigcapture_outputs"));

const REQUIRED_FILES = [
  "session.json",
  "device_capabilities.json",
  "video.mp4",
  "audio.m4a",
  "frames.jsonl",
  "imu.jsonl",
  "camera_params.jsonl",
];

const jobs = new Map();

function commandPath(command) {
  return new Promise((resolve) => {
    const child = execFile("command", ["-v", command], { shell: true }, (error, stdout) => {
      resolve(error ? null : stdout.trim());
    });
    child.stdin?.end();
  });
}

function nowIso() {
  return new Date().toISOString();
}

function jobLog(job, message) {
  job.logs.push({ at: nowIso(), message });
  job.updatedAt = nowIso();
}

function jsonResponse(res, status, body) {
  const data = JSON.stringify(body, null, 2);
  res.writeHead(status, {
    "Content-Type": "application/json; charset=utf-8",
    "Content-Length": Buffer.byteLength(data),
  });
  res.end(data);
}

function errorResponse(res, status, message) {
  jsonResponse(res, status, { error: message });
}

async function readJsonBody(req) {
  const chunks = [];
  let total = 0;
  for await (const chunk of req) {
    total += chunk.length;
    if (total > 2 * 1024 * 1024) {
      throw new Error("request body is too large");
    }
    chunks.push(chunk);
  }
  if (chunks.length === 0) {
    return {};
  }
  return JSON.parse(Buffer.concat(chunks).toString("utf-8"));
}

function sanitizeFileName(fileName) {
  const baseName = path.basename(decodeURIComponent(fileName || ""));
  const cleaned = baseName.replace(/[^a-zA-Z0-9._-]/g, "_");
  if (!cleaned.toLowerCase().endsWith(".zip")) {
    throw new Error("uploaded file must be a .zip");
  }
  return cleaned || `session_${Date.now()}.zip`;
}

function sanitizeName(name) {
  return String(name || "rigcapture_dataset")
    .trim()
    .replace(/[^a-zA-Z0-9._-]/g, "_")
    .replace(/^_+|_+$/g, "")
    .slice(0, 80) || "rigcapture_dataset";
}

function assertInside(parent, child) {
  const resolvedParent = path.resolve(parent);
  const resolvedChild = path.resolve(child);
  if (resolvedChild !== resolvedParent && !resolvedChild.startsWith(resolvedParent + path.sep)) {
    throw new Error(`${resolvedChild} is outside allowed root ${resolvedParent}`);
  }
  return resolvedChild;
}

function numericValue(value) {
  return typeof value === "number" && Number.isFinite(value) ? value : null;
}

function integerValue(value) {
  return Number.isInteger(value) ? value : null;
}

function runExecFile(command, args, options = {}) {
  return new Promise((resolve, reject) => {
    execFile(command, args, { maxBuffer: options.maxBuffer || 64 * 1024 * 1024, cwd: options.cwd }, (error, stdout, stderr) => {
      if (error) {
        reject(new Error(`${command} ${args.join(" ")} failed: ${stderr || error.message}`));
        return;
      }
      resolve(stdout);
    });
  });
}

function runCommand(command, args, options = {}) {
  return new Promise((resolve, reject) => {
    const child = spawn(command, args, {
      cwd: options.cwd,
      stdio: ["ignore", "pipe", "pipe"],
    });
    let stderr = "";
    child.stdout.on("data", (chunk) => {
      const text = chunk.toString().trim();
      if (text && options.onLog) {
        options.onLog(text);
      }
    });
    child.stderr.on("data", (chunk) => {
      stderr += chunk.toString();
      const text = chunk.toString().trim();
      if (text && options.onLog) {
        options.onLog(text);
      }
    });
    child.on("error", reject);
    child.on("close", (code) => {
      if (code === 0) {
        resolve();
      } else {
        reject(new Error(`${command} ${args.join(" ")} failed with code ${code}: ${stderr}`));
      }
    });
  });
}

async function listZipMembers(zipPath) {
  const stdout = await runExecFile("unzip", ["-Z1", zipPath]);
  return stdout.split(/\r?\n/).filter(Boolean);
}

async function readZipMemberText(zipPath, member) {
  return runExecFile("unzip", ["-p", zipPath, member]);
}

function findMember(members, suffix) {
  const matches = members.filter((member) => member.endsWith(suffix));
  if (matches.length !== 1) {
    throw new Error(`expected exactly one ${suffix}, found ${matches.length}`);
  }
  return matches[0];
}

function optionalMember(members, suffix) {
  const matches = members.filter((member) => member.endsWith(suffix));
  return matches.length === 1 ? matches[0] : null;
}

function parseFramesJsonl(text, memberName) {
  const frames = [];
  const lines = text.split(/\r?\n/);
  for (let index = 0; index < lines.length; index += 1) {
    const line = lines[index].trim();
    if (!line) continue;
    const row = JSON.parse(line);
    const frameId = integerValue(row.frame_id);
    const syncTimeSeconds = numericValue(row.sync_time_from_start_seconds);
    if (frameId === null || syncTimeSeconds === null) {
      throw new Error(`${memberName}:${index + 1}: frame_id and sync_time_from_start_seconds are required`);
    }
    frames.push({
      frameId,
      syncTimeSeconds,
      ptsSeconds: numericValue(row.pts_seconds),
      hostTimeSeconds: numericValue(row.host_time_seconds),
      peerclockTimeNs: integerValue(row.peerclock_time_ns),
    });
  }
  frames.sort((a, b) => a.syncTimeSeconds - b.syncTimeSeconds || a.frameId - b.frameId);
  return frames;
}

function actualFpsEstimate(frames) {
  if (frames.length < 2) return null;
  const duration = frames.at(-1).syncTimeSeconds - frames[0].syncTimeSeconds;
  return duration > 0 ? (frames.length - 1) / duration : null;
}

function median(values) {
  if (!values.length) return null;
  const ordered = [...values].sort((a, b) => a - b);
  const mid = Math.floor(ordered.length / 2);
  return ordered.length % 2 === 0 ? (ordered[mid - 1] + ordered[mid]) / 2 : ordered[mid];
}

function medianFrameIntervalSeconds(frames) {
  const intervals = [];
  for (let index = 1; index < frames.length; index += 1) {
    const interval = frames[index].syncTimeSeconds - frames[index - 1].syncTimeSeconds;
    if (interval > 0) intervals.push(interval);
  }
  return median(intervals);
}

async function summarizeZip(zipPath, index = 0, includeFrames = true) {
  const members = await listZipMembers(zipPath);
  const missingFiles = REQUIRED_FILES.filter((name) => !members.some((member) => member.endsWith(`/${name}`)));
  const sessionMember = findMember(members, "/session.json");
  const framesMember = findMember(members, "/frames.jsonl");
  const videoMember = findMember(members, "/video.mp4");
  const session = JSON.parse(await readZipMemberText(zipPath, sessionMember));
  const frames = includeFrames ? parseFramesJsonl(await readZipMemberText(zipPath, framesMember), framesMember) : [];
  const sessionId = String(session.session_id || path.basename(path.dirname(sessionMember)) || path.basename(zipPath, ".zip"));
  const suffix = sessionId.split("_").at(-1) || String(index).padStart(2, "0");
  const cameraId = `camera_${String(index).padStart(2, "0")}_${suffix}`;
  const interval = includeFrames ? medianFrameIntervalSeconds(frames) : null;

  return {
    cameraId,
    zipPath,
    zipName: path.basename(zipPath),
    sessionId,
    session,
    sourceRoot: sessionMember.split("/")[0],
    videoMember,
    frames,
    summary: {
      camera_id: cameraId,
      zip_name: path.basename(zipPath),
      zip_path: zipPath,
      session_id: sessionId,
      missing_files: missingFiles,
      source_frame_count: frames.length,
      first_sync_time_seconds: frames[0]?.syncTimeSeconds ?? null,
      last_sync_time_seconds: frames.at(-1)?.syncTimeSeconds ?? null,
      median_frame_interval_ms: interval === null ? null : interval * 1000,
      actual_fps_estimate: includeFrames ? actualFpsEstimate(frames) : null,
      selected_format: typeof session.selected_format === "object" ? session.selected_format : null,
      recording_stats: typeof session.recording_stats === "object" ? session.recording_stats : null,
      sync: typeof session.sync === "object" ? session.sync : null,
      status: session.status || null,
      warnings: Array.isArray(session.warnings) ? session.warnings : [],
    },
  };
}

async function zipPathsForInput(body) {
  if (body.uploadId) {
    const uploadDir = assertInside(uploadRoot, path.join(uploadRoot, String(body.uploadId)));
    const names = await readdir(uploadDir);
    return names.filter((name) => name.toLowerCase().endsWith(".zip")).sort().map((name) => path.join(uploadDir, name));
  }
  if (Array.isArray(body.zipPaths) && body.zipPaths.length > 0) {
    return body.zipPaths.map((zipPath) => assertInside(workspaceRoot, zipPath));
  }
  if (body.inputDir) {
    const inputDir = assertInside(workspaceRoot, body.inputDir);
    const names = await readdir(inputDir);
    return names.filter((name) => name.toLowerCase().endsWith(".zip")).sort().map((name) => path.join(inputDir, name));
  }
  throw new Error("uploadId, zipPaths, or inputDir is required");
}

async function scanInput(body) {
  const zipPaths = await zipPathsForInput(body);
  if (zipPaths.length < 2) {
    throw new Error(`expected at least two session ZIPs, found ${zipPaths.length}`);
  }
  const sources = [];
  for (let index = 0; index < zipPaths.length; index += 1) {
    sources.push(await summarizeZip(zipPaths[index], index, true));
  }
  return {
    source: body.uploadId ? "upload" : body.inputDir ? "directory" : "zipPaths",
    uploadId: body.uploadId || null,
    inputDir: body.inputDir || null,
    zip_count: zipPaths.length,
    sessions: sources.map((source) => source.summary),
  };
}

function nearestFrame(track, targetTimeSeconds) {
  let low = 0;
  let high = track.length;
  while (low < high) {
    const mid = Math.floor((low + high) / 2);
    if (track[mid].syncTimeSeconds < targetTimeSeconds) {
      low = mid + 1;
    } else {
      high = mid;
    }
  }
  const candidates = [];
  if (low > 0) candidates.push(track[low - 1]);
  if (low < track.length) candidates.push(track[low]);
  return candidates.sort((a, b) => {
    const delta = Math.abs(a.syncTimeSeconds - targetTimeSeconds) - Math.abs(b.syncTimeSeconds - targetTimeSeconds);
    return delta || a.frameId - b.frameId;
  })[0];
}

function percentile(values, pct) {
  if (!values.length) return null;
  if (values.length === 1) return values[0];
  const ordered = [...values].sort((a, b) => a - b);
  const position = (ordered.length - 1) * pct;
  const lower = Math.floor(position);
  const upper = Math.ceil(position);
  if (lower === upper) return ordered[lower];
  const fraction = position - lower;
  return ordered[lower] * (1 - fraction) + ordered[upper] * fraction;
}

function computedResidualThresholdMs(sources, targetFps) {
  const halfTargetPeriodMs = 1000 / targetFps / 2;
  const halfSourcePeriods = sources
    .map((source) => medianFrameIntervalSeconds(source.frames))
    .filter((value) => value !== null)
    .map((value) => (value * 1000) / 2);
  return halfSourcePeriods.length ? Math.min(halfTargetPeriodMs, Math.max(...halfSourcePeriods) + 1) : halfTargetPeriodMs;
}

function targetGridRows(cameraTracks, targetFps, dropInitialSeconds, maxResidualMs) {
  const cameraIds = Object.keys(cameraTracks).sort();
  const commonEndSeconds = Math.min(...cameraIds.map((id) => cameraTracks[id].at(-1).syncTimeSeconds));
  const period = 1 / targetFps;
  const count = Math.max(0, Math.round((commonEndSeconds - dropInitialSeconds) / period));
  const rows = [];
  for (let index = 0; index <= count; index += 1) {
    const row = buildPairRow(rows.length, dropInitialSeconds + index * period, cameraTracks, cameraIds, null, null, maxResidualMs);
    if (row) rows.push(row);
  }
  return rows;
}

function referenceCameraRows(cameraTracks, targetFps, dropInitialSeconds, referenceCameraId, maxResidualMs) {
  const cameraIds = Object.keys(cameraTracks).sort();
  const referenceId = referenceCameraId || cameraIds[0];
  if (!cameraTracks[referenceId]) {
    throw new Error(`reference camera ${referenceId} is not available`);
  }
  const referenceTrack = cameraTracks[referenceId].filter((sample) => sample.syncTimeSeconds >= dropInitialSeconds);
  if (!referenceTrack.length) {
    throw new Error(`${referenceId} has no frames after drop_initial_seconds`);
  }
  const sourceFps = 1 / medianFrameIntervalSeconds(referenceTrack);
  const step = Math.max(1, Math.round(sourceFps / targetFps));
  const rows = [];
  for (const referenceSample of referenceTrack.filter((_, index) => index % step === 0)) {
    const row = buildPairRow(rows.length, referenceSample.syncTimeSeconds, cameraTracks, cameraIds, referenceId, referenceSample, maxResidualMs);
    if (row) rows.push(row);
  }
  return rows;
}

function buildPairRow(pairId, targetTimeSeconds, cameraTracks, cameraIds, referenceCameraId, referenceSample, maxResidualMs) {
  const selected = {};
  const residualsMs = [];
  for (const cameraId of cameraIds) {
    const sample = cameraId === referenceCameraId ? referenceSample : nearestFrame(cameraTracks[cameraId], targetTimeSeconds);
    const residualMs = (sample.syncTimeSeconds - targetTimeSeconds) * 1000;
    selected[cameraId] = sample;
    residualsMs.push(residualMs);
  }
  if (maxResidualMs !== null && maxResidualMs !== undefined && residualsMs.some((value) => Math.abs(value) > maxResidualMs)) {
    return null;
  }
  const syncTimes = Object.values(selected).map((sample) => sample.syncTimeSeconds);
  const row = {
    pair_id: pairId,
    target_time_seconds: targetTimeSeconds,
    pair_delta_ms: cameraIds.length === 2
      ? (selected[cameraIds[1]].syncTimeSeconds - selected[cameraIds[0]].syncTimeSeconds) * 1000
      : (Math.max(...syncTimes) - Math.min(...syncTimes)) * 1000,
    pair_spread_ms: (Math.max(...syncTimes) - Math.min(...syncTimes)) * 1000,
    max_abs_residual_ms: Math.max(...residualsMs.map(Math.abs)),
  };
  if (referenceCameraId) {
    row.reference_camera_id = referenceCameraId;
    row.reference_frame_id = referenceSample.frameId;
  }
  for (const cameraId of cameraIds) {
    const sample = selected[cameraId];
    row[`${cameraId}_frame_id`] = sample.frameId;
    row[`${cameraId}_sync_time_seconds`] = sample.syncTimeSeconds;
    row[`${cameraId}_residual_ms`] = (sample.syncTimeSeconds - targetTimeSeconds) * 1000;
    row[`${cameraId}_image`] = `images/${cameraId}/${String(pairId).padStart(6, "0")}.jpg`;
  }
  return row;
}

function residualSummary(rows) {
  const pairDeltas = rows.map((row) => Math.abs(Number(row.pair_delta_ms)));
  const maxResiduals = rows.map((row) => Number(row.max_abs_residual_ms));
  const mean = (values) => values.length ? values.reduce((sum, value) => sum + value, 0) / values.length : null;
  return {
    pair_count: rows.length,
    pair_delta_ms: {
      mean_abs: mean(pairDeltas),
      max_abs: pairDeltas.length ? Math.max(...pairDeltas) : null,
      p95_abs: percentile(pairDeltas, 0.95),
      p99_abs: percentile(pairDeltas, 0.99),
    },
    max_abs_residual_ms: {
      mean: mean(maxResiduals),
      max: maxResiduals.length ? Math.max(...maxResiduals) : null,
      p95: percentile(maxResiduals, 0.95),
      p99: percentile(maxResiduals, 0.99),
    },
  };
}

function csvCell(value) {
  if (value === null || value === undefined) return "";
  const text = String(value);
  return /[",\n\r]/.test(text) ? `"${text.replace(/"/g, '""')}"` : text;
}

async function writeCsv(filePath, rows) {
  if (!rows.length) {
    await writeFile(filePath, "", "utf-8");
    return;
  }
  const headers = Object.keys(rows[0]);
  const lines = [headers.join(",")];
  for (const row of rows) {
    lines.push(headers.map((header) => csvCell(row[header])).join(","));
  }
  await writeFile(filePath, `${lines.join("\n")}\n`, "utf-8");
}

async function extractZipMemberToFile(zipPath, member, destination) {
  const child = spawn("unzip", ["-p", zipPath, member], { stdio: ["ignore", "pipe", "pipe"] });
  let stderr = "";
  child.stderr.on("data", (chunk) => {
    stderr += chunk.toString();
  });
  const exitPromise = new Promise((resolve, reject) => {
    child.on("error", reject);
    child.on("close", (code) => {
      code === 0 ? resolve() : reject(new Error(`unzip failed for ${member}: ${stderr}`));
    });
  });
  await Promise.all([
    pipeline(child.stdout, createWriteStream(destination)),
    exitPromise,
  ]);
}

function extractedFramePath(framesDir, frameId) {
  return path.join(framesDir, `${String(frameId + 1).padStart(6, "0")}.jpg`);
}

async function copySelectedImages(outputDir, sources, rows, imageQuality, job) {
  const tempRoot = await fsTempDir("rigcapture_pairs_");
  try {
    for (const source of sources) {
      jobLog(job, `extracting video for ${source.cameraId}`);
      const sourceTemp = path.join(tempRoot, source.cameraId);
      const framesDir = path.join(sourceTemp, "frames");
      await mkdir(framesDir, { recursive: true });
      const videoPath = path.join(sourceTemp, "video.mp4");
      await extractZipMemberToFile(source.zipPath, source.videoMember, videoPath);
      await runCommand("ffmpeg", [
        "-hide_banner",
        "-loglevel",
        "error",
        "-i",
        videoPath,
        "-q:v",
        String(imageQuality),
        path.join(framesDir, "%06d.jpg"),
      ], { onLog: (line) => jobLog(job, line) });

      const cameraOutputDir = path.join(outputDir, "images", source.cameraId);
      await mkdir(cameraOutputDir, { recursive: true });
      for (const row of rows) {
        const frameId = Number(row[`${source.cameraId}_frame_id`]);
        const sourceImage = extractedFramePath(framesDir, frameId);
        const destination = path.join(outputDir, row[`${source.cameraId}_image`]);
        await copyFile(sourceImage, destination);
      }
      await rm(sourceTemp, { recursive: true, force: true });
    }
  } finally {
    await rm(tempRoot, { recursive: true, force: true });
  }
}

async function fsTempDir(prefix) {
  const dir = path.join(os.tmpdir(), `${prefix}${Date.now()}_${Math.random().toString(16).slice(2)}`);
  await mkdir(dir, { recursive: true });
  return dir;
}

function sourceCameraSummary(source) {
  const interval = medianFrameIntervalSeconds(source.frames);
  return {
    ...source.summary,
    median_frame_interval_ms: interval === null ? null : interval * 1000,
    actual_fps_estimate: actualFpsEstimate(source.frames),
  };
}

async function writeReadme(filePath, manifest) {
  const cameraLines = manifest.cameras
    .map((camera) => `- \`${camera.camera_id}\` from \`${camera.zip_path}\`: ${camera.source_frame_count} source frames`)
    .join("\n");
  const text = `# RigCapture Paired Dataset

This dataset was generated locally by RigCapture Local Worker.

## Processing

- Dropped the initial \`${manifest.drop_initial_seconds.toFixed(3)}\` seconds from the shared timeline.
- Built a \`${manifest.target_fps}\` fps target timeline using \`${manifest.timeline_mode}\` mode.
- Selected the nearest recorded frame from every camera for each target time.
- Exported selected frames into per-camera image folders.
- Wrote timing residuals into \`frame_pairs.csv\`.

## Cameras

${cameraLines}

## Files

- \`images/<camera_id>/<pair_id>.jpg\`: selected video frames.
- \`frame_pairs.csv\`: target time, source frame id, source sync time, residual, and image path for every pair.
- \`dataset_manifest.json\`: machine-readable export settings, source sessions, and timing summary.

## Notes

- Original session ZIP files are not modified.
- \`pair_delta_ms\` is signed for two-camera exports: camera 01 time minus camera 00 time.
- \`pair_spread_ms\` is the unsigned spread between selected camera frame times for a pair.
- \`max_abs_residual_ms\` is the largest distance from the target time among cameras.
`;
  await writeFile(filePath, text, "utf-8");
}

async function exportDataset(body, job) {
  const targetFps = Number(body.targetFps || 60);
  const dropInitialSeconds = Number(body.dropInitialSeconds ?? 0.2);
  const timelineMode = body.timelineMode || "reference-camera";
  const imageQuality = Number(body.imageQuality || 2);
  if (!Number.isFinite(targetFps) || targetFps <= 0) throw new Error("targetFps must be positive");
  if (!Number.isFinite(dropInitialSeconds) || dropInitialSeconds < 0) throw new Error("dropInitialSeconds must be non-negative");

  jobLog(job, "loading source sessions");
  const zipPaths = await zipPathsForInput(body);
  const sources = [];
  for (let index = 0; index < zipPaths.length; index += 1) {
    sources.push(await summarizeZip(zipPaths[index], index, true));
  }
  if (sources.length < 2) throw new Error("at least two source sessions are required");

  const thresholdMs = body.maxResidualMs === null || body.maxResidualMs === undefined || body.maxResidualMs === ""
    ? computedResidualThresholdMs(sources, targetFps)
    : Number(body.maxResidualMs);
  const cameraTracks = Object.fromEntries(sources.map((source) => [source.cameraId, source.frames]));
  jobLog(job, `pairing frames with ${timelineMode}, target ${targetFps} fps, residual <= ${thresholdMs.toFixed(3)} ms`);
  const rows = timelineMode === "target-grid"
    ? targetGridRows(cameraTracks, targetFps, dropInitialSeconds, thresholdMs)
    : referenceCameraRows(cameraTracks, targetFps, dropInitialSeconds, body.referenceCameraId || null, thresholdMs);
  if (!rows.length) throw new Error("no paired frames matched the requested parameters");

  const outputName = sanitizeName(body.outputName || `rigcapture_dataset_${job.id}`);
  const outputDir = assertInside(outputRoot, path.join(outputRoot, outputName));
  await rm(outputDir, { recursive: true, force: true });
  await mkdir(outputDir, { recursive: true });

  jobLog(job, `copying ${rows.length} paired frames per camera`);
  await copySelectedImages(outputDir, sources, rows, imageQuality, job);
  await writeCsv(path.join(outputDir, "frame_pairs.csv"), rows);

  const manifest = {
    schema_version: 1,
    dataset_type: "rigcapture_paired_nearest_frame_dataset",
    generated_by: "rigcapture-local-worker",
    worker_version: WORKER_VERSION,
    target_fps: targetFps,
    drop_initial_seconds: dropInitialSeconds,
    max_residual_ms: thresholdMs,
    timeline_mode: timelineMode,
    reference_camera_id: rows[0].reference_camera_id || null,
    upload_id: body.uploadId || null,
    output_dir: outputDir,
    pair_count: rows.length,
    target_time_start_seconds: rows[0].target_time_seconds,
    target_time_end_seconds: rows.at(-1).target_time_seconds,
    cameras: sources.map(sourceCameraSummary),
    timing_summary: residualSummary(rows),
    files: {
      frame_pairs: "frame_pairs.csv",
      images: "images/<camera_id>/<pair_id>.jpg",
      readme: "README.md",
    },
  };
  await writeFile(path.join(outputDir, "dataset_manifest.json"), `${JSON.stringify(manifest, null, 2)}\n`, "utf-8");
  await writeReadme(path.join(outputDir, "README.md"), manifest);

  if (body.makeZip !== false) {
    const zipPath = `${outputDir}.zip`;
    await rm(zipPath, { force: true });
    jobLog(job, "creating dataset ZIP");
    await runCommand("zip", ["-qr", zipPath, path.basename(outputDir)], {
      cwd: path.dirname(outputDir),
      onLog: (line) => jobLog(job, line),
    });
    manifest.zip_path = zipPath;
    await writeFile(path.join(outputDir, "dataset_manifest.json"), `${JSON.stringify(manifest, null, 2)}\n`, "utf-8");
  }

  return manifest;
}

function createJob(body) {
  const id = `${Date.now().toString(36)}_${Math.random().toString(16).slice(2, 8)}`;
  const job = {
    id,
    status: "queued",
    createdAt: nowIso(),
    updatedAt: nowIso(),
    request: body,
    logs: [],
    manifest: null,
    error: null,
  };
  jobs.set(id, job);
  setTimeout(async () => {
    job.status = "running";
    job.updatedAt = nowIso();
    try {
      job.manifest = await exportDataset(body, job);
      job.status = "completed";
      jobLog(job, "completed");
    } catch (error) {
      job.status = "failed";
      job.error = error instanceof Error ? error.message : String(error);
      jobLog(job, `failed: ${job.error}`);
    }
  }, 0);
  return job;
}

async function route(req, res) {
  const url = new URL(req.url, `http://${req.headers.host || `${HOST}:${PORT}`}`);
  if (req.method === "GET" && url.pathname === "/health") {
    jsonResponse(res, 200, {
      ok: true,
      version: WORKER_VERSION,
      ffmpeg: await commandPath("ffmpeg"),
      unzip: await commandPath("unzip"),
      zip: await commandPath("zip"),
      workspaceRoot,
      uploadRoot,
      outputRoot,
    });
    return;
  }

  if (req.method === "POST" && url.pathname === "/uploads") {
    const uploadId = `${Date.now().toString(36)}_${Math.random().toString(16).slice(2, 8)}`;
    const uploadDir = assertInside(uploadRoot, path.join(uploadRoot, uploadId));
    await mkdir(uploadDir, { recursive: true });
    jsonResponse(res, 200, { uploadId, uploadDir });
    return;
  }

  const uploadMatch = url.pathname.match(/^\/uploads\/([^/]+)\/(.+)$/);
  if (req.method === "PUT" && uploadMatch) {
    const uploadId = uploadMatch[1];
    const fileName = sanitizeFileName(uploadMatch[2]);
    const uploadDir = assertInside(uploadRoot, path.join(uploadRoot, uploadId));
    await mkdir(uploadDir, { recursive: true });
    const destination = assertInside(uploadDir, path.join(uploadDir, fileName));
    await pipeline(req, createWriteStream(destination));
    const fileStat = await stat(destination);
    jsonResponse(res, 200, { uploadId, fileName, path: destination, bytes: fileStat.size });
    return;
  }

  if (req.method === "POST" && url.pathname === "/scan") {
    const body = await readJsonBody(req);
    jsonResponse(res, 200, await scanInput(body));
    return;
  }

  if (req.method === "POST" && url.pathname === "/jobs") {
    const body = await readJsonBody(req);
    const job = createJob(body);
    jsonResponse(res, 200, job);
    return;
  }

  if (req.method === "GET" && url.pathname === "/jobs") {
    jsonResponse(res, 200, { jobs: [...jobs.values()].map(publicJob) });
    return;
  }

  const jobDownloadMatch = url.pathname.match(/^\/jobs\/([^/]+)\/download$/);
  if (req.method === "GET" && jobDownloadMatch) {
    const job = jobs.get(jobDownloadMatch[1]);
    if (!job || job.status !== "completed" || !job.manifest?.zip_path) {
      errorResponse(res, 404, "completed job ZIP not found");
      return;
    }
    const zipPath = assertInside(outputRoot, job.manifest.zip_path);
    res.writeHead(200, {
      "Content-Type": "application/zip",
      "Content-Disposition": `attachment; filename="${path.basename(zipPath)}"`,
    });
    createReadStream(zipPath).pipe(res);
    return;
  }

  const jobMatch = url.pathname.match(/^\/jobs\/([^/]+)$/);
  if (req.method === "GET" && jobMatch) {
    const job = jobs.get(jobMatch[1]);
    if (!job) {
      errorResponse(res, 404, "job not found");
      return;
    }
    jsonResponse(res, 200, publicJob(job));
    return;
  }

  errorResponse(res, 404, "not found");
}

function publicJob(job) {
  return {
    id: job.id,
    status: job.status,
    createdAt: job.createdAt,
    updatedAt: job.updatedAt,
    request: job.request,
    logs: job.logs,
    manifest: job.manifest,
    error: job.error,
  };
}

async function main() {
  await mkdir(uploadRoot, { recursive: true });
  await mkdir(outputRoot, { recursive: true });
  const server = http.createServer(async (req, res) => {
    res.setHeader("Access-Control-Allow-Origin", "*");
    res.setHeader("Access-Control-Allow-Methods", "GET,POST,PUT,OPTIONS");
    res.setHeader("Access-Control-Allow-Headers", "Content-Type,X-File-Name");
    if (req.method === "OPTIONS") {
      res.writeHead(204);
      res.end();
      return;
    }
    try {
      await route(req, res);
    } catch (error) {
      errorResponse(res, 500, error instanceof Error ? error.message : String(error));
    }
  });
  server.listen(PORT, HOST, () => {
    console.log(`RigCapture local worker ${WORKER_VERSION}`);
    console.log(`Listening on http://${HOST}:${PORT}`);
    console.log(`Workspace root: ${workspaceRoot}`);
    console.log(`Upload root: ${uploadRoot}`);
    console.log(`Output root: ${outputRoot}`);
  });
}

main().catch((error) => {
  console.error(error);
  process.exit(1);
});
