import json
from pathlib import Path

from postprocess.check_session import check_session


def write_jsonl(path: Path, rows: list[dict]) -> None:
    path.write_text("\n".join(json.dumps(row) for row in rows) + "\n", encoding="utf-8")


def write_complete_fixture(session_dir: Path) -> None:
    (session_dir / "session.json").write_text(json.dumps({"schema_version": 1}), encoding="utf-8")
    (session_dir / "device_capabilities.json").write_text(
        json.dumps({"formats": []}),
        encoding="utf-8",
    )
    (session_dir / "video.mp4").write_bytes(b"video")
    (session_dir / "audio.m4a").write_bytes(b"audio")
    write_jsonl(
        session_dir / "frames.jsonl",
        [
            {"frame_id": 0, "pts_seconds": 0.0},
            {"frame_id": 1, "pts_seconds": 0.008333},
            {"frame_id": 2, "pts_seconds": 0.016666},
        ],
    )
    write_jsonl(
        session_dir / "imu.jsonl",
        [
            {"t_seconds": 10.0},
            {"t_seconds": 10.005},
            {"t_seconds": 10.010},
        ],
    )
    write_jsonl(
        session_dir / "camera_params.jsonl",
        [
            {"kind": "initial", "t_seconds": 0.0},
            {"kind": "snapshot", "t_seconds": 1.0},
        ],
    )


def test_check_session_passes_complete_fixture(tmp_path: Path) -> None:
    write_complete_fixture(tmp_path)

    report = check_session(tmp_path)

    assert report["overall_status"] == "pass"
    assert report["frames"]["line_count"] == 3
    assert report["imu"]["line_count"] == 3
    assert report["camera_params"]["snapshot_count"] == 1


def test_check_session_fails_when_required_files_are_missing(tmp_path: Path) -> None:
    report = check_session(tmp_path)

    assert report["overall_status"] == "fail"
    assert report["missing_files"] == [
        "session.json",
        "device_capabilities.json",
        "video.mp4",
        "audio.m4a",
        "frames.jsonl",
        "imu.jsonl",
        "camera_params.jsonl",
    ]


def test_check_session_fails_when_frame_ids_are_not_continuous(tmp_path: Path) -> None:
    write_complete_fixture(tmp_path)
    write_jsonl(
        tmp_path / "frames.jsonl",
        [
            {"frame_id": 0, "pts_seconds": 0.0},
            {"frame_id": 2, "pts_seconds": 0.016666},
        ],
    )

    report = check_session(tmp_path)

    assert report["overall_status"] == "fail"
    assert "frame_ids_not_continuous" in report["warnings"]


def test_check_session_warns_when_camera_params_have_no_snapshots(tmp_path: Path) -> None:
    write_complete_fixture(tmp_path)
    write_jsonl(
        tmp_path / "camera_params.jsonl",
        [
            {"kind": "initial", "t_seconds": 0.0},
        ],
    )

    report = check_session(tmp_path)

    assert report["overall_status"] == "warn"
    assert "camera_params_has_no_snapshots" in report["warnings"]
