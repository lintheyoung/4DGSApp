#!/usr/bin/env python3
from __future__ import annotations

import json
import math
import statistics
import sys
from pathlib import Path
from typing import Any


REQUIRED_FILES = [
    "session.json",
    "device_capabilities.json",
    "video.mp4",
    "audio.m4a",
    "frames.jsonl",
    "imu.jsonl",
    "camera_params.jsonl",
]
FRAME_RATE_TOLERANCE_FPS = 0.5


def read_jsonl(path: Path) -> list[Any]:
    rows: list[Any] = []
    if not path.exists():
        return rows
    for line_number, line in enumerate(path.read_text(encoding="utf-8").splitlines(), start=1):
        if not line.strip():
            continue
        try:
            rows.append(json.loads(line))
        except json.JSONDecodeError as exc:
            raise ValueError(f"{path}:{line_number}: invalid JSONL: {exc}") from exc
    return rows


def numeric_value(value: Any) -> float | None:
    if isinstance(value, bool) or not isinstance(value, (int, float)):
        return None
    number = float(value)
    return number if math.isfinite(number) else None


def frame_id_value(value: Any) -> int | None:
    if isinstance(value, bool) or not isinstance(value, int):
        return None
    return value


def interval_stats(values: list[float]) -> dict[str, float | int | None]:
    if len(values) < 2:
        return {"count": len(values), "mean": None, "min": None, "max": None}
    intervals = [b - a for a, b in zip(values, values[1:])]
    return {
        "count": len(values),
        "mean": statistics.fmean(intervals),
        "min": min(intervals),
        "max": max(intervals),
    }


def actual_fps_estimate(frame_times: list[float]) -> float | None:
    if len(frame_times) < 2:
        return None
    duration = frame_times[-1] - frame_times[0]
    if duration <= 0:
        return None
    return (len(frame_times) - 1) / duration


def target_fps_from_session(session_dir: Path) -> float | None:
    session_path = session_dir / "session.json"
    if not session_path.exists():
        return None
    try:
        manifest = json.loads(session_path.read_text(encoding="utf-8"))
    except json.JSONDecodeError:
        return None
    if not isinstance(manifest, dict):
        return None
    selected_format = manifest.get("selected_format")
    if not isinstance(selected_format, dict):
        return None
    return numeric_value(selected_format.get("target_fps"))


def jsonl_rows_for_session(path: Path, warning_prefix: str) -> tuple[list[Any], str | None]:
    try:
        return read_jsonl(path), None
    except ValueError:
        return [], f"{warning_prefix}_invalid_jsonl"


def usable_frame_data(rows: list[Any]) -> tuple[list[int], list[float], list[str]]:
    warnings: list[str] = []
    frame_ids: list[int] = []
    frame_times: list[float] = []
    missing_required_fields = False
    invalid_record = False

    if not rows:
        return frame_ids, frame_times, ["frames_empty"]

    for row in rows:
        if not isinstance(row, dict):
            invalid_record = True
            continue
        if "frame_id" not in row or "pts_seconds" not in row:
            missing_required_fields = True
            continue

        frame_id = frame_id_value(row["frame_id"])
        pts_seconds = numeric_value(row["pts_seconds"])
        if frame_id is None or pts_seconds is None:
            invalid_record = True
            continue

        frame_ids.append(frame_id)
        frame_times.append(pts_seconds)

    if missing_required_fields:
        warnings.append("frames_missing_required_fields")
    if invalid_record:
        warnings.append("frames_invalid_record")
    return frame_ids, frame_times, warnings


def usable_imu_data(rows: list[Any]) -> tuple[list[float], list[str]]:
    warnings: list[str] = []
    imu_times: list[float] = []
    missing_required_fields = False
    invalid_record = False

    if not rows:
        return imu_times, ["imu_empty"]

    for row in rows:
        if not isinstance(row, dict):
            invalid_record = True
            continue
        if "t_seconds" not in row:
            missing_required_fields = True
            continue

        t_seconds = numeric_value(row["t_seconds"])
        if t_seconds is None:
            invalid_record = True
            continue

        imu_times.append(t_seconds)

    if missing_required_fields:
        warnings.append("imu_missing_required_fields")
    if invalid_record:
        warnings.append("imu_invalid_record")
    return imu_times, warnings


def usable_camera_params(rows: list[Any]) -> tuple[list[dict[str, Any]], list[str]]:
    warnings: list[str] = []
    camera_params: list[dict[str, Any]] = []

    for row in rows:
        if isinstance(row, dict):
            camera_params.append(row)
        else:
            warnings.append("camera_params_invalid_record")
            break

    return camera_params, warnings


def check_session(session_dir: Path) -> dict[str, Any]:
    missing = [name for name in REQUIRED_FILES if not (session_dir / name).exists()]
    warnings: list[str] = []
    fail_warnings: set[str] = set()

    def record_warning(name: str, *, fail: bool = True) -> None:
        if name not in warnings:
            warnings.append(name)
        if fail:
            fail_warnings.add(name)

    frames, frames_jsonl_warning = jsonl_rows_for_session(session_dir / "frames.jsonl", "frames")
    imu, imu_jsonl_warning = jsonl_rows_for_session(session_dir / "imu.jsonl", "imu")
    camera_param_rows, camera_params_jsonl_warning = jsonl_rows_for_session(
        session_dir / "camera_params.jsonl",
        "camera_params",
    )

    for jsonl_warning in (frames_jsonl_warning, imu_jsonl_warning, camera_params_jsonl_warning):
        if jsonl_warning is not None:
            record_warning(jsonl_warning)

    frame_ids, frame_times, frame_warnings = usable_frame_data(frames) if frames_jsonl_warning is None else ([], [], [])
    for warning in frame_warnings:
        record_warning(warning)

    imu_times, imu_warnings = usable_imu_data(imu) if imu_jsonl_warning is None else ([], [])
    for warning in imu_warnings:
        record_warning(warning)

    camera_params, camera_param_warnings = (
        usable_camera_params(camera_param_rows) if camera_params_jsonl_warning is None else ([], [])
    )
    for warning in camera_param_warnings:
        record_warning(warning)

    expected_ids = list(range(frame_ids[0], frame_ids[0] + len(frame_ids))) if frame_ids else []
    frame_ids_continuous = bool(frame_ids) and frame_ids == expected_ids
    target_fps = target_fps_from_session(session_dir)
    actual_fps = actual_fps_estimate(frame_times)
    imu_timestamps_monotonic = all(a <= b for a, b in zip(imu_times, imu_times[1:]))
    snapshot_count = sum(1 for row in camera_params if row.get("kind") == "snapshot")
    initial_count = sum(1 for row in camera_params if row.get("kind") == "initial")

    video_path = session_dir / "video.mp4"
    audio_path = session_dir / "audio.m4a"
    video_bytes = video_path.stat().st_size if video_path.exists() else 0
    audio_bytes = audio_path.stat().st_size if audio_path.exists() else 0

    if missing:
        fail_warnings.add("missing_files")
    if frame_ids and not frame_ids_continuous:
        record_warning("frame_ids_not_continuous")
    if (
        target_fps is not None
        and actual_fps is not None
        and abs(actual_fps - target_fps) > FRAME_RATE_TOLERANCE_FPS
    ):
        record_warning("frame_rate_out_of_tolerance")
    if len(imu_times) >= 2 and not imu_timestamps_monotonic:
        record_warning("imu_timestamps_not_monotonic")
    if video_path.exists() and video_bytes == 0:
        record_warning("video_empty")
    if audio_path.exists() and audio_bytes == 0:
        record_warning("audio_empty")
    if initial_count != 1:
        record_warning("camera_params_initial_count_not_one")
    if snapshot_count == 0:
        record_warning("camera_params_has_no_snapshots", fail=False)

    if missing or fail_warnings:
        status = "fail"
    elif warnings:
        status = "warn"
    else:
        status = "pass"

    report: dict[str, Any] = {
        "overall_status": status,
        "missing_files": missing,
        "warnings": warnings,
        "frames": {
            "line_count": len(frames),
            "frame_ids_continuous": frame_ids_continuous,
            "target_fps": target_fps,
            "actual_fps_estimate": actual_fps,
            "fps_tolerance": FRAME_RATE_TOLERANCE_FPS,
            "intervals": interval_stats(frame_times),
        },
        "imu": {
            "line_count": len(imu),
            "intervals": interval_stats(imu_times),
        },
        "camera_params": {
            "line_count": len(camera_param_rows),
            "initial_count": initial_count,
            "snapshot_count": snapshot_count,
        },
        "media": {
            "video_bytes": video_bytes,
            "audio_bytes": audio_bytes,
        },
    }
    if session_dir.exists() and session_dir.is_dir():
        (session_dir / "session_health_report.json").write_text(
            json.dumps(report, indent=2, sort_keys=True),
            encoding="utf-8",
        )
    return report


def main(argv: list[str]) -> int:
    if len(argv) != 1:
        print("Usage: check_session.py <session_dir>", file=sys.stderr)
        return 2
    session_dir = Path(argv[0])
    if not session_dir.exists() or not session_dir.is_dir():
        print(f"error: session path is not a directory: {session_dir}", file=sys.stderr)
        return 1
    report = check_session(session_dir)
    print(json.dumps(report, indent=2, sort_keys=True))
    return 0 if report["overall_status"] in {"pass", "warn"} else 1


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
