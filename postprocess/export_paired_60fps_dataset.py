#!/usr/bin/env python3
from __future__ import annotations

import argparse
import bisect
import csv
import json
import math
import shutil
import statistics
import subprocess
import tempfile
import zipfile
from dataclasses import dataclass
from pathlib import Path
from typing import Any


DEFAULT_TARGET_FPS = 60
DEFAULT_DROP_INITIAL_SECONDS = 0.2


@dataclass(frozen=True)
class FrameSample:
    frame_id: int
    sync_time_seconds: float
    pts_seconds: float | None = None
    host_time_seconds: float | None = None
    peerclock_time_ns: int | None = None


@dataclass(frozen=True)
class SourceSession:
    camera_id: str
    zip_path: Path
    session_id: str
    session: dict[str, Any]
    frames: list[FrameSample]
    video_member: str
    source_root: str


def numeric_value(value: Any) -> float | None:
    if isinstance(value, bool) or not isinstance(value, (int, float)):
        return None
    number = float(value)
    return number if math.isfinite(number) else None


def integer_value(value: Any) -> int | None:
    if isinstance(value, bool) or not isinstance(value, int):
        return None
    return value


def target_times(start_seconds: float, end_seconds: float, target_fps: float) -> list[float]:
    if target_fps <= 0:
        raise ValueError("target_fps must be positive")
    if end_seconds < start_seconds:
        return []

    period = 1.0 / target_fps
    last_index = int(round((end_seconds - start_seconds) / period))
    return [start_seconds + index * period for index in range(last_index + 1)]


def nearest_frame(track: list[FrameSample], target_time_seconds: float) -> FrameSample:
    if not track:
        raise ValueError("cannot choose a nearest frame from an empty track")

    times = [sample.sync_time_seconds for sample in track]
    insertion_index = bisect.bisect_left(times, target_time_seconds)
    candidates: list[FrameSample] = []
    if insertion_index > 0:
        candidates.append(track[insertion_index - 1])
    if insertion_index < len(track):
        candidates.append(track[insertion_index])

    return min(
        candidates,
        key=lambda sample: (
            abs(sample.sync_time_seconds - target_time_seconds),
            sample.frame_id,
        ),
    )


def median_interval_seconds(track: list[FrameSample]) -> float | None:
    if len(track) < 2:
        return None
    intervals = [
        later.sync_time_seconds - earlier.sync_time_seconds
        for earlier, later in zip(track, track[1:])
        if later.sync_time_seconds > earlier.sync_time_seconds
    ]
    return statistics.median(intervals) if intervals else None


def build_pair_rows(
    camera_tracks: dict[str, list[FrameSample]],
    target_fps: float,
    drop_initial_seconds: float,
    max_residual_ms: float | None = None,
) -> list[dict[str, Any]]:
    if len(camera_tracks) < 2:
        raise ValueError("at least two camera tracks are required")
    if target_fps <= 0:
        raise ValueError("target_fps must be positive")

    sorted_camera_ids = sorted(camera_tracks)
    for camera_id in sorted_camera_ids:
        if not camera_tracks[camera_id]:
            raise ValueError(f"{camera_id} has no frames")

    common_end_seconds = min(camera_tracks[camera_id][-1].sync_time_seconds for camera_id in sorted_camera_ids)
    rows: list[dict[str, Any]] = []
    for pair_id, target_time_seconds in enumerate(
        target_times(drop_initial_seconds, common_end_seconds, target_fps)
    ):
        selected: dict[str, FrameSample] = {}
        residuals_ms: list[float] = []

        for camera_id in sorted_camera_ids:
            sample = nearest_frame(camera_tracks[camera_id], target_time_seconds)
            residual_ms = (sample.sync_time_seconds - target_time_seconds) * 1000.0
            selected[camera_id] = sample
            residuals_ms.append(residual_ms)

        if max_residual_ms is not None and any(abs(value) > max_residual_ms for value in residuals_ms):
            continue

        sync_times = [sample.sync_time_seconds for sample in selected.values()]
        pair_delta_ms = (
            (selected[sorted_camera_ids[1]].sync_time_seconds - selected[sorted_camera_ids[0]].sync_time_seconds)
            * 1000.0
            if len(sorted_camera_ids) == 2
            else (max(sync_times) - min(sync_times)) * 1000.0
        )
        row: dict[str, Any] = {
            "pair_id": len(rows),
            "target_time_seconds": target_time_seconds,
            "pair_delta_ms": pair_delta_ms,
            "pair_spread_ms": (max(sync_times) - min(sync_times)) * 1000.0,
            "max_abs_residual_ms": max(abs(value) for value in residuals_ms),
        }

        for camera_id in sorted_camera_ids:
            sample = selected[camera_id]
            row[f"{camera_id}_frame_id"] = sample.frame_id
            row[f"{camera_id}_sync_time_seconds"] = sample.sync_time_seconds
            row[f"{camera_id}_residual_ms"] = (sample.sync_time_seconds - target_time_seconds) * 1000.0
            row[f"{camera_id}_image"] = f"images/{camera_id}/{row['pair_id']:06d}.jpg"

        rows.append(row)

    return rows


def build_reference_pair_rows(
    camera_tracks: dict[str, list[FrameSample]],
    target_fps: float,
    drop_initial_seconds: float,
    source_fps: float | None = None,
    reference_camera_id: str | None = None,
    max_residual_ms: float | None = None,
) -> list[dict[str, Any]]:
    if len(camera_tracks) < 2:
        raise ValueError("at least two camera tracks are required")
    if target_fps <= 0:
        raise ValueError("target_fps must be positive")

    sorted_camera_ids = sorted(camera_tracks)
    reference_id = reference_camera_id or sorted_camera_ids[0]
    if reference_id not in camera_tracks:
        raise ValueError(f"reference camera {reference_id} is not in camera_tracks")

    reference_track = [sample for sample in camera_tracks[reference_id] if sample.sync_time_seconds >= drop_initial_seconds]
    if not reference_track:
        raise ValueError(f"{reference_id} has no frames after drop_initial_seconds")

    if source_fps is None:
        interval = median_interval_seconds(reference_track)
        if interval is None:
            raise ValueError("source_fps is required when the reference track has fewer than two frames")
        source_fps = 1.0 / interval
    step = max(1, int(round(source_fps / target_fps)))

    rows: list[dict[str, Any]] = []
    for reference_sample in reference_track[::step]:
        target_time_seconds = reference_sample.sync_time_seconds
        selected: dict[str, FrameSample] = {}
        residuals_ms: list[float] = []

        for camera_id in sorted_camera_ids:
            sample = reference_sample if camera_id == reference_id else nearest_frame(camera_tracks[camera_id], target_time_seconds)
            residual_ms = (sample.sync_time_seconds - target_time_seconds) * 1000.0
            selected[camera_id] = sample
            residuals_ms.append(residual_ms)

        if max_residual_ms is not None and any(abs(value) > max_residual_ms for value in residuals_ms):
            continue

        sync_times = [sample.sync_time_seconds for sample in selected.values()]
        pair_delta_ms = (
            (selected[sorted_camera_ids[1]].sync_time_seconds - selected[sorted_camera_ids[0]].sync_time_seconds)
            * 1000.0
            if len(sorted_camera_ids) == 2
            else (max(sync_times) - min(sync_times)) * 1000.0
        )
        row: dict[str, Any] = {
            "pair_id": len(rows),
            "target_time_seconds": target_time_seconds,
            "reference_camera_id": reference_id,
            "reference_frame_id": reference_sample.frame_id,
            "pair_delta_ms": pair_delta_ms,
            "pair_spread_ms": (max(sync_times) - min(sync_times)) * 1000.0,
            "max_abs_residual_ms": max(abs(value) for value in residuals_ms),
        }

        for camera_id in sorted_camera_ids:
            sample = selected[camera_id]
            row[f"{camera_id}_frame_id"] = sample.frame_id
            row[f"{camera_id}_sync_time_seconds"] = sample.sync_time_seconds
            row[f"{camera_id}_residual_ms"] = (sample.sync_time_seconds - target_time_seconds) * 1000.0
            row[f"{camera_id}_image"] = f"images/{camera_id}/{row['pair_id']:06d}.jpg"

        rows.append(row)

    return rows


def read_json_from_zip(zip_file: zipfile.ZipFile, suffix: str) -> tuple[dict[str, Any], str]:
    matches = [name for name in zip_file.namelist() if name.endswith(suffix)]
    if len(matches) != 1:
        raise ValueError(f"expected exactly one {suffix} in {zip_file.filename}, found {len(matches)}")
    data = json.loads(zip_file.read(matches[0]).decode("utf-8"))
    if not isinstance(data, dict):
        raise ValueError(f"{matches[0]} must contain a JSON object")
    return data, matches[0]


def read_frames_from_zip(zip_file: zipfile.ZipFile) -> tuple[list[FrameSample], str]:
    matches = [name for name in zip_file.namelist() if name.endswith("/frames.jsonl")]
    if len(matches) != 1:
        raise ValueError(f"expected exactly one frames.jsonl in {zip_file.filename}, found {len(matches)}")

    frames: list[FrameSample] = []
    with zip_file.open(matches[0]) as file:
        for line_number, raw_line in enumerate(file, start=1):
            line = raw_line.decode("utf-8").strip()
            if not line:
                continue
            row = json.loads(line)
            if not isinstance(row, dict):
                raise ValueError(f"{matches[0]}:{line_number}: frame record must be a JSON object")
            frame_id = integer_value(row.get("frame_id"))
            sync_time_seconds = numeric_value(row.get("sync_time_from_start_seconds"))
            if frame_id is None or sync_time_seconds is None:
                raise ValueError(
                    f"{matches[0]}:{line_number}: frame_id and sync_time_from_start_seconds are required"
                )

            frames.append(
                FrameSample(
                    frame_id=frame_id,
                    sync_time_seconds=sync_time_seconds,
                    pts_seconds=numeric_value(row.get("pts_seconds")),
                    host_time_seconds=numeric_value(row.get("host_time_seconds")),
                    peerclock_time_ns=integer_value(row.get("peerclock_time_ns")),
                )
            )

    frames.sort(key=lambda sample: sample.sync_time_seconds)
    return frames, matches[0]


def camera_id_for_zip(index: int, zip_path: Path, session: dict[str, Any]) -> str:
    session_id = str(session.get("session_id") or zip_path.stem)
    suffix = session_id.rsplit("_", 1)[-1]
    return f"camera_{index:02d}_{suffix}"


def source_root_for_member(member: str) -> str:
    parts = member.split("/")
    return parts[0] if len(parts) > 1 else ""


def load_source_session(index: int, zip_path: Path) -> SourceSession:
    with zipfile.ZipFile(zip_path) as zip_file:
        session, session_member = read_json_from_zip(zip_file, "/session.json")
        frames, _ = read_frames_from_zip(zip_file)
        video_matches = [name for name in zip_file.namelist() if name.endswith("/video.mp4")]
        if len(video_matches) != 1:
            raise ValueError(f"expected exactly one video.mp4 in {zip_path}, found {len(video_matches)}")

    session_id = str(session.get("session_id") or Path(session_member).parent.name or zip_path.stem)
    return SourceSession(
        camera_id=camera_id_for_zip(index, zip_path, session),
        zip_path=zip_path,
        session_id=session_id,
        session=session,
        frames=frames,
        video_member=video_matches[0],
        source_root=source_root_for_member(session_member),
    )


def input_zip_paths(input_path: Path) -> list[Path]:
    if input_path.is_dir():
        zip_paths = sorted(input_path.glob("*.zip"))
    elif input_path.suffix.lower() == ".zip":
        zip_paths = [input_path]
    else:
        raise ValueError(f"{input_path} must be a directory containing session zips or a zip file")

    if len(zip_paths) < 2:
        raise ValueError(f"expected at least two session zips, found {len(zip_paths)}")
    return zip_paths


def percentile(values: list[float], pct: float) -> float | None:
    if not values:
        return None
    if len(values) == 1:
        return values[0]
    ordered = sorted(values)
    position = (len(ordered) - 1) * pct
    lower = math.floor(position)
    upper = math.ceil(position)
    if lower == upper:
        return ordered[lower]
    fraction = position - lower
    return ordered[lower] * (1.0 - fraction) + ordered[upper] * fraction


def residual_summary(rows: list[dict[str, Any]]) -> dict[str, Any]:
    pair_deltas = [float(row["pair_delta_ms"]) for row in rows]
    max_abs_residuals = [float(row["max_abs_residual_ms"]) for row in rows]
    return {
        "pair_count": len(rows),
        "pair_delta_ms": {
            "mean_abs": statistics.fmean(abs(value) for value in pair_deltas) if pair_deltas else None,
            "max_abs": max(abs(value) for value in pair_deltas) if pair_deltas else None,
            "p95_abs": percentile([abs(value) for value in pair_deltas], 0.95),
            "p99_abs": percentile([abs(value) for value in pair_deltas], 0.99),
        },
        "max_abs_residual_ms": {
            "mean": statistics.fmean(max_abs_residuals) if max_abs_residuals else None,
            "max": max(max_abs_residuals) if max_abs_residuals else None,
            "p95": percentile(max_abs_residuals, 0.95),
            "p99": percentile(max_abs_residuals, 0.99),
        },
    }


def extract_video_frames(source: SourceSession, temp_dir: Path, image_quality: int) -> Path:
    session_dir = temp_dir / source.camera_id
    session_dir.mkdir(parents=True, exist_ok=True)
    video_path = session_dir / "video.mp4"
    frames_dir = session_dir / "frames"
    frames_dir.mkdir(parents=True, exist_ok=True)

    with zipfile.ZipFile(source.zip_path) as zip_file:
        with zip_file.open(source.video_member) as input_file, video_path.open("wb") as output_file:
            shutil.copyfileobj(input_file, output_file)

    subprocess.run(
        [
            "ffmpeg",
            "-hide_banner",
            "-loglevel",
            "error",
            "-i",
            str(video_path),
            "-q:v",
            str(image_quality),
            str(frames_dir / "%06d.jpg"),
        ],
        check=True,
    )
    return frames_dir


def write_csv(path: Path, rows: list[dict[str, Any]]) -> None:
    if not rows:
        path.write_text("", encoding="utf-8")
        return

    fieldnames = list(rows[0].keys())
    with path.open("w", newline="", encoding="utf-8") as file:
        writer = csv.DictWriter(file, fieldnames=fieldnames)
        writer.writeheader()
        writer.writerows(rows)


def write_readme(path: Path, manifest: dict[str, Any]) -> None:
    camera_lines = "\n".join(
        f"- `{camera['camera_id']}` from `{camera['zip_path']}`: {camera['source_frame_count']} source frames"
        for camera in manifest["cameras"]
    )
    text = f"""# Paired 60fps Dataset

This dataset was generated from two or more RigCapture session ZIP files.

## Processing

- Dropped the initial `{manifest['drop_initial_seconds']:.3f}` seconds from the shared PeerClock timeline.
- Built a `{manifest['target_fps']}` fps target timeline using `{manifest['timeline_mode']}` mode.
- For each target time, selected the nearest recorded frame from every camera.
- Exported the selected frames into per-camera image folders.
- Wrote timing residuals into `frame_pairs.csv`; the paired frames are intended to be treated as the same 60fps moment, while the residual columns preserve the real capture timing.

## Cameras

{camera_lines}

## Files

- `images/<camera_id>/<pair_id>.jpg`: selected video frames.
- `frame_pairs.csv`: target time, source frame id, source sync time, residual, and image path for every pair.
- `dataset_manifest.json`: machine-readable export settings, source sessions, and timing summary.

## Notes

- Original session ZIP files are not modified.
- `pair_delta_ms` is signed for two-camera exports: camera 01 time minus camera 00 time.
- `pair_spread_ms` is the unsigned spread between selected camera frame times for a pair.
- `max_abs_residual_ms` is the largest distance from the 60fps target time among cameras.
- For strict training/evaluation, filter by `max_abs_residual_ms` or `pair_delta_ms` in `frame_pairs.csv`.
"""
    path.write_text(text, encoding="utf-8")


def selected_frame_path(frames_dir: Path, frame_id: int) -> Path:
    return frames_dir / f"{frame_id + 1:06d}.jpg"


def copy_selected_images(
    output_dir: Path,
    sources: list[SourceSession],
    rows: list[dict[str, Any]],
    image_quality: int,
) -> None:
    with tempfile.TemporaryDirectory(prefix="rigcapture_pairs_") as temp_name:
        temp_dir = Path(temp_name)
        extracted_dirs: dict[str, Path] = {}
        for source in sources:
            extracted_dirs[source.camera_id] = extract_video_frames(source, temp_dir, image_quality)

        for source in sources:
            camera_output_dir = output_dir / "images" / source.camera_id
            camera_output_dir.mkdir(parents=True, exist_ok=True)
            for row in rows:
                frame_id = int(row[f"{source.camera_id}_frame_id"])
                source_image = selected_frame_path(extracted_dirs[source.camera_id], frame_id)
                if not source_image.exists():
                    raise FileNotFoundError(
                        f"missing extracted frame {source_image} for {source.camera_id} frame_id={frame_id}"
                    )
                destination = output_dir / row[f"{source.camera_id}_image"]
                shutil.copy2(source_image, destination)


def source_camera_summary(source: SourceSession) -> dict[str, Any]:
    selected_format = source.session.get("selected_format")
    recording_stats = source.session.get("recording_stats")
    sync = source.session.get("sync")
    median_interval = median_interval_seconds(source.frames)
    return {
        "camera_id": source.camera_id,
        "session_id": source.session_id,
        "zip_path": str(source.zip_path),
        "source_frame_count": len(source.frames),
        "first_sync_time_seconds": source.frames[0].sync_time_seconds if source.frames else None,
        "last_sync_time_seconds": source.frames[-1].sync_time_seconds if source.frames else None,
        "median_frame_interval_ms": median_interval * 1000.0 if median_interval is not None else None,
        "selected_format": selected_format if isinstance(selected_format, dict) else None,
        "recording_stats": recording_stats if isinstance(recording_stats, dict) else None,
        "sync": sync if isinstance(sync, dict) else None,
    }


def computed_residual_threshold_ms(sources: list[SourceSession], target_fps: float) -> float:
    half_target_period_ms = 1000.0 / target_fps / 2.0
    median_half_source_periods = [
        interval * 1000.0 / 2.0
        for source in sources
        if (interval := median_interval_seconds(source.frames)) is not None
    ]
    if not median_half_source_periods:
        return half_target_period_ms
    return min(half_target_period_ms, max(median_half_source_periods) + 1.0)


def export_dataset(
    input_path: Path,
    output_dir: Path,
    target_fps: float = DEFAULT_TARGET_FPS,
    drop_initial_seconds: float = DEFAULT_DROP_INITIAL_SECONDS,
    overwrite: bool = False,
    make_zip: bool = True,
    image_quality: int = 2,
    max_residual_ms: float | None = None,
    timeline_mode: str = "reference-camera",
    reference_camera_id: str | None = None,
) -> dict[str, Any]:
    zip_paths = input_zip_paths(input_path)
    sources = [load_source_session(index, path) for index, path in enumerate(zip_paths)]
    threshold_ms = max_residual_ms
    if threshold_ms is None:
        threshold_ms = computed_residual_threshold_ms(sources, target_fps)

    camera_tracks = {source.camera_id: source.frames for source in sources}
    if timeline_mode == "target-grid":
        rows = build_pair_rows(
            camera_tracks=camera_tracks,
            target_fps=target_fps,
            drop_initial_seconds=drop_initial_seconds,
            max_residual_ms=threshold_ms,
        )
    elif timeline_mode == "reference-camera":
        rows = build_reference_pair_rows(
            camera_tracks=camera_tracks,
            target_fps=target_fps,
            drop_initial_seconds=drop_initial_seconds,
            reference_camera_id=reference_camera_id,
            max_residual_ms=threshold_ms,
        )
    else:
        raise ValueError(f"unsupported timeline_mode: {timeline_mode}")

    if not rows:
        raise ValueError("no paired frames matched the requested timeline and residual threshold")

    if output_dir.exists():
        if not overwrite:
            raise FileExistsError(f"{output_dir} already exists; pass --overwrite to replace it")
        shutil.rmtree(output_dir)
    output_dir.mkdir(parents=True, exist_ok=True)

    copy_selected_images(output_dir, sources, rows, image_quality)
    write_csv(output_dir / "frame_pairs.csv", rows)

    manifest: dict[str, Any] = {
        "schema_version": 1,
        "dataset_type": "rigcapture_paired_nearest_frame_dataset",
        "target_fps": target_fps,
        "drop_initial_seconds": drop_initial_seconds,
        "max_residual_ms": threshold_ms,
        "timeline_mode": timeline_mode,
        "reference_camera_id": rows[0].get("reference_camera_id"),
        "input_path": str(input_path),
        "output_dir": str(output_dir),
        "pair_count": len(rows),
        "target_time_start_seconds": rows[0]["target_time_seconds"],
        "target_time_end_seconds": rows[-1]["target_time_seconds"],
        "cameras": [source_camera_summary(source) for source in sources],
        "timing_summary": residual_summary(rows),
        "files": {
            "frame_pairs": "frame_pairs.csv",
            "images": "images/<camera_id>/<pair_id>.jpg",
            "readme": "README.md",
        },
    }
    if make_zip:
        manifest["zip_path"] = str(output_dir.with_suffix("")) + ".zip"

    (output_dir / "dataset_manifest.json").write_text(
        json.dumps(manifest, indent=2, ensure_ascii=False) + "\n",
        encoding="utf-8",
    )
    write_readme(output_dir / "README.md", manifest)

    if make_zip:
        archive_base = output_dir.with_suffix("")
        shutil.make_archive(
            str(archive_base),
            "zip",
            root_dir=output_dir.parent,
            base_dir=output_dir.name,
        )

    return manifest


def parse_args(argv: list[str] | None = None) -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        description="Export nearest-frame paired images from RigCapture session ZIPs onto a 60fps timeline."
    )
    parser.add_argument("input", type=Path, help="Directory containing RigCapture session ZIPs, or one ZIP")
    parser.add_argument("--output", type=Path, required=True, help="Output dataset directory")
    parser.add_argument("--target-fps", type=float, default=DEFAULT_TARGET_FPS)
    parser.add_argument("--drop-initial-seconds", type=float, default=DEFAULT_DROP_INITIAL_SECONDS)
    parser.add_argument("--max-residual-ms", type=float, default=None)
    parser.add_argument(
        "--timeline-mode",
        choices=["reference-camera", "target-grid"],
        default="reference-camera",
        help="reference-camera minimizes cross-camera deltas; target-grid samples a fixed 60fps time grid.",
    )
    parser.add_argument("--reference-camera-id", default=None)
    parser.add_argument("--image-quality", type=int, default=2, help="ffmpeg JPEG q:v value; lower is higher quality")
    parser.add_argument("--overwrite", action="store_true")
    parser.add_argument("--no-zip", action="store_true")
    return parser.parse_args(argv)


def main(argv: list[str] | None = None) -> int:
    args = parse_args(argv)
    try:
        manifest = export_dataset(
            input_path=args.input,
            output_dir=args.output,
            target_fps=args.target_fps,
            drop_initial_seconds=args.drop_initial_seconds,
            overwrite=args.overwrite,
            make_zip=not args.no_zip,
            image_quality=args.image_quality,
            max_residual_ms=args.max_residual_ms,
            timeline_mode=args.timeline_mode,
            reference_camera_id=args.reference_camera_id,
        )
    except Exception as exc:
        print(f"export failed: {exc}")
        return 1

    print(json.dumps(manifest, indent=2, ensure_ascii=False))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
