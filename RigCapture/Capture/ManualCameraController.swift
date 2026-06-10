import AVFoundation
import CoreMedia
import Foundation
import QuartzCore

enum CaptureFormatIdentity {
    private static let frameRateTolerance = 0.01

    static func scannerIdentifier(
        deviceUniqueID: String,
        formatIndex: Int,
        frameRateRangeIndex: Int,
        pixelFormat: String
    ) -> String {
        "\(deviceUniqueID)-format-\(formatIndex)-range-\(frameRateRangeIndex)-\(pixelFormat)"
    }

    static func indexedFrameRateRangeMatchesOption(
        minFPS: Double,
        maxFPS: Double,
        optionMinFPS: Double,
        optionMaxFPS: Double,
        targetFPS: Double
    ) -> Bool {
        minFPS <= targetFPS + frameRateTolerance &&
            maxFPS + frameRateTolerance >= targetFPS &&
            frameRatesMatch(minFPS, optionMinFPS) &&
            frameRatesMatch(maxFPS, optionMaxFPS)
    }

    static func requiresFrameDurationOverride(optionMaxFPS: Double, targetFPS: Double) -> Bool {
        guard optionMaxFPS.isFinite, targetFPS.isFinite, targetFPS > 0 else {
            return false
        }

        return optionMaxFPS > targetFPS + frameRateTolerance
    }

    static func targetFrameDuration(targetFPS: Double, optionMinFPS: Double, optionMaxFPS: Double) -> CMTime? {
        guard frameRateRangeCoversTarget(minFPS: optionMinFPS, maxFPS: optionMaxFPS, targetFPS: targetFPS) else {
            return nil
        }

        let roundedFPS = targetFPS.rounded()
        if frameRatesMatch(targetFPS, roundedFPS),
           roundedFPS >= 1,
           roundedFPS <= Double(Int32.max) {
            return CMTime(value: 1, timescale: CMTimeScale(roundedFPS))
        }

        return CMTime(seconds: 1.0 / targetFPS, preferredTimescale: 1_000_000_000)
    }

    static func frameRateRangeCoversTarget(minFPS: Double, maxFPS: Double, targetFPS: Double) -> Bool {
        minFPS.isFinite &&
            maxFPS.isFinite &&
            targetFPS.isFinite &&
            targetFPS > 0 &&
            minFPS <= targetFPS + frameRateTolerance &&
            maxFPS + frameRateTolerance >= targetFPS
    }

    static func frameRatesMatch(_ lhs: Double, _ rhs: Double) -> Bool {
        abs(lhs - rhs) <= frameRateTolerance
    }
}

private enum ManualCameraStartError: LocalizedError {
    case noUsableCameraDevice
    case noActiveSessionFiles

    var errorDescription: String? {
        switch self {
        case .noUsableCameraDevice:
            return "No usable camera device"
        case .noActiveSessionFiles:
            return "No active session files"
        }
    }
}

private struct DepthSampleSnapshot {
    let depthPTSSeconds: Double
    let width: Int?
    let height: Int?
    let depthDataType: String?
    let depthWasDropped: Bool
    let droppedReason: String?
    let calibrationAvailable: Bool
}

final class ManualCameraController: NSObject, ObservableObject {
    @Published private(set) var state: RecordingState = .idle
    @Published private(set) var frameCount = 0
    @Published private(set) var droppedFrameEstimate = 0
    @Published private(set) var latestCameraParam: CameraParamRecord?

    private let session = AVCaptureSession()
    private let output = AVCaptureVideoDataOutput()
    private let depthOutput = AVCaptureDepthDataOutput()
    private let videoQueue = DispatchQueue(label: "com.rigcapture.manual-camera.video")
    private let metadataQueue = DispatchQueue(label: "com.rigcapture.manual-camera.metadata")
    private let sampleAcceptanceLock = NSLock()
    private let sessionManager = SessionManager()
    private let scanner = DeviceCapabilityScanner()
    private let parameterController = CameraParameterController()
    private let videoWriter = VideoFileWriter()
    private let motionLogger = MotionLogger()
    private let audioRecorder = AudioRecorder()
    private let encoder: JSONEncoder

    private var frameWriter: JSONLWriter?
    private var cameraParamWriter: JSONLWriter?
    private var depthFrameWriter: JSONLWriter?
    private var activeDevice: AVCaptureDevice?
    private var captureFiles: CaptureSessionFiles?
    private var outputSynchronizer: AVCaptureDataOutputSynchronizer?
    private var startedAt: Date?
    private var firstPTSSeconds: Double?
    private var lastPTSSeconds: Double?
    private var targetFrameDuration = 1.0 / 30.0
    private var cameraSnapshotTimer: Timer?
    private var previewCameraSnapshotTimer: Timer?
    private var internalFrameCount = 0
    private var internalDepthFrameCount = 0
    private var internalDroppedFrameEstimate = 0
    private var finalizingFailure: RecordingFinalizationFailure?
    private var didBeginStopping = false
    private var didRequestFailureStop = false
    private var isAcceptingSamples = false
    private let warmupDurationSeconds = 0.5
    private let synchronizedOutputPrewarmLeadSeconds = 0.75
    private var warmupGate = RecordingWarmupGate(warmupDurationSeconds: 0.5)
    private var didStartRecordingOutputs = false
    private var didPublishRecordingStart = false
    private var configurationWarnings: [String] = []
    private var syncClockProvider: SyncClockProvider = LocalHostClockProvider()
    private var synchronizedRequest: SynchronizedRecordingRequest?
    private var scheduledCaptureGate: ScheduledCaptureGate?
    private var scheduledStopRequested = false
    private var scheduledOutputPrewarmTask: Task<Void, Never>?

    override init() {
        encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        super.init()
    }

    var captureSession: AVCaptureSession {
        session
    }

    @MainActor
    func preparePreview(config: CaptureConfig) async {
        guard canRunPreviewFromCurrentState else { return }

        do {
            let device = try configurePreviewSession(config: config)
            activeDevice = device
            if !session.isRunning {
                session.startRunning()
            }
            applyPreviewFocusAndZoom(
                to: device,
                lensPosition: config.requestedLensPosition,
                zoomFactor: config.zoomFactor
            )
            startPreviewCameraSnapshotTimer()
        } catch {
            print("[RigCapture] preview prepare failed: \(error.localizedDescription)")
        }
    }

    @MainActor
    func stopPreviewIfIdle() {
        guard canRunPreviewFromCurrentState else { return }
        stopPreviewSession()
    }

    @MainActor
    func updatePreviewFocus(lensPosition: Double?, zoomFactor: Double) {
        guard canRunPreviewFromCurrentState, let activeDevice else { return }
        applyPreviewFocusAndZoom(
            to: activeDevice,
            lensPosition: lensPosition,
            zoomFactor: zoomFactor
        )
    }

    @MainActor
    func setSyncClockProvider(_ provider: SyncClockProvider) {
        syncClockProvider = provider
    }

    @MainActor
    func startScheduled(
        config: CaptureConfig,
        selectionReason: String,
        request: SynchronizedRecordingRequest
    ) async {
        synchronizedRequest = request
        scheduledCaptureGate = ScheduledCaptureGate(schedule: request.schedule)
        await start(config: config, selectionReason: selectionReason)
    }

    @MainActor
    func start(config: CaptureConfig, selectionReason: String) async {
        guard canStartFromCurrentState else { return }
        if synchronizedRequest == nil {
            clearScheduledRecordingState()
        }

        state = .preparing
        stopPreviewCameraSnapshotTimer()
        resetSessionStateForStart()
        print("[RigCapture] recording start entered")
        await Task.yield()

        do {
            let capabilities = scanner.scan()
            guard let device = try configureSession(config: config) else {
                print("[RigCapture] recording start failed: no usable camera device")
                await failDuringStart(ManualCameraStartError.noUsableCameraDevice)
                return
            }
            print("[RigCapture] camera session configured")

            let syncMetadata = synchronizedRequest.map {
                SessionManifest.Sync.peerClockScheduled(
                    clock: $0.clockSnapshot,
                    schedule: $0.schedule
                )
            } ?? .notConfigured
            let files = try sessionManager.createSession(
                deviceLabel: "iphone_00",
                selectedFormat: config.selectedFormat,
                targetFPS: config.targetFPS,
                selectionReason: selectionReason,
                sync: syncMetadata
            )
            captureFiles = files
            activeDevice = device

            try writeDeviceCapabilities(capabilities, to: files.deviceCapabilitiesURL)
            frameWriter = try JSONLWriter(url: files.framesURL)
            cameraParamWriter = try JSONLWriter(url: files.cameraParamsURL)
            depthFrameWriter = try JSONLWriter(url: files.depthFramesURL)
            try videoWriter.start(url: files.videoURL, width: config.selectedFormat.width, height: config.selectedFormat.height)

            targetFrameDuration = 1.0 / max(config.targetFPS, 1)
            if !session.isRunning {
                session.startRunning()
            }
            print("[RigCapture] capture session started; settling auto parameters for \(config.autoParameterSettleDurationSeconds)s")
            try await settleAutoParametersIfNeeded(durationSeconds: config.autoParameterSettleDurationSeconds)
            guard !didBeginStopping else { return }

            let applied = try parameterController.applyParameters(to: device, config: config, elapsedSeconds: 0)
            try appendCameraParam(applied.record)
            latestCameraParam = applied.record

            var manifest = files.manifest
            manifest.warnings.append(contentsOf: configurationWarnings)
            manifest.warnings.append(contentsOf: applied.warnings)
            try sessionManager.writeManifest(manifest, to: files.manifestURL)
            captureFiles?.manifest = manifest

            scheduleSynchronizedOutputPrewarmIfNeeded()
            setSampleAcceptance(true)
            print("[RigCapture] capture session started; warming up for \(warmupDurationSeconds)s")
        } catch {
            print("[RigCapture] recording start failed: \(error.localizedDescription)")
            await failDuringStart(error)
        }
    }

    @MainActor
    func stop() {
        guard !didBeginStopping else { return }
        didBeginStopping = true
        scheduledOutputPrewarmTask?.cancel()
        scheduledOutputPrewarmTask = nil
        print("[RigCapture] recording stop entered")

        if case .recording = state {
            state = .stopping
        } else if case .preparing = state {
            state = .stopping
        }

        stopCaptureSessionForFinalization()

        var stopWarnings = warmupSummaryWarnings()
        do {
            try motionLogger.stop()
        } catch {
            let message = "motion_stop_failed: \(error.localizedDescription)"
            stopWarnings.append(message)
            if finalizingFailure == nil {
                finalizingFailure = RecordingFinalizationFailure(component: "motion", message: error.localizedDescription)
            }
        }

        audioRecorder.stop()
        let counters = closeJSONLWriters(into: &stopWarnings)

        videoWriter.finish { [weak self] result in
            Task { @MainActor in
                guard let self else { return }
                switch result {
                case .success:
                    self.finishManifest(extraWarnings: stopWarnings, counters: counters)
                case .failure(let error):
                    var warnings = stopWarnings
                    warnings.append("video_finish_failed: \(error.localizedDescription)")
                    if self.finalizingFailure == nil {
                        self.finalizingFailure = RecordingFinalizationFailure(component: "video", message: error.localizedDescription)
                    }
                    self.finishManifest(extraWarnings: warnings, counters: counters)
                }
            }
        }
    }

    private var canStartFromCurrentState: Bool {
        switch state {
        case .idle, .completed, .failed:
            return true
        case .preparing, .recording, .stopping:
            return false
        }
    }

    private var canRunPreviewFromCurrentState: Bool {
        switch state {
        case .idle, .completed, .failed:
            return true
        case .preparing, .recording, .stopping:
            return false
        }
    }

    @MainActor
    private func resetSessionStateForStart() {
        cameraSnapshotTimer?.invalidate()
        cameraSnapshotTimer = nil
        scheduledOutputPrewarmTask?.cancel()
        scheduledOutputPrewarmTask = nil
        outputSynchronizer?.setDelegate(nil, queue: nil)
        outputSynchronizer = nil
        output.setSampleBufferDelegate(nil, queue: nil)
        setSampleAcceptance(false)

        frameCount = 0
        droppedFrameEstimate = 0
        latestCameraParam = nil
        startedAt = nil
        activeDevice = nil
        captureFiles = nil
        finalizingFailure = nil
        didBeginStopping = false
        didRequestFailureStop = false
        scheduledStopRequested = false
        configurationWarnings = []

        metadataQueue.sync {
            frameWriter = nil
            cameraParamWriter = nil
            depthFrameWriter = nil
            internalFrameCount = 0
            internalDepthFrameCount = 0
            internalDroppedFrameEstimate = 0
            firstPTSSeconds = nil
            lastPTSSeconds = nil
        }

        videoQueue.sync {
            let activeWarmupDuration = synchronizedRequest == nil ? warmupDurationSeconds : 0
            warmupGate = RecordingWarmupGate(warmupDurationSeconds: activeWarmupDuration)
            didStartRecordingOutputs = false
            didPublishRecordingStart = false
        }
    }

    @MainActor
    private func failDuringStart(_ error: Error) async {
        defer { clearScheduledRecordingState() }
        finalizingFailure = RecordingFinalizationFailure(component: "recording", message: error.localizedDescription)
        var warnings: [String] = ["start_failed: \(error.localizedDescription)"]
        stopCaptureSessionForFinalization()
        do {
            try motionLogger.stop()
        } catch {
            warnings.append("motion_stop_failed: \(error.localizedDescription)")
        }
        audioRecorder.stop()
        let counters = closeJSONLWriters(into: &warnings)

        guard captureFiles != nil else {
            activeDevice = nil
            state = .failed(component: "recording", message: error.localizedDescription)
            return
        }

        videoWriter.finish { [weak self] result in
            Task { @MainActor in
                var finalWarnings = warnings
                if case .failure(let error) = result {
                    finalWarnings.append("video_finish_failed: \(error.localizedDescription)")
                }
                self?.finishManifest(extraWarnings: finalWarnings, counters: counters)
            }
        }
    }

    private func configureSession(config: CaptureConfig) throws -> AVCaptureDevice? {
        session.beginConfiguration()
        session.sessionPreset = .inputPriority
        session.inputs.forEach { session.removeInput($0) }
        session.outputs.forEach { session.removeOutput($0) }
        defer { session.commitConfiguration() }

        guard let device = selectedDevice(for: config.selectedFormat) else {
            return nil
        }

        try device.lockForConfiguration()
        defer { device.unlockForConfiguration() }
        guard let format = selectedFormat(on: device, option: config.selectedFormat, targetFPS: config.targetFPS) else {
            return nil
        }
        guard let frameRateRange = selectedFrameRateRange(on: format, option: config.selectedFormat, targetFPS: config.targetFPS),
              let duration = targetFrameDuration(
                for: frameRateRange,
                option: config.selectedFormat,
                targetFPS: config.targetFPS
              ) else {
            return nil
        }
        device.activeFormat = format
        device.activeVideoMinFrameDuration = duration
        device.activeVideoMaxFrameDuration = duration

        let input = try AVCaptureDeviceInput(device: device)
        if CaptureFormatIdentity.requiresFrameDurationOverride(
            optionMaxFPS: config.selectedFormat.maxFPS,
            targetFPS: config.targetFPS
        ) {
            input.videoMinFrameDurationOverride = duration
        }
        guard session.canAddInput(input) else {
            return nil
        }
        session.addInput(input)

        output.alwaysDiscardsLateVideoFrames = true
        guard session.canAddOutput(output) else {
            return nil
        }
        session.addOutput(output)

        if configureDepthOutput(on: device, videoFormat: format, targetFPS: config.targetFPS) {
            let synchronizer = AVCaptureDataOutputSynchronizer(dataOutputs: [output, depthOutput])
            synchronizer.setDelegate(self, queue: videoQueue)
            outputSynchronizer = synchronizer
        } else {
            output.setSampleBufferDelegate(self, queue: videoQueue)
        }

        return device
    }

    private func configurePreviewSession(config: CaptureConfig) throws -> AVCaptureDevice {
        output.setSampleBufferDelegate(nil, queue: nil)
        outputSynchronizer?.setDelegate(nil, queue: nil)
        outputSynchronizer = nil
        setSampleAcceptance(false)

        session.beginConfiguration()
        session.sessionPreset = .inputPriority
        session.inputs.forEach { session.removeInput($0) }
        session.outputs.forEach { session.removeOutput($0) }
        defer { session.commitConfiguration() }

        guard let device = selectedDevice(for: config.selectedFormat) else {
            throw ManualCameraStartError.noUsableCameraDevice
        }

        try device.lockForConfiguration()
        defer { device.unlockForConfiguration() }
        guard let format = selectedFormat(on: device, option: config.selectedFormat, targetFPS: config.targetFPS),
              let frameRateRange = selectedFrameRateRange(on: format, option: config.selectedFormat, targetFPS: config.targetFPS),
              let duration = targetFrameDuration(
                for: frameRateRange,
                option: config.selectedFormat,
                targetFPS: config.targetFPS
              ) else {
            throw ManualCameraStartError.noUsableCameraDevice
        }

        device.activeFormat = format
        device.activeVideoMinFrameDuration = duration
        device.activeVideoMaxFrameDuration = duration

        let input = try AVCaptureDeviceInput(device: device)
        if CaptureFormatIdentity.requiresFrameDurationOverride(
            optionMaxFPS: config.selectedFormat.maxFPS,
            targetFPS: config.targetFPS
        ) {
            input.videoMinFrameDurationOverride = duration
        }
        guard session.canAddInput(input) else {
            throw ManualCameraStartError.noUsableCameraDevice
        }
        session.addInput(input)

        return device
    }

    private func configureDepthOutput(
        on device: AVCaptureDevice,
        videoFormat: AVCaptureDevice.Format,
        targetFPS: Double
    ) -> Bool {
        guard device.deviceType == .builtInTrueDepthCamera else {
            configurationWarnings.append("depth_disabled: selected_camera_is_not_truedepth")
            return false
        }

        guard let depthFormat = selectedDepthFormat(from: videoFormat.supportedDepthDataFormats, targetFPS: targetFPS) else {
            configurationWarnings.append("depth_disabled: no_supported_depth_format_for_selected_video_format")
            return false
        }

        device.activeDepthDataFormat = depthFormat
        depthOutput.isFilteringEnabled = false

        guard session.canAddOutput(depthOutput) else {
            configurationWarnings.append("depth_disabled: cannot_add_depth_output")
            return false
        }

        session.addOutput(depthOutput)
        configurationWarnings.append("depth_enabled: \(depthFormatSummary(depthFormat))")
        return true
    }

    private func selectedDepthFormat(
        from formats: [AVCaptureDevice.Format],
        targetFPS: Double
    ) -> AVCaptureDevice.Format? {
        formats.sorted { lhs, rhs in
            let lhsRange = bestFrameRateRange(in: lhs)
            let rhsRange = bestFrameRateRange(in: rhs)
            let lhsSupportsTarget = lhsRange.map {
                CaptureFormatIdentity.frameRateRangeCoversTarget(
                    minFPS: $0.minFrameRate,
                    maxFPS: $0.maxFrameRate,
                    targetFPS: targetFPS
                )
            } ?? false
            let rhsSupportsTarget = rhsRange.map {
                CaptureFormatIdentity.frameRateRangeCoversTarget(
                    minFPS: $0.minFrameRate,
                    maxFPS: $0.maxFrameRate,
                    targetFPS: targetFPS
                )
            } ?? false
            if lhsSupportsTarget != rhsSupportsTarget {
                return lhsSupportsTarget
            }

            let lhsPixelCount = pixelCount(for: lhs)
            let rhsPixelCount = pixelCount(for: rhs)
            if lhsPixelCount != rhsPixelCount {
                return lhsPixelCount > rhsPixelCount
            }

            return (lhsRange?.maxFrameRate ?? 0) > (rhsRange?.maxFrameRate ?? 0)
        }.first
    }

    private func bestFrameRateRange(in format: AVCaptureDevice.Format) -> AVFrameRateRange? {
        format.videoSupportedFrameRateRanges.max { lhs, rhs in
            lhs.maxFrameRate < rhs.maxFrameRate
        }
    }

    private func pixelCount(for format: AVCaptureDevice.Format) -> Int {
        let dimensions = CMVideoFormatDescriptionGetDimensions(format.formatDescription)
        return Int(dimensions.width) * Int(dimensions.height)
    }

    private func depthFormatSummary(_ format: AVCaptureDevice.Format) -> String {
        let dimensions = CMVideoFormatDescriptionGetDimensions(format.formatDescription)
        let maxFPS = bestFrameRateRange(in: format).map { String(format: "%.2f", $0.maxFrameRate) } ?? "unknown"
        return "\(Int(dimensions.width))x\(Int(dimensions.height)) @ \(maxFPS)fps \(pixelFormatName(for: format))"
    }

    private func selectedDevice(for option: CaptureFormatOption) -> AVCaptureDevice? {
        if let uniqueID = option.deviceUniqueID {
            return CaptureCameraDiscoveryPreference.devices().first { $0.uniqueID == uniqueID }
        }

        let matchingLens = CaptureCameraDiscoveryPreference.devices().first { device in
            lensName(device.deviceType) == option.lens && cameraPositionName(device.position) == option.cameraPosition
        }

        return matchingLens ?? CaptureCameraDiscoveryPreference.defaultDevice()
    }

    private func selectedFormat(
        on device: AVCaptureDevice,
        option: CaptureFormatOption,
        targetFPS: Double
    ) -> AVCaptureDevice.Format? {
        if let formatIndex = option.formatIndex {
            guard device.formats.indices.contains(formatIndex) else {
                return nil
            }

            let format = device.formats[formatIndex]
            return formatMatchesIdentity(
                format,
                deviceUniqueID: device.uniqueID,
                formatIndex: formatIndex,
                option: option,
                targetFPS: targetFPS
            ) ? format : nil
        }

        return device.formats.first { format in
            formatMatchesDimensionsAndFPS(format, option: option, targetFPS: targetFPS)
        }
    }

    private func formatMatchesIdentity(
        _ format: AVCaptureDevice.Format,
        deviceUniqueID: String,
        formatIndex: Int,
        option: CaptureFormatOption,
        targetFPS: Double
    ) -> Bool {
        guard formatMatchesDimensions(format, option: option) else {
            return false
        }

        guard frameRateRangeMatches(format, option: option, targetFPS: targetFPS) else {
            return false
        }

        let actualPixelFormat = pixelFormatName(for: format)
        if let pixelFormat = option.pixelFormat,
           actualPixelFormat != pixelFormat {
            return false
        }

        if let formatIdentifier = option.formatIdentifier,
           let frameRateRangeIndex = option.frameRateRangeIndex {
            let candidateIdentifier = CaptureFormatIdentity.scannerIdentifier(
                deviceUniqueID: deviceUniqueID,
                formatIndex: formatIndex,
                frameRateRangeIndex: frameRateRangeIndex,
                pixelFormat: actualPixelFormat
            )
            return candidateIdentifier == formatIdentifier
        }

        return true
    }

    private func formatMatchesDimensionsAndFPS(
        _ format: AVCaptureDevice.Format,
        option: CaptureFormatOption,
        targetFPS: Double
    ) -> Bool {
        formatMatchesDimensions(format, option: option) &&
            format.videoSupportedFrameRateRanges.contains { range in
                range.minFrameRate <= targetFPS && range.maxFrameRate >= targetFPS
            }
    }

    private func formatMatchesDimensions(
        _ format: AVCaptureDevice.Format,
        option: CaptureFormatOption
    ) -> Bool {
        let dimensions = CMVideoFormatDescriptionGetDimensions(format.formatDescription)
        return Int(dimensions.width) == option.width &&
            Int(dimensions.height) == option.height
    }

    private func frameRateRangeMatches(
        _ format: AVCaptureDevice.Format,
        option: CaptureFormatOption,
        targetFPS: Double
    ) -> Bool {
        guard let rangeIndex = option.frameRateRangeIndex else {
            return format.videoSupportedFrameRateRanges.contains { range in
                range.minFrameRate <= targetFPS && range.maxFrameRate >= targetFPS
            }
        }

        guard format.videoSupportedFrameRateRanges.indices.contains(rangeIndex) else {
            return false
        }

        let range = format.videoSupportedFrameRateRanges[rangeIndex]
        return CaptureFormatIdentity.indexedFrameRateRangeMatchesOption(
            minFPS: range.minFrameRate,
            maxFPS: range.maxFrameRate,
            optionMinFPS: option.minFPS,
            optionMaxFPS: option.maxFPS,
            targetFPS: targetFPS
        )
    }

    private func selectedFrameRateRange(
        on format: AVCaptureDevice.Format,
        option: CaptureFormatOption,
        targetFPS: Double
    ) -> AVFrameRateRange? {
        guard let rangeIndex = option.frameRateRangeIndex else {
            return format.videoSupportedFrameRateRanges.first { range in
                CaptureFormatIdentity.frameRateRangeCoversTarget(
                    minFPS: range.minFrameRate,
                    maxFPS: range.maxFrameRate,
                    targetFPS: targetFPS
                )
            }
        }

        guard format.videoSupportedFrameRateRanges.indices.contains(rangeIndex) else {
            return nil
        }

        let range = format.videoSupportedFrameRateRanges[rangeIndex]
        return CaptureFormatIdentity.indexedFrameRateRangeMatchesOption(
            minFPS: range.minFrameRate,
            maxFPS: range.maxFrameRate,
            optionMinFPS: option.minFPS,
            optionMaxFPS: option.maxFPS,
            targetFPS: targetFPS
        ) ? range : nil
    }

    private func targetFrameDuration(
        for range: AVFrameRateRange,
        option: CaptureFormatOption,
        targetFPS: Double
    ) -> CMTime? {
        if CaptureFormatIdentity.frameRatesMatch(range.maxFrameRate, targetFPS) {
            return range.minFrameDuration
        }

        guard let duration = CaptureFormatIdentity.targetFrameDuration(
            targetFPS: targetFPS,
            optionMinFPS: option.minFPS,
            optionMaxFPS: option.maxFPS
        ) else {
            return nil
        }

        return frameDuration(duration, isSupportedBy: range) ? duration : nil
    }

    private func frameDuration(_ duration: CMTime, isSupportedBy range: AVFrameRateRange) -> Bool {
        duration.isValid &&
            CMTimeCompare(duration, range.minFrameDuration) >= 0 &&
            CMTimeCompare(duration, range.maxFrameDuration) <= 0
    }

    private func startCameraSnapshotTimer() {
        cameraSnapshotTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            guard let self, let activeDevice = self.activeDevice, let startedAt = self.startedAt else { return }
            let elapsed = Date().timeIntervalSince(startedAt)
            let record = self.parameterController.snapshot(from: activeDevice, elapsedSeconds: elapsed)
            self.metadataQueue.async { [weak self] in
                guard let self else { return }
                do {
                    try self.cameraParamWriter?.append(record)
                    DispatchQueue.main.async { [weak self] in
                        self?.latestCameraParam = record
                    }
                } catch {
                    DispatchQueue.main.async { [weak self] in
                        self?.requestFailureStop(component: "camera_params", message: error.localizedDescription)
                    }
                }
            }
        }
    }

    private func startPreviewCameraSnapshotTimer() {
        stopPreviewCameraSnapshotTimer()
        previewCameraSnapshotTimer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
            guard let self,
                  self.canRunPreviewFromCurrentState,
                  let activeDevice = self.activeDevice else {
                return
            }

            self.latestCameraParam = self.parameterController.snapshot(
                from: activeDevice,
                elapsedSeconds: 0
            )
        }
        previewCameraSnapshotTimer?.tolerance = 0.03
    }

    private func stopPreviewCameraSnapshotTimer() {
        previewCameraSnapshotTimer?.invalidate()
        previewCameraSnapshotTimer = nil
    }

    private func startRecordingSidecarsIfNeeded() throws {
        guard !didStartRecordingOutputs else { return }
        guard let files = captureFiles else {
            throw ManualCameraStartError.noActiveSessionFiles
        }

        try motionLogger.start(url: files.imuURL)
        try audioRecorder.start(url: files.audioURL)
        didStartRecordingOutputs = true
    }

    private func publishRecordingStartIfNeeded() {
        guard !didPublishRecordingStart else { return }
        didPublishRecordingStart = true

        let recordingStartedAt = Date()
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.startedAt = recordingStartedAt
            self.state = .recording(startedAt: recordingStartedAt)
            self.startCameraSnapshotTimer()
        }
    }

    private func ensureRecordingOutputsStarted() throws {
        try startRecordingSidecarsIfNeeded()
        publishRecordingStartIfNeeded()
    }

    private func scheduleSynchronizedOutputPrewarmIfNeeded() {
        guard let synchronizedRequest else { return }

        scheduledOutputPrewarmTask?.cancel()
        let delayNs = SynchronizedOutputPrewarm.delayNs(
            nowNs: syncClockProvider.nowNs,
            schedule: synchronizedRequest.schedule,
            leadSeconds: synchronizedOutputPrewarmLeadSeconds
        )

        scheduledOutputPrewarmTask = Task { [weak self] in
            if delayNs > 0 {
                try? await Task.sleep(nanoseconds: delayNs)
            }
            guard !Task.isCancelled else { return }
            self?.prewarmSynchronizedRecordingOutputs()
        }
    }

    private func prewarmSynchronizedRecordingOutputs() {
        videoQueue.async { [weak self] in
            guard let self, !self.didBeginStopping else { return }
            do {
                try self.startRecordingSidecarsIfNeeded()
            } catch {
                DispatchQueue.main.async { [weak self] in
                    self?.requestFailureStop(component: "recording_outputs", message: error.localizedDescription)
                }
            }
        }
    }

    private func warmupSummaryWarnings() -> [String] {
        var message: String?

        videoQueue.sync {
            guard warmupGate.discardedFrameCount > 0 else { return }
            message = String(
                format: "warmup_discarded_frames: count=%d duration=%.3f",
                warmupGate.discardedFrameCount,
                warmupGate.discardedDurationSeconds
            )
        }

        return message.map { [$0] } ?? []
    }

    private func setSampleAcceptance(_ isAccepting: Bool) {
        sampleAcceptanceLock.lock()
        defer { sampleAcceptanceLock.unlock() }
        isAcceptingSamples = isAccepting
    }

    private func shouldAcceptSample() -> Bool {
        sampleAcceptanceLock.lock()
        defer { sampleAcceptanceLock.unlock() }
        let isAccepting = isAcceptingSamples
        return isAccepting
    }

    private func applyPreviewFocusAndZoom(
        to device: AVCaptureDevice,
        lensPosition: Double?,
        zoomFactor: Double
    ) {
        do {
            try device.lockForConfiguration()
            defer { device.unlockForConfiguration() }

            if let lensPosition, device.isFocusModeSupported(.locked) {
                let clampedLensPosition = CameraParameterControllerHelpers.finiteClamp(
                    lensPosition,
                    min: 0,
                    max: 1,
                    fallback: Double(device.lensPosition)
                )
                device.setFocusModeLocked(lensPosition: Float(clampedLensPosition), completionHandler: nil)
            } else if device.isFocusModeSupported(.continuousAutoFocus) {
                device.focusMode = .continuousAutoFocus
            } else if device.isFocusModeSupported(.autoFocus) {
                device.focusMode = .autoFocus
            }

            let clampedZoom = CameraParameterControllerHelpers.finiteClamp(
                zoomFactor,
                min: Double(device.minAvailableVideoZoomFactor),
                max: Double(device.maxAvailableVideoZoomFactor),
                fallback: Double(device.videoZoomFactor)
            )
            device.videoZoomFactor = CGFloat(clampedZoom)

            latestCameraParam = parameterController.snapshot(from: device, elapsedSeconds: 0)
        } catch {
            print("[RigCapture] preview focus update failed: \(error.localizedDescription)")
        }
    }

    private func stopPreviewSession() {
        stopPreviewCameraSnapshotTimer()
        output.setSampleBufferDelegate(nil, queue: nil)
        outputSynchronizer?.setDelegate(nil, queue: nil)
        outputSynchronizer = nil
        setSampleAcceptance(false)
        if session.isRunning {
            session.stopRunning()
        }
        activeDevice = nil
    }

    private func stopCaptureSessionForFinalization() {
        cameraSnapshotTimer?.invalidate()
        cameraSnapshotTimer = nil
        output.setSampleBufferDelegate(nil, queue: nil)
        outputSynchronizer?.setDelegate(nil, queue: nil)
        outputSynchronizer = nil
        setSampleAcceptance(false)
        session.stopRunning()
        videoQueue.sync {}
    }

    private func appendCameraParam(_ record: CameraParamRecord) throws {
        var appendError: Error?
        metadataQueue.sync {
            do {
                try cameraParamWriter?.append(record)
            } catch {
                appendError = error
            }
        }
        if let appendError {
            throw appendError
        }
    }

    private func settleAutoParametersIfNeeded(durationSeconds: Double) async throws {
        guard durationSeconds.isFinite, durationSeconds > 0 else { return }

        let nanoseconds = UInt64(durationSeconds * 1_000_000_000)
        try await Task.sleep(nanoseconds: nanoseconds)
    }

    private func closeJSONLWriters(into warnings: inout [String]) -> RecordingCountersSnapshot {
        var counters = RecordingCountersSnapshot.zero
        var writerFailure: RecordingFinalizationFailure?

        metadataQueue.sync {
            counters = RecordingCountersSnapshot(
                frameCount: internalFrameCount,
                droppedFrameEstimate: internalDroppedFrameEstimate,
                firstPTSSeconds: firstPTSSeconds,
                lastPTSSeconds: lastPTSSeconds
            )

            do {
                try frameWriter?.close()
            } catch {
                warnings.append("frames_close_failed: \(error.localizedDescription)")
                if writerFailure == nil {
                    writerFailure = RecordingFinalizationFailure(component: "frames", message: error.localizedDescription)
                }
            }

            do {
                try cameraParamWriter?.close()
            } catch {
                warnings.append("camera_params_close_failed: \(error.localizedDescription)")
                if writerFailure == nil {
                    writerFailure = RecordingFinalizationFailure(component: "camera_params", message: error.localizedDescription)
                }
            }

            do {
                try depthFrameWriter?.close()
            } catch {
                warnings.append("depth_frames_close_failed: \(error.localizedDescription)")
                if writerFailure == nil {
                    writerFailure = RecordingFinalizationFailure(component: "depth_frames", message: error.localizedDescription)
                }
            }

            frameWriter = nil
            cameraParamWriter = nil
            depthFrameWriter = nil
        }

        if finalizingFailure == nil {
            finalizingFailure = writerFailure
        }

        return counters
    }

    @MainActor
    private func requestFailureStop(component: String, message: String) {
        var requestState = RecordingFailureStopRequestState(
            finalizingFailure: finalizingFailure,
            didBeginStopping: didBeginStopping,
            didRequestFailureStop: didRequestFailureStop
        )
        let shouldStop = requestState.requestFailureStop(component: component, message: message)
        finalizingFailure = requestState.finalizingFailure
        didRequestFailureStop = requestState.didRequestFailureStop

        guard shouldStop else { return }
        stop()
    }

    @MainActor
    private func finishManifest(extraWarnings: [String], counters: RecordingCountersSnapshot) {
        defer { clearScheduledRecordingState() }

        guard var files = captureFiles else {
            let failure = finalizingFailure ?? RecordingFinalizationFailure(component: "recording", message: "No session manifest was created")
            state = .failed(component: failure.component, message: failure.message)
            return
        }

        let now = Date()
        let duration = startedAt.map { now.timeIntervalSince($0) } ?? 0
        files.manifest = RecordingFinalizer.finalizedManifest(
            files.manifest,
            endedAt: now,
            durationSeconds: duration,
            counters: counters,
            imuSampleCount: motionLogger.sampleCount,
            extraWarnings: extraWarnings,
            failure: finalizingFailure
        )

        do {
            try sessionManager.writeManifest(files.manifest, to: files.manifestURL)
        } catch {
            state = .failed(component: "manifest", message: error.localizedDescription)
            return
        }

        captureFiles = files
        frameCount = counters.frameCount
        droppedFrameEstimate = counters.droppedFrameEstimate
        if let failure = finalizingFailure {
            state = .failed(component: failure.component, message: failure.message)
        } else {
            state = .completed(sessionURL: files.directoryURL)
        }
    }

    @MainActor
    private func clearScheduledRecordingState() {
        synchronizedRequest = nil
        scheduledCaptureGate = nil
        scheduledStopRequested = false
    }

    private func writeDeviceCapabilities(_ capabilities: DeviceCapabilities, to url: URL) throws {
        let data = try encoder.encode(capabilities)
        try data.write(to: url, options: [.atomic])
    }

    private func pixelFormatName(for format: AVCaptureDevice.Format) -> String {
        let subtype = CMFormatDescriptionGetMediaSubType(format.formatDescription)
        return fourCCName(subtype)
    }

    private func fourCCName(_ subtype: OSType) -> String {
        let bytes = [
            UInt8((subtype >> 24) & 0xff),
            UInt8((subtype >> 16) & 0xff),
            UInt8((subtype >> 8) & 0xff),
            UInt8(subtype & 0xff)
        ]

        return String(bytes: bytes, encoding: .macOSRoman) ?? "\(subtype)"
    }

    private func cameraPositionName(_ position: AVCaptureDevice.Position) -> String {
        switch position {
        case .back:
            return "back"
        case .front:
            return "front"
        case .unspecified:
            return "unspecified"
        @unknown default:
            return "unknown"
        }
    }

    private func lensName(_ deviceType: AVCaptureDevice.DeviceType) -> String {
        switch deviceType {
        case .builtInWideAngleCamera:
            return "wide"
        case .builtInUltraWideCamera:
            return "ultra_wide"
        case .builtInTelephotoCamera:
            return "telephoto"
        case .builtInTrueDepthCamera:
            return "true_depth"
        default:
            return deviceType.rawValue
        }
    }
}

extension ManualCameraController: AVCaptureVideoDataOutputSampleBufferDelegate, AVCaptureDataOutputSynchronizerDelegate {
    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        processVideoSampleBuffer(sampleBuffer, synchronizedDepth: nil)
    }

    func dataOutputSynchronizer(
        _ synchronizer: AVCaptureDataOutputSynchronizer,
        didOutput synchronizedDataCollection: AVCaptureSynchronizedDataCollection
    ) {
        guard let videoData = synchronizedDataCollection.synchronizedData(for: output) as? AVCaptureSynchronizedSampleBufferData,
              !videoData.sampleBufferWasDropped else {
            return
        }

        let depthData = synchronizedDataCollection.synchronizedData(for: depthOutput) as? AVCaptureSynchronizedDepthData
        processVideoSampleBuffer(videoData.sampleBuffer, synchronizedDepth: depthData)
    }

    private func processVideoSampleBuffer(
        _ sampleBuffer: CMSampleBuffer,
        synchronizedDepth: AVCaptureSynchronizedDepthData?
    ) {
        guard shouldAcceptSample() else { return }

        let pts = CMSampleBufferGetPresentationTimeStamp(sampleBuffer)
        let ptsSeconds = CMTimeGetSeconds(pts)
        let hostTimeSeconds = CACurrentMediaTime()
        let depthSnapshot = depthSampleSnapshot(from: synchronizedDepth, fallbackPTSSeconds: ptsSeconds)
        let syncSnapshot = synchronizedRequest == nil ? nil : syncClockProvider.snapshot()
        let syncSnapshotHostTimeSeconds = syncSnapshot == nil ? nil : CACurrentMediaTime()
        let peerClockTimeNs = syncSnapshot?.capturedAtPeerClockNs
        let scheduledSampleTiming = peerClockTimeNs.map {
            ScheduledSampleTiming(
                callbackPeerClockTimeNs: $0,
                samplePTSSeconds: ptsSeconds,
                hostTimeSeconds: syncSnapshotHostTimeSeconds ?? hostTimeSeconds
            )
        }
        let framePeerClockTimeNs = synchronizedRequest == nil ? nil : scheduledSampleTiming?.estimatedSamplePeerClockTimeNs

        if let scheduledCaptureGate, let scheduledSampleTiming {
            switch scheduledCaptureGate.decision(forSampleTiming: scheduledSampleTiming) {
            case .waitForStart:
                return
            case .record:
                break
            case .stop:
                requestScheduledStopIfNeeded()
                return
            }
        }

        switch warmupGate.recordingDecision(
            ptsSeconds: ptsSeconds,
            hostTimeSeconds: hostTimeSeconds,
            outputsStarted: didStartRecordingOutputs
        ) {
        case .discard:
            return
        case .startOutputsAndDiscard:
            do {
                try ensureRecordingOutputsStarted()
            } catch {
                DispatchQueue.main.async { [weak self] in
                    self?.requestFailureStop(component: "recording_outputs", message: error.localizedDescription)
                }
            }
            return
        case .startOutputsAndRecord:
            do {
                try ensureRecordingOutputsStarted()
            } catch {
                DispatchQueue.main.async { [weak self] in
                    self?.requestFailureStop(component: "recording_outputs", message: error.localizedDescription)
                }
                return
            }
        case .record:
            break
        }

        publishRecordingStartIfNeeded()

        do {
            try videoWriter.append(sampleBuffer: sampleBuffer)
        } catch {
            DispatchQueue.main.async { [weak self] in
                self?.requestFailureStop(component: "video", message: error.localizedDescription)
            }
            return
        }

        let duration = CMSampleBufferGetDuration(sampleBuffer)
        let durationSeconds = duration.isValid ? CMTimeGetSeconds(duration) : 0
        let scheduledStartPeerClockNs = synchronizedRequest?.schedule.scheduledStartPeerClockNs
        let syncTimeFromStartSeconds = framePeerClockTimeNs.flatMap {
            scheduledCaptureGate?.elapsedSeconds(forPeerClockTimeNs: $0)
        }

        metadataQueue.async { [weak self] in
            guard let self else { return }
            let frameID = self.internalFrameCount
            self.internalFrameCount += 1

            if self.firstPTSSeconds == nil {
                self.firstPTSSeconds = ptsSeconds
            }
            if let lastPTSSeconds = self.lastPTSSeconds {
                let interval = ptsSeconds - lastPTSSeconds
                if interval > self.targetFrameDuration * 1.5 {
                    self.internalDroppedFrameEstimate += max(1, Int(round(interval / self.targetFrameDuration)) - 1)
                }
            }
            self.lastPTSSeconds = ptsSeconds

            let record = FrameRecord(
                frameID: frameID,
                ptsSeconds: ptsSeconds,
                hostTimeSeconds: hostTimeSeconds,
                durationSeconds: durationSeconds,
                peerClockTimeNs: framePeerClockTimeNs,
                scheduledStartPeerClockNs: scheduledStartPeerClockNs,
                syncTimeFromStartSeconds: syncTimeFromStartSeconds
            )

            do {
                try self.frameWriter?.append(record)
                if let depthSnapshot {
                    let depthRecord = DepthFrameRecord(
                        depthFrameID: self.internalDepthFrameCount,
                        videoFrameID: frameID,
                        videoPTSSeconds: ptsSeconds,
                        depthPTSSeconds: depthSnapshot.depthPTSSeconds,
                        hostTimeSeconds: hostTimeSeconds,
                        width: depthSnapshot.width,
                        height: depthSnapshot.height,
                        depthDataType: depthSnapshot.depthDataType,
                        depthWasDropped: depthSnapshot.depthWasDropped,
                        droppedReason: depthSnapshot.droppedReason,
                        calibrationAvailable: depthSnapshot.calibrationAvailable,
                        timeOffsetFromVideoSeconds: depthSnapshot.depthPTSSeconds - ptsSeconds
                    )
                    self.internalDepthFrameCount += 1
                    try self.depthFrameWriter?.append(depthRecord)
                }
            } catch {
                DispatchQueue.main.async {
                    self.requestFailureStop(component: "frames", message: error.localizedDescription)
                }
                return
            }

            let publishedFrameCount = self.internalFrameCount
            let publishedDroppedEstimate = self.internalDroppedFrameEstimate
            DispatchQueue.main.async {
                self.frameCount = publishedFrameCount
                self.droppedFrameEstimate = publishedDroppedEstimate
            }
        }
    }

    private func requestScheduledStopIfNeeded() {
        guard !scheduledStopRequested else { return }
        scheduledStopRequested = true
        DispatchQueue.main.async { [weak self] in
            self?.stop()
        }
    }

    private func depthSampleSnapshot(
        from synchronizedDepth: AVCaptureSynchronizedDepthData?,
        fallbackPTSSeconds: Double
    ) -> DepthSampleSnapshot? {
        guard let synchronizedDepth else { return nil }

        let rawTimestamp = synchronizedDepth.timestamp.isValid
            ? CMTimeGetSeconds(synchronizedDepth.timestamp)
            : fallbackPTSSeconds
        let depthPTSSeconds = rawTimestamp.isFinite ? rawTimestamp : fallbackPTSSeconds

        guard !synchronizedDepth.depthDataWasDropped else {
            return DepthSampleSnapshot(
                depthPTSSeconds: depthPTSSeconds,
                width: nil,
                height: nil,
                depthDataType: nil,
                depthWasDropped: true,
                droppedReason: String(describing: synchronizedDepth.droppedReason),
                calibrationAvailable: false
            )
        }

        let depthData = synchronizedDepth.depthData
        let depthMap = depthData.depthDataMap
        return DepthSampleSnapshot(
            depthPTSSeconds: depthPTSSeconds,
            width: CVPixelBufferGetWidth(depthMap),
            height: CVPixelBufferGetHeight(depthMap),
            depthDataType: fourCCName(depthData.depthDataType),
            depthWasDropped: false,
            droppedReason: nil,
            calibrationAvailable: depthData.cameraCalibrationData != nil
        )
    }
}
