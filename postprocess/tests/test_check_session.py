import json
from pathlib import Path

from postprocess.check_session import check_session, main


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


def test_check_session_fails_when_actual_fps_deviates_from_manifest_target(tmp_path: Path) -> None:
    write_complete_fixture(tmp_path)
    (tmp_path / "session.json").write_text(
        json.dumps(
            {
                "schema_version": 1,
                "selected_format": {
                    "target_fps": 120,
                },
            }
        ),
        encoding="utf-8",
    )
    write_jsonl(
        tmp_path / "frames.jsonl",
        [
            {"frame_id": 0, "pts_seconds": 0.000},
            {"frame_id": 1, "pts_seconds": 0.005},
            {"frame_id": 2, "pts_seconds": 0.010},
        ],
    )

    report = check_session(tmp_path)

    assert report["overall_status"] == "fail"
    assert "frame_rate_out_of_tolerance" in report["warnings"]
    assert report["frames"]["actual_fps_estimate"] == 200
    assert report["frames"]["target_fps"] == 120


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


def test_check_session_fails_when_required_streams_and_media_are_empty(tmp_path: Path) -> None:
    write_complete_fixture(tmp_path)
    (tmp_path / "frames.jsonl").write_text("", encoding="utf-8")
    (tmp_path / "imu.jsonl").write_text("", encoding="utf-8")
    (tmp_path / "video.mp4").write_bytes(b"")
    (tmp_path / "audio.m4a").write_bytes(b"")

    report = check_session(tmp_path)

    assert report["overall_status"] == "fail"
    assert "frames_empty" in report["warnings"]
    assert "imu_empty" in report["warnings"]
    assert "video_empty" in report["warnings"]
    assert "audio_empty" in report["warnings"]


def test_check_session_fails_when_stream_records_have_no_required_fields(tmp_path: Path) -> None:
    write_complete_fixture(tmp_path)
    write_jsonl(tmp_path / "frames.jsonl", [{}])
    write_jsonl(tmp_path / "imu.jsonl", [{}])

    report = check_session(tmp_path)

    assert report["overall_status"] == "fail"
    assert "frames_missing_required_fields" in report["warnings"]
    assert "imu_missing_required_fields" in report["warnings"]


def test_check_session_writes_fail_report_for_malformed_jsonl(tmp_path: Path) -> None:
    write_complete_fixture(tmp_path)
    (tmp_path / "frames.jsonl").write_text("{not json}\n", encoding="utf-8")

    report = check_session(tmp_path)

    assert report["overall_status"] == "fail"
    assert "frames_invalid_jsonl" in report["warnings"]
    report_path = tmp_path / "session_health_report.json"
    assert report_path.exists()
    assert json.loads(report_path.read_text(encoding="utf-8"))["overall_status"] == "fail"


def test_check_session_fails_for_non_object_jsonl_records(tmp_path: Path) -> None:
    write_complete_fixture(tmp_path)
    (tmp_path / "frames.jsonl").write_text("[]\n", encoding="utf-8")

    report = check_session(tmp_path)

    assert report["overall_status"] == "fail"
    assert "frames_invalid_record" in report["warnings"]


def test_check_session_fails_for_bad_numeric_values(tmp_path: Path) -> None:
    write_complete_fixture(tmp_path)
    write_jsonl(tmp_path / "frames.jsonl", [{"frame_id": "bad", "pts_seconds": 0.0}])
    write_jsonl(tmp_path / "imu.jsonl", [{"t_seconds": "bad"}])

    report = check_session(tmp_path)

    assert report["overall_status"] == "fail"
    assert "frames_invalid_record" in report["warnings"]
    assert "imu_invalid_record" in report["warnings"]


def test_check_session_fails_when_imu_timestamps_are_not_monotonic(tmp_path: Path) -> None:
    write_complete_fixture(tmp_path)
    write_jsonl(
        tmp_path / "imu.jsonl",
        [
            {"t_seconds": 10.0},
            {"t_seconds": 10.005},
            {"t_seconds": 10.004},
        ],
    )

    report = check_session(tmp_path)

    assert report["overall_status"] == "fail"
    assert "imu_timestamps_not_monotonic" in report["warnings"]
    assert report["imu"]["intervals"]["count"] == 3


def test_cli_returns_failure_for_malformed_jsonl_without_traceback(
    tmp_path: Path,
    capsys,
) -> None:
    write_complete_fixture(tmp_path)
    (tmp_path / "imu.jsonl").write_text("{not json}\n", encoding="utf-8")

    exit_code = main([str(tmp_path)])
    captured = capsys.readouterr()

    assert exit_code == 1
    assert "Traceback" not in captured.err
    assert json.loads(captured.out)["overall_status"] == "fail"


def test_cli_returns_failure_for_nonexistent_session_directory(tmp_path: Path, capsys) -> None:
    missing_dir = tmp_path / "missing-session"

    exit_code = main([str(missing_dir)])
    captured = capsys.readouterr()

    assert exit_code == 1
    assert "not a directory" in captured.err
    assert "Traceback" not in captured.err
