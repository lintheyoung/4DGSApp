import math

from postprocess.export_paired_60fps_dataset import (
    FrameSample,
    build_pair_rows,
    build_reference_pair_rows,
    target_times,
)


def test_target_times_start_after_drop_and_follow_requested_fps() -> None:
    times = target_times(start_seconds=0.2, end_seconds=0.251, target_fps=60)

    assert times == [0.2, 0.21666666666666667, 0.23333333333333334, 0.25]


def test_build_pair_rows_selects_nearest_frames_from_each_camera() -> None:
    camera_a = [
        FrameSample(frame_id=24, sync_time_seconds=0.2008),
        FrameSample(frame_id=26, sync_time_seconds=0.2174),
        FrameSample(frame_id=28, sync_time_seconds=0.2341),
    ]
    camera_b = [
        FrameSample(frame_id=23, sync_time_seconds=0.1989),
        FrameSample(frame_id=25, sync_time_seconds=0.2160),
        FrameSample(frame_id=27, sync_time_seconds=0.2328),
    ]

    rows = build_pair_rows(
        camera_tracks={
            "camera_00": camera_a,
            "camera_01": camera_b,
        },
        target_fps=60,
        drop_initial_seconds=0.2,
    )

    assert [row["target_time_seconds"] for row in rows] == [
        0.2,
        0.21666666666666667,
        0.23333333333333334,
    ]
    assert rows[0]["camera_00_frame_id"] == 24
    assert rows[0]["camera_01_frame_id"] == 23
    assert math.isclose(rows[0]["camera_00_residual_ms"], 0.8)
    assert math.isclose(rows[0]["camera_01_residual_ms"], -1.1)
    assert math.isclose(rows[0]["pair_delta_ms"], -1.9)
    assert rows[1]["camera_00_frame_id"] == 26
    assert rows[1]["camera_01_frame_id"] == 25
    assert rows[2]["camera_00_frame_id"] == 28
    assert rows[2]["camera_01_frame_id"] == 27


def test_build_pair_rows_uses_common_end_time_across_cameras() -> None:
    camera_a = [
        FrameSample(frame_id=24, sync_time_seconds=0.200),
        FrameSample(frame_id=26, sync_time_seconds=0.2166666667),
        FrameSample(frame_id=28, sync_time_seconds=0.2333333333),
    ]
    camera_b = [
        FrameSample(frame_id=24, sync_time_seconds=0.200),
        FrameSample(frame_id=26, sync_time_seconds=0.2166666667),
    ]

    rows = build_pair_rows(
        camera_tracks={
            "camera_00": camera_a,
            "camera_01": camera_b,
        },
        target_fps=60,
        drop_initial_seconds=0.2,
    )

    assert len(rows) == 2
    assert rows[-1]["target_time_seconds"] == 0.21666666666666667


def test_build_reference_pair_rows_downsamples_reference_and_matches_nearest_camera() -> None:
    camera_a = [
        FrameSample(frame_id=24, sync_time_seconds=0.2000),
        FrameSample(frame_id=25, sync_time_seconds=0.2083),
        FrameSample(frame_id=26, sync_time_seconds=0.2167),
        FrameSample(frame_id=27, sync_time_seconds=0.2250),
    ]
    camera_b = [
        FrameSample(frame_id=23, sync_time_seconds=0.1989),
        FrameSample(frame_id=25, sync_time_seconds=0.2160),
        FrameSample(frame_id=27, sync_time_seconds=0.2328),
    ]

    rows = build_reference_pair_rows(
        camera_tracks={
            "camera_00": camera_a,
            "camera_01": camera_b,
        },
        target_fps=60,
        drop_initial_seconds=0.2,
        source_fps=120,
    )

    assert [row["target_time_seconds"] for row in rows] == [0.2, 0.2167]
    assert rows[0]["camera_00_frame_id"] == 24
    assert rows[0]["camera_01_frame_id"] == 23
    assert math.isclose(rows[0]["pair_delta_ms"], -1.1)
    assert rows[1]["camera_00_frame_id"] == 26
    assert rows[1]["camera_01_frame_id"] == 25
