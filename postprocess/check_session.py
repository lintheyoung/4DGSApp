#!/usr/bin/env python3
from __future__ import annotations

import json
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


def read_jsonl(path: Path) -> list[dict[str, Any]]:
    rows: list[dict[str, Any]] = []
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


def check_session(session_dir: Path) -> dict[str, Any]:
    missing = [name for name in REQUIRED_FILES if not (session_dir / name).exists()]
    frames = read_jsonl(session_dir / "frames.jsonl")
    imu = read_jsonl(session_dir / "imu.jsonl")
    camera_params = read_jsonl(session_dir / "camera_params.jsonl")

    frame_ids = [int(row["frame_id"]) for row in frames if "frame_id" in row]
    expected_ids = list(range(frame_ids[0], frame_ids[0] + len(frame_ids))) if frame_ids else []
    frame_ids_continuous = frame_ids == expected_ids
    frame_times = [float(row["pts_seconds"]) for row in frames if "pts_seconds" in row]
    imu_times = [float(row["t_seconds"]) for row in imu if "t_seconds" in row]
    snapshot_count = sum(1 for row in camera_params if row.get("kind") == "snapshot")
    initial_count = sum(1 for row in camera_params if row.get("kind") == "initial")

    status = "pass"
    warnings: list[str] = []
    if missing:
        status = "fail"
    if frames and not frame_ids_continuous:
        status = "fail"
        warnings.append("frame_ids_not_continuous")
    if initial_count != 1:
        status = "fail"
        warnings.append("camera_params_initial_count_not_one")
    if snapshot_count == 0:
        status = "warn" if status == "pass" else status
        warnings.append("camera_params_has_no_snapshots")

    report: dict[str, Any] = {
        "overall_status": status,
        "missing_files": missing,
        "warnings": warnings,
        "frames": {
            "line_count": len(frames),
            "frame_ids_continuous": frame_ids_continuous,
            "intervals": interval_stats(frame_times),
        },
        "imu": {
            "line_count": len(imu),
            "intervals": interval_stats(imu_times),
        },
        "camera_params": {
            "line_count": len(camera_params),
            "initial_count": initial_count,
            "snapshot_count": snapshot_count,
        },
        "media": {
            "video_bytes": (session_dir / "video.mp4").stat().st_size
            if (session_dir / "video.mp4").exists()
            else 0,
            "audio_bytes": (session_dir / "audio.m4a").stat().st_size
            if (session_dir / "audio.m4a").exists()
            else 0,
        },
    }
    (session_dir / "session_health_report.json").write_text(
        json.dumps(report, indent=2, sort_keys=True),
        encoding="utf-8",
    )
    return report


def main(argv: list[str]) -> int:
    if len(argv) != 1:
        print("Usage: check_session.py <session_dir>", file=sys.stderr)
        return 2
    report = check_session(Path(argv[0]))
    print(json.dumps(report, indent=2, sort_keys=True))
    return 0 if report["overall_status"] in {"pass", "warn"} else 1


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
