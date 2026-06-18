import SwiftUI
import AVFoundation

struct ContentView: View {
    @StateObject private var camera = ManualCameraController()
    @StateObject private var syncProvider = PeerClockSyncProvider()
    @StateObject private var torchCueController = TorchCueController()
    @State private var capabilities: DeviceCapabilities?
    @State private var selection: CaptureFormatSelection?
    @State private var freeDiskBytes: Int64?
    @State private var permissionStatus = PermissionStatus.current(motionAvailable: nil)
    @State private var isPreviewVisible = true
    @State private var selectedCaptureMode = CaptureModePreset.backWide1080p120
    @State private var exposurePreset = ExposurePreset.auto
    @State private var usesManualISO = false
    @State private var manualISO = 100.0
    @State private var usesManualWhiteBalance = false
    @State private var manualWhiteBalanceTemperature = 5200.0
    @State private var manualWhiteBalanceTint = 0.0
    @State private var usesManualFocus = false
    @State private var manualLensPosition = 1.0
    @State private var manualZoomFactor = 1.0
    @State private var autoParameterSettleEnabled = true
    @State private var syncGroupSettings = SyncGroupSettings.default
    @State private var syncDuration = SynchronizedRecordingDuration.seconds(10)
    @State private var syncSchedule: SynchronizedRecordingSchedule?
    @State private var syncNowNs: UInt64 = 0
    @State private var syncTickerTask: Task<Void, Never>?
    @State private var syncCommandTask: Task<Void, Never>?
    @State private var rigPresenceTask: Task<Void, Never>?
    @State private var rigPresenceHeartbeatTask: Task<Void, Never>?
    @State private var rigPresenceDirectory = RigPresenceDirectory()
    @State private var rigMembers: [RigPresenceMemberSummary] = []
    @State private var pendingStartTorchCueTask: Task<Void, Never>?
    @State private var shouldPlayCompletionTorchCue = false
    @State private var handledSyncCommandIDs = Set<UUID>()
    @State private var activeDashboardSheet: DashboardSheet?

    private let scanner = DeviceCapabilityScanner()
    private let diskSpaceMonitor = DiskSpaceMonitor()
    private let syncMinimumLeadSeconds = 10.0
    private let syncSlotIntervalSeconds = 10.0
    private let rigPresenceStaleAfterNs: UInt64 = 5_000_000_000

    var body: some View {
        NavigationStack {
            CaptureDashboardView(
                captureSession: camera.captureSession,
                readinessText: readinessText,
                canStartRecording: canStartRecording,
                cameraSummary: cameraSummary,
                syncSummary: syncSummary,
                recordingSummary: recordingSummary,
                manualSummary: manualSummary,
                focusControl: focusControl,
                primaryAction: dashboardPrimaryAction,
                isPreviewVisible: isPreviewVisible,
                syncControlsDisabled: syncSchedule != nil || isBusy || isRecording,
                syncGroupSettings: $syncGroupSettings,
                syncDuration: $syncDuration,
                usesManualFocus: $usesManualFocus,
                manualLensPosition: $manualLensPosition,
                lockCurrentFocusAction: canLockCurrentFocus ? lockCurrentFocus : nil,
                requestAccessAction: needsPermissionRequest ? requestPermissions : nil,
                scanAction: scanDevice,
                primaryActionHandler: performDashboardPrimaryAction,
                exportAction: {
                    activeDashboardSheet = .recording
                },
                cameraCardAction: {
                    activeDashboardSheet = .camera
                },
                syncCardAction: {
                    activeDashboardSheet = .sync
                },
                recordingCardAction: {
                    activeDashboardSheet = .recording
                },
                manualCardAction: {
                    activeDashboardSheet = .manual
                }
            )
            .toolbar(.hidden, for: .navigationBar)
            .sheet(item: $activeDashboardSheet) { sheet in
                dashboardSheetView(for: sheet)
            }
            .onAppear {
                if capabilities == nil {
                    scanDevice()
                } else {
                    startPreviewIfPossible()
                }
                startSyncClock()
                startSyncCommandListener()
                startRigPresenceListener()
                startRigPresenceHeartbeat()
            }
            .onDisappear {
                camera.stopPreviewIfIdle()
                cancelPendingStartTorchCue()
                torchCueController.cancel()
                stopRigPresenceHeartbeat()
                stopRigPresenceListener()
                stopSyncClock()
                stopSyncCommandListener()
            }
            .onChange(of: selectedCaptureMode) { _, _ in
                scanDevice()
            }
            .onChange(of: camera.state) { _, newState in
                switch newState {
                case .idle, .failed:
                    cancelPendingStartTorchCue()
                    shouldPlayCompletionTorchCue = false
                    syncSchedule = nil
                    startPreviewIfPossible()
                case .completed:
                    let shouldCue = shouldPlayCompletionTorchCue
                    cancelPendingStartTorchCue()
                    shouldPlayCompletionTorchCue = false
                    syncSchedule = nil
                    startPreviewIfPossible()
                    if shouldCue {
                        torchCueController.play()
                    }
                case .preparing, .recording, .stopping:
                    break
                }
            }
            .onChange(of: isPreviewVisible) { _, isVisible in
                if isVisible {
                    startPreviewIfPossible()
                } else {
                    camera.stopPreviewIfIdle()
                }
            }
            .onChange(of: usesManualFocus) { _, _ in
                updatePreviewFocusIfPossible()
            }
            .onChange(of: manualLensPosition) { _, _ in
                updatePreviewFocusIfPossible()
            }
            .onChange(of: manualZoomFactor) { _, _ in
                updatePreviewFocusIfPossible()
            }
            .onChange(of: syncGroupSettings) { _, _ in
                refreshRigMembers()
                broadcastRigPresence()
            }
            .onChange(of: syncDuration) { _, _ in
                broadcastRigPresence()
            }
        }
    }

    private var cameraSummary: CaptureDashboardCameraSummary {
        CaptureDashboardCameraSummary(selection: selection)
    }

    private var syncSummary: CaptureDashboardSyncSummary {
        CaptureDashboardSyncSummary(
            presentation: synchronizedRecordingPresentation,
            groupSettings: syncGroupSettings,
            duration: syncDuration
        )
    }

    private var recordingSummary: CaptureDashboardRecordingSummary {
        CaptureDashboardRecordingSummary(
            state: camera.state,
            frameCount: camera.frameCount,
            droppedFrameEstimate: camera.droppedFrameEstimate
        )
    }

    private var manualSummary: CaptureDashboardManualSummary {
        CaptureDashboardManualSummary(
            exposurePreset: exposurePreset,
            usesManualISO: usesManualISO,
            manualISO: manualISO,
            usesManualWhiteBalance: usesManualWhiteBalance,
            manualWhiteBalanceTemperature: manualWhiteBalanceTemperature,
            manualWhiteBalanceTint: manualWhiteBalanceTint,
            usesManualFocus: usesManualFocus,
            manualLensPosition: manualLensPosition,
            manualZoomFactor: manualZoomFactor
        )
    }

    private var focusControl: CaptureDashboardFocusControlPresentation {
        CaptureDashboardFocusControlPresentation(
            usesManualFocus: usesManualFocus,
            manualLensPosition: manualLensPosition,
            observedLensPosition: camera.latestCameraParam?.lensPosition
        )
    }

    private var dashboardPrimaryAction: CaptureDashboardPrimaryActionPresentation {
        CaptureDashboardPrimaryActionPresentation(
            recordingControl: recordingControl,
            syncCanArm: synchronizedRecordingPresentation.canArm
        )
    }

    @ViewBuilder
    private func dashboardSheetView(for sheet: DashboardSheet) -> some View {
        switch sheet {
        case .camera:
            CameraDashboardSheet(
                selectedCaptureMode: $selectedCaptureMode,
                isPreviewVisible: $isPreviewVisible,
                capabilities: capabilities,
                selection: selection,
                freeDiskBytes: freeDiskBytes,
                minimumFreeBytes: diskSpaceMonitor.minimumFreeBytes,
                permissionStatus: permissionStatus,
                isDisabled: isRecording || isBusy
            )
        case .sync:
            SyncDashboardSheet(
                presentation: synchronizedRecordingPresentation,
                groupSettings: $syncGroupSettings,
                duration: $syncDuration,
                isArmed: syncSchedule != nil,
                isBusy: isBusy,
                armAction: armSynchronizedRecording,
                cancelAction: cancelSynchronizedRecording
            )
        case .recording:
            RecordingDashboardSheet(
                state: camera.state,
                frameCount: camera.frameCount,
                droppedFrameEstimate: camera.droppedFrameEstimate,
                readinessText: readinessText
            )
        case .manual:
            ManualDashboardSheet(
                exposurePreset: $exposurePreset,
                usesManualISO: $usesManualISO,
                manualISO: $manualISO,
                usesManualWhiteBalance: $usesManualWhiteBalance,
                manualWhiteBalanceTemperature: $manualWhiteBalanceTemperature,
                manualWhiteBalanceTint: $manualWhiteBalanceTint,
                usesManualFocus: $usesManualFocus,
                manualLensPosition: $manualLensPosition,
                manualZoomFactor: $manualZoomFactor,
                autoParameterSettleEnabled: $autoParameterSettleEnabled,
                telemetryPresentation: telemetryPresentation,
                observedLensPosition: camera.latestCameraParam?.lensPosition,
                lockCurrentFocusAction: canLockCurrentFocus ? lockCurrentFocus : nil,
                isDisabled: isRecording || isBusy
            )
        }
    }

    private var canStartRecording: Bool {
        guard selection != nil,
              let freeDiskBytes,
              freeDiskBytes >= diskSpaceMonitor.minimumFreeBytes,
              capabilities?.microphoneAvailable == true,
              AVCaptureDevice.authorizationStatus(for: .video) == .authorized,
              AVCaptureDevice.authorizationStatus(for: .audio) == .authorized else {
            return false
        }

        return true
    }

    private var recordingControl: RecordingControlPresentation {
        RecordingControlPresentation(state: camera.state, canStartRecording: canStartRecording)
    }

    private var telemetryPresentation: CameraTelemetryPresentation {
        CameraTelemetryPresentation(
            record: camera.latestCameraParam,
            targetFPS: selection?.targetFPS,
            frameCount: camera.frameCount,
            droppedFrameEstimate: camera.droppedFrameEstimate
        )
    }

    private var synchronizedRecordingPresentation: SynchronizedRecordingPresentation {
        SynchronizedRecordingPresentation(
            snapshot: syncProvider.latestSnapshot,
            schedule: syncSchedule,
            nowNs: syncNowNs,
            groupSettings: syncGroupSettings,
            peers: syncProvider.latestPeers,
            rigMembers: rigMembers
        )
    }

    private var canLockCurrentFocus: Bool {
        !usesManualFocus &&
            !isRecording &&
            !isBusy &&
            camera.latestCameraParam?.lensPosition != nil
    }

    private var isRecording: Bool {
        if case .recording = camera.state {
            return true
        }

        return false
    }

    private var isBusy: Bool {
        switch camera.state {
        case .preparing, .stopping:
            return true
        case .idle, .recording, .completed, .failed:
            return false
        }
    }

    private var currentManualSettings: ManualCaptureSettings {
        let isoMode: ManualCaptureSettings.ISOMode = usesManualISO ? .manual(manualISO) : .auto
        let whiteBalanceMode: ManualCaptureSettings.WhiteBalanceMode = usesManualWhiteBalance
            ? .manual(temperature: manualWhiteBalanceTemperature, tint: manualWhiteBalanceTint)
            : .lockCurrent
        let focusMode: ManualCaptureSettings.FocusMode = usesManualFocus ? .manual(manualLensPosition) : .lockCurrent

        return ManualCaptureSettings(
            exposureMode: exposurePreset.exposureMode,
            isoMode: isoMode,
            whiteBalanceMode: whiteBalanceMode,
            focusMode: focusMode,
            zoomFactor: manualZoomFactor,
            autoParameterSettleEnabled: autoParameterSettleEnabled
        )
    }

    private var needsPermissionRequest: Bool {
        AVCaptureDevice.authorizationStatus(for: .video) == .notDetermined ||
            AVCaptureDevice.authorizationStatus(for: .audio) == .notDetermined
    }

    private var readinessText: String {
        if capabilities == nil {
            return "Not scanned"
        }

        if selection == nil {
            return "No usable camera format selected"
        }

        if AVCaptureDevice.authorizationStatus(for: .video) != .authorized {
            return "Camera access is required before recording"
        }

        if AVCaptureDevice.authorizationStatus(for: .audio) != .authorized {
            return "Microphone access is required before recording"
        }

        if capabilities?.microphoneAvailable != true {
            return "No microphone available for audio recording"
        }

        if canStartRecording {
            return "Ready to record"
        }

        return "Low disk space"
    }

    private func scanDevice() {
        let scannedCapabilities = scanner.scan()
        capabilities = scannedCapabilities
        selection = selectedCaptureMode.selectBestFormat(from: scannedCapabilities.formats)
        freeDiskBytes = diskSpaceMonitor.freeBytes()
        permissionStatus = PermissionStatus.current(motionAvailable: scannedCapabilities.motionAvailable)
        startPreviewIfPossible()
    }

    private func requestPermissions() {
        Task {
            _ = await AVCaptureDevice.requestAccess(for: .video)
            _ = await AVCaptureDevice.requestAccess(for: .audio)
            await MainActor.run {
                permissionStatus = PermissionStatus.current(motionAvailable: capabilities?.motionAvailable)
                scanDevice()
            }
        }
    }

    private func startPreviewIfPossible() {
        guard isPreviewVisible,
              !isBusy,
              !isRecording,
              AVCaptureDevice.authorizationStatus(for: .video) == .authorized,
              let selection else {
            return
        }

        let config = currentManualSettings.captureConfig(
            selectedFormat: selection.format,
            targetFPS: selection.targetFPS
        )

        Task {
            await camera.preparePreview(config: config)
        }
    }

    private func updatePreviewFocusIfPossible() {
        guard isPreviewVisible, !isBusy, !isRecording else { return }
        camera.updatePreviewFocus(
            lensPosition: usesManualFocus ? manualLensPosition : nil,
            zoomFactor: manualZoomFactor
        )
    }

    private func lockCurrentFocus() {
        guard !isRecording, !isBusy else { return }
        let nextLensPosition = FocusDialValue.snapped(camera.latestCameraParam?.lensPosition ?? manualLensPosition)
        manualLensPosition = nextLensPosition
        usesManualFocus = true

        guard isPreviewVisible else { return }
        camera.updatePreviewFocus(
            lensPosition: nextLensPosition,
            zoomFactor: manualZoomFactor
        )
    }

    private func performDashboardPrimaryAction() {
        switch dashboardPrimaryAction.mode {
        case .armSynchronizedRecording:
            armSynchronizedRecording()
        case .startLocalRecording:
            toggleRecording()
        case .stopRecording:
            camera.stop()
        case .disabled:
            return
        }
    }

    private func toggleRecording() {
        print("[RigCapture] recording control tapped; state=\(camera.state); canStart=\(canStartRecording); isBusy=\(isBusy)")
        guard !isBusy else { return }

        if isRecording {
            print("[RigCapture] stop requested")
            camera.stop()
            return
        }

        guard canStartRecording, let selection else {
            print("[RigCapture] start ignored; readiness guard failed")
            return
        }
        shouldPlayCompletionTorchCue = false

        let config = currentManualSettings.captureConfig(
            selectedFormat: selection.format,
            targetFPS: selection.targetFPS
        )

        Task {
            print("[RigCapture] start task scheduled")
            await camera.start(config: config, selectionReason: selection.reason)
            await MainActor.run {
                freeDiskBytes = diskSpaceMonitor.freeBytes()
            }
        }
    }

    private func armSynchronizedRecording() {
        print("[RigCapture] sync arm tapped; state=\(camera.state); canStart=\(canStartRecording); isBusy=\(isBusy)")
        guard !isBusy, canStartRecording, let selection else { return }
        guard syncGroupSettings.canArmSynchronizedRecording else {
            print("[RigCapture] sync arm ignored; local role=\(syncGroupSettings.role.rawValue)")
            return
        }

        let snapshot = syncProvider.snapshot()
        guard snapshot.status == .synced, snapshot.peerCount > 0 else {
            print("[RigCapture] sync arm ignored; PeerClock status=\(snapshot.status), peers=\(snapshot.peerCount)")
            return
        }

        let scheduler = SynchronizedRecordingScheduler(
            minimumLeadSeconds: syncMinimumLeadSeconds,
            slotIntervalSeconds: syncSlotIntervalSeconds
        )
        let schedule = scheduler.schedule(
            nowNs: snapshot.capturedAtPeerClockNs,
            duration: syncDuration
        )
        let payload = SynchronizedRecordingCommandPayload(
            commandID: UUID(),
            issuedAtPeerClockNs: snapshot.capturedAtPeerClockNs,
            schedule: schedule,
            groupID: syncGroupSettings.normalizedGroupID,
            senderRole: syncGroupSettings.role,
            schemaVersion: 2
        )
        handledSyncCommandIDs.insert(payload.commandID)
        let request = makeScheduledRecordingRequest(
            schedule: schedule,
            clockSnapshot: snapshot
        )

        Task {
            do {
                try await syncProvider.broadcastRecordingCommand(payload)
            } catch {
                print("[RigCapture] sync command broadcast failed: \(error)")
                await MainActor.run {
                    _ = handledSyncCommandIDs.remove(payload.commandID)
                }
                return
            }

            await MainActor.run {
                startScheduledRecording(
                    request: request,
                    selection: selection,
                    source: "local command \(payload.commandID.uuidString)"
                )
            }
        }
    }

    private func cancelSynchronizedRecording() {
        cancelPendingStartTorchCue()
        shouldPlayCompletionTorchCue = false
        syncSchedule = nil
        if isBusy || isRecording {
            camera.stop()
        }
    }

    private func startSyncClock() {
        camera.setSyncClockProvider(syncProvider)
        guard syncTickerTask == nil else { return }

        syncTickerTask = Task {
            await syncProvider.start()
            while !Task.isCancelled {
                let snapshot = syncProvider.snapshot()
                await MainActor.run {
                    syncNowNs = snapshot.capturedAtPeerClockNs
                    refreshRigMembers(nowNs: snapshot.capturedAtPeerClockNs)
                }
                try? await Task.sleep(for: .milliseconds(100))
            }
        }
    }

    private func startSyncCommandListener() {
        guard syncCommandTask == nil else { return }

        let commands = syncProvider.recordingCommands
        syncCommandTask = Task {
            for await (sender, payload) in commands {
                await MainActor.run {
                    handleSynchronizedRecordingCommand(payload, sender: sender)
                }
            }
        }
    }

    private func stopSyncCommandListener() {
        syncCommandTask?.cancel()
        syncCommandTask = nil
    }

    private func startRigPresenceListener() {
        guard rigPresenceTask == nil else { return }

        let updates = syncProvider.rigPresenceUpdates
        rigPresenceTask = Task {
            for await (_, payload) in updates {
                await MainActor.run {
                    handleRigPresence(payload)
                }
            }
        }
    }

    private func stopRigPresenceListener() {
        rigPresenceTask?.cancel()
        rigPresenceTask = nil
        rigPresenceDirectory.removeAll()
        rigMembers = []
    }

    private func startRigPresenceHeartbeat() {
        guard rigPresenceHeartbeatTask == nil else { return }

        rigPresenceHeartbeatTask = Task { @MainActor in
            while !Task.isCancelled {
                broadcastRigPresence()
                refreshRigMembers()
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }

    private func stopRigPresenceHeartbeat() {
        rigPresenceHeartbeatTask?.cancel()
        rigPresenceHeartbeatTask = nil
    }

    private func handleRigPresence(_ payload: RigPresencePayload) {
        let snapshot = syncProvider.snapshot()
        if payload.senderPeerID == snapshot.localPeerID {
            return
        }

        rigPresenceDirectory.upsert(
            payload,
            receivedAtPeerClockNs: snapshot.capturedAtPeerClockNs
        )
        refreshRigMembers(nowNs: snapshot.capturedAtPeerClockNs)
    }

    private func refreshRigMembers(nowNs: UInt64? = nil) {
        let currentNowNs = nowNs ?? syncProvider.snapshot().capturedAtPeerClockNs
        rigMembers = rigPresenceDirectory.members(
            matching: syncGroupSettings,
            nowPeerClockNs: currentNowNs,
            staleAfterNs: rigPresenceStaleAfterNs
        )
    }

    private func broadcastRigPresence() {
        guard let payload = makeRigPresencePayload() else {
            return
        }

        Task {
            do {
                try await syncProvider.broadcastRigPresence(payload)
            } catch {
                print("[RigCapture] rig presence broadcast failed: \(error)")
            }
        }
    }

    private func makeRigPresencePayload() -> RigPresencePayload? {
        let snapshot = syncProvider.snapshot()
        guard let localPeerID = snapshot.localPeerID else {
            return nil
        }

        return RigPresencePayload(
            senderPeerID: localPeerID,
            groupID: syncGroupSettings.normalizedGroupID,
            role: syncGroupSettings.role,
            isReady: canStartRecording && !isBusy && !isRecording,
            durationSeconds: syncDuration.seconds,
            issuedAtPeerClockNs: snapshot.capturedAtPeerClockNs
        )
    }

    private func stopSyncClock() {
        syncTickerTask?.cancel()
        syncTickerTask = nil
        Task {
            await syncProvider.stop()
        }
    }

    private func handleSynchronizedRecordingCommand(
        _ payload: SynchronizedRecordingCommandPayload,
        sender: String
    ) {
        guard syncGroupSettings.matches(commandGroupID: payload.groupID) else {
            print("[RigCapture] sync command ignored; sender=\(sender), command group=\(payload.groupID ?? "legacy"), local group=\(syncGroupSettings.normalizedGroupID)")
            return
        }

        guard syncGroupSettings.canFollowRemoteRecordingCommand else {
            print("[RigCapture] sync command ignored; local role=\(syncGroupSettings.role.rawValue)")
            return
        }

        guard !handledSyncCommandIDs.contains(payload.commandID) else {
            return
        }

        handledSyncCommandIDs.insert(payload.commandID)

        print("[RigCapture] sync command received from \(sender); command=\(payload.commandID), slot=\(payload.schedule.slotID), group=\(payload.groupID ?? "legacy")")
        guard !isBusy, !isRecording, canStartRecording, let selection else {
            print("[RigCapture] sync command ignored; state=\(camera.state), canStart=\(canStartRecording), isBusy=\(isBusy)")
            return
        }

        let snapshot = syncProvider.snapshot()
        guard snapshot.status == .synced, snapshot.peerCount > 0 else {
            print("[RigCapture] sync command ignored; PeerClock status=\(snapshot.status), peers=\(snapshot.peerCount)")
            return
        }

        let minimumLeadNs: UInt64 = 500_000_000
        guard payload.schedule.scheduledStartPeerClockNs > snapshot.capturedAtPeerClockNs.addingReportingOverflow(minimumLeadNs).partialValue else {
            print("[RigCapture] sync command ignored; scheduled start is too close or already passed")
            return
        }

        if let durationSeconds = payload.schedule.durationSeconds {
            syncDuration = .seconds(durationSeconds)
        } else {
            syncDuration = .manual
        }

        let request = makeScheduledRecordingRequest(
            schedule: payload.schedule,
            clockSnapshot: snapshot
        )
        startScheduledRecording(
            request: request,
            selection: selection,
            source: "remote command \(payload.commandID.uuidString)"
        )
    }

    private func makeScheduledRecordingRequest(
        schedule: SynchronizedRecordingSchedule,
        clockSnapshot: SyncClockSnapshot
    ) -> SynchronizedRecordingRequest {
        return SynchronizedRecordingRequest(
            schedule: schedule,
            clockSnapshot: clockSnapshot
        )
    }

    private func startScheduledRecording(
        request: SynchronizedRecordingRequest,
        selection: CaptureFormatSelection,
        source: String
    ) {
        syncSchedule = request.schedule
        syncNowNs = request.clockSnapshot.capturedAtPeerClockNs
        shouldPlayCompletionTorchCue = true
        scheduleStartTorchCue(for: request)

        let config = currentManualSettings.captureConfig(
            selectedFormat: selection.format,
            targetFPS: selection.targetFPS
        )

        Task {
            print("[RigCapture] scheduled start task scheduled; \(source), slot=\(request.schedule.slotID)")
            await camera.startScheduled(
                config: config,
                selectionReason: selection.reason,
                request: request
            )
            await MainActor.run {
                freeDiskBytes = diskSpaceMonitor.freeBytes()
            }
        }
    }

    private func scheduleStartTorchCue(for request: SynchronizedRecordingRequest) {
        cancelPendingStartTorchCue()

        let pattern = TorchCuePattern.threeFlashes()
        let snapshot = syncProvider.snapshot()
        guard let delayNs = TorchCueTiming.delayNs(
            nowNs: snapshot.capturedAtPeerClockNs,
            scheduledStartNs: request.schedule.scheduledStartPeerClockNs,
            pattern: pattern
        ) else {
            return
        }

        pendingStartTorchCueTask = Task {
            do {
                try await Task.sleep(nanoseconds: delayNs)
            } catch {
                return
            }

            guard !Task.isCancelled else { return }
            await MainActor.run {
                torchCueController.play(pattern)
            }
        }
    }

    private func cancelPendingStartTorchCue() {
        pendingStartTorchCueTask?.cancel()
        pendingStartTorchCueTask = nil
    }
}

private enum DashboardSheet: Identifiable {
    case camera
    case sync
    case recording
    case manual

    var id: String {
        switch self {
        case .camera:
            return "camera"
        case .sync:
            return "sync"
        case .recording:
            return "recording"
        case .manual:
            return "manual"
        }
    }
}

struct CaptureModePickerView: View {
    @Binding var selectedMode: CaptureModePreset

    var body: some View {
        Section("Capture Mode") {
            Picker("Camera", selection: $selectedMode) {
                ForEach(CaptureModePreset.allCases) { mode in
                    Text(mode.title).tag(mode)
                }
            }
        }
    }
}

struct ManualCaptureControlsView: View {
    @Binding var exposurePreset: ExposurePreset
    @Binding var usesManualISO: Bool
    @Binding var manualISO: Double
    @Binding var usesManualWhiteBalance: Bool
    @Binding var manualWhiteBalanceTemperature: Double
    @Binding var manualWhiteBalanceTint: Double
    @Binding var usesManualFocus: Bool
    @Binding var manualLensPosition: Double
    @Binding var manualZoomFactor: Double
    @Binding var autoParameterSettleEnabled: Bool
    let observedLensPosition: Double?
    let lockCurrentFocusAction: (() -> Void)?

    var body: some View {
        Section("Manual Controls") {
            Picker("Shutter", selection: $exposurePreset) {
                ForEach(ExposurePreset.allCases) { preset in
                    Text(preset.title).tag(preset)
                }
            }

            Toggle("Manual ISO", isOn: $usesManualISO)
            if usesManualISO {
                LabeledContent("ISO", value: manualISO.formatted(.number.precision(.fractionLength(0))))
                Slider(value: $manualISO, in: 50...1600, step: 10)
            }

            Toggle("Manual White Balance", isOn: $usesManualWhiteBalance)
            if usesManualWhiteBalance {
                LabeledContent("Temperature", value: "\(manualWhiteBalanceTemperature.formatted(.number.precision(.fractionLength(0)))) K")
                Slider(value: $manualWhiteBalanceTemperature, in: 2500...7500, step: 50)

                LabeledContent("Tint", value: manualWhiteBalanceTint.formatted(.number.precision(.fractionLength(0))))
                Slider(value: $manualWhiteBalanceTint, in: -50...50, step: 1)
            }

            Toggle("Manual Focus", isOn: $usesManualFocus)
            if usesManualFocus {
                FocusDialView(value: $manualLensPosition)
            } else {
                LabeledContent("Auto Lens", value: observedLensText)
                Button("Lock Current Focus") {
                    lockCurrentFocusAction?()
                }
                .disabled(lockCurrentFocusAction == nil)
            }

            LabeledContent("Zoom", value: "\(manualZoomFactor.formatted(.number.precision(.fractionLength(2))))x")
            Slider(value: $manualZoomFactor, in: 1...3, step: 0.01)

            Toggle("Auto Settle", isOn: $autoParameterSettleEnabled)
        }
    }

    private var observedLensText: String {
        guard let observedLensPosition else {
            return "--"
        }
        return FocusDialValue.formatted(observedLensPosition)
    }
}

#Preview {
    ContentView()
}
