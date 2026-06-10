import Foundation

struct SessionConvenienceFileGenerator {
    private let decoder = JSONDecoder()

    func generate(sourceSessionURL: URL, outputSessionURL: URL) throws {
        let manifestURL = sourceSessionURL.appendingPathComponent("session.json")
        let manifestData = try Data(contentsOf: manifestURL)
        let manifest = try decoder.decode(SessionManifest.self, from: manifestData)

        let frames = try readJSONL(FrameRecord.self, from: sourceSessionURL.appendingPathComponent(manifest.files.frames))
        let cameraParams = try readJSONL(CameraParamRecord.self, from: sourceSessionURL.appendingPathComponent(manifest.files.cameraParams))

        try writeFramesCSV(frames, to: outputSessionURL.appendingPathComponent("frames.csv"))
        try writeCameraParamsCSV(cameraParams, to: outputSessionURL.appendingPathComponent("camera_params.csv"))
        try writeExportManifest(
            manifest: manifest,
            cameraParamCount: cameraParams.count,
            to: outputSessionURL.appendingPathComponent("export_manifest.json")
        )
        try writeReadme(manifest: manifest, to: outputSessionURL.appendingPathComponent("README.md"))
    }

    private func readJSONL<T: Decodable>(_ type: T.Type, from url: URL) throws -> [T] {
        guard FileManager.default.fileExists(atPath: url.path) else {
            return []
        }

        let content = try String(contentsOf: url, encoding: .utf8)
        return try content
            .split(separator: "\n", omittingEmptySubsequences: true)
            .map { try decoder.decode(T.self, from: Data($0.utf8)) }
    }

    private func writeFramesCSV(_ frames: [FrameRecord], to url: URL) throws {
        let headers = [
            "frame_id",
            "pts_seconds",
            "host_time_seconds",
            "duration_seconds",
            "peerclock_time_ns",
            "scheduled_start_peerclock_ns",
            "sync_time_from_start_seconds"
        ]
        let rows: [[String]] = frames.map { frame -> [String] in
            [
                "\(frame.frameID)",
                "\(frame.ptsSeconds)",
                "\(frame.hostTimeSeconds)",
                "\(frame.durationSeconds)",
                frame.peerClockTimeNs.map { "\($0)" } ?? "",
                frame.scheduledStartPeerClockNs.map { "\($0)" } ?? "",
                frame.syncTimeFromStartSeconds.map { "\($0)" } ?? ""
            ]
        }
        try CSVWriter.write(headers: headers, rows: rows, to: url)
    }

    private func writeCameraParamsCSV(_ records: [CameraParamRecord], to url: URL) throws {
        let headers = [
            "kind",
            "t_seconds",
            "requested_iso",
            "applied_iso",
            "requested_exposure_duration_seconds",
            "applied_exposure_duration_seconds",
            "white_balance_temperature",
            "white_balance_tint",
            "lens_position",
            "zoom_factor",
            "focus_mode",
            "exposure_mode",
            "white_balance_mode"
        ]
        let rows: [[String]] = records.map { record -> [String] in
            [
                record.kind,
                "\(record.tSeconds)",
                record.requestedISO.map { "\($0)" } ?? "",
                "\(record.appliedISO)",
                record.requestedExposureDurationSeconds.map { "\($0)" } ?? "",
                "\(record.appliedExposureDurationSeconds)",
                "\(record.whiteBalanceTemperature)",
                "\(record.whiteBalanceTint)",
                "\(record.lensPosition)",
                "\(record.zoomFactor)",
                record.focusMode ?? "",
                record.exposureMode ?? "",
                record.whiteBalanceMode ?? ""
            ]
        }
        try CSVWriter.write(headers: headers, rows: rows, to: url)
    }

    private func writeExportManifest(manifest: SessionManifest, cameraParamCount: Int, to url: URL) throws {
        let schedule = manifest.sync.schedule
        let exportManifest = ExportManifest(
            schemaVersion: 1,
            exportCreatedAtWallTime: ISO8601DateFormatter().string(from: Date()),
            sessionID: manifest.sessionID,
            sourceSessionManifest: "session.json",
            files: .init(
                video: manifest.files.video,
                audio: manifest.files.audio,
                framesJSONL: manifest.files.frames,
                framesCSV: "frames.csv",
                imuJSONL: manifest.files.imu,
                cameraParamsJSONL: manifest.files.cameraParams,
                cameraParamsCSV: "camera_params.csv",
                depthFramesJSONL: manifest.files.depthFrames,
                deviceCapabilities: manifest.files.deviceCapabilities,
                sessionManifest: "session.json",
                readme: "README.md"
            ),
            video: .init(
                width: manifest.selectedFormat.width,
                height: manifest.selectedFormat.height,
                targetFPS: manifest.selectedFormat.targetFPS,
                actualFPSEstimate: manifest.selectedFormat.actualFPSEstimate,
                frameCount: manifest.recordingStats.frameCount
            ),
            audio: .init(file: manifest.files.audio, formatHint: "AAC mono, commonly 44.1 kHz"),
            telemetry: .init(
                imuSampleCount: manifest.recordingStats.imuSampleCount,
                cameraParamSampleCount: cameraParamCount
            ),
            sync: .init(
                status: manifest.sync.status,
                timeAxis: manifest.sync.source == "peerclock" ? "peerclock" : "local",
                scheduledStartPeerClockNs: schedule?.scheduledStartPeerClockNs,
                scheduledStopPeerClockNs: schedule?.scheduledStopPeerClockNs,
                slotID: schedule?.slotID,
                durationSeconds: schedule?.durationSeconds,
                primaryFrameTimeColumn: "sync_time_from_start_seconds"
            ),
            recommendedPostprocess: .init(dropInitialSeconds: 0.2, useSyncTimeFromStartSeconds: true),
            warnings: manifest.warnings
        )

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        try encoder.encode(exportManifest).write(to: url, options: [.atomic])
    }

    private func writeReadme(manifest: SessionManifest, to url: URL) throws {
        let text = """
        # RigCapture Session \(manifest.sessionID)

        This package contains raw capture data plus convenience files for post-processing.

        ## Recommended frame time

        Use `frames.csv` column `sync_time_from_start_seconds` to align frames across iPhones.
        For a first pass, drop the first 0.2 seconds, then align by nearest synchronized time.

        ## Files

        | Layer | File | Contents |
        | --- | --- | --- |
        | Raw data | `video.mp4` | Captured H.264 video, normally 1920x1080 at the target FPS. |
        | Raw data | `audio.m4a` | Microphone audio, AAC mono on current builds. |
        | Raw data | `frames.jsonl` | Authoritative per-frame timing records, including local timestamps and synchronized PeerClock columns when available. |
        | Raw data | `imu.jsonl` | Gyro, accel, gravity, and quaternion samples. |
        | Raw data | `camera_params.jsonl` | Authoritative exposure, ISO, white-balance, focus, and zoom snapshots. |
        | Raw data | `depth_frames.jsonl` | Depth metadata; empty is expected for normal 120 fps back-camera recording. |
        | Raw data | `device_capabilities.json` | Camera format, FPS, and depth capability scan for this device. |
        | Raw data | `session.json` | Original session manifest with configuration, sync plan, stats, and warnings. |
        | Post-processing | `export_manifest.json` | Compact machine-readable summary for scripts. |
        | Post-processing | `frames.csv` | Tabular frame timing records for Pandas, Matlab, or spreadsheets. |
        | Post-processing | `camera_params.csv` | Tabular camera parameter snapshots for stability checks. |
        | Post-processing | `README.md` | Field guide for this exported session. |

        ## Capture summary

        - Format: \(manifest.selectedFormat.width)x\(manifest.selectedFormat.height) @ target \(manifest.selectedFormat.targetFPS) fps.
        - Frames: \(manifest.recordingStats.frameCount).
        - IMU samples: \(manifest.recordingStats.imuSampleCount).
        - Sync status: \(manifest.sync.status).

        """
        try text.write(to: url, atomically: true, encoding: .utf8)
    }
}
