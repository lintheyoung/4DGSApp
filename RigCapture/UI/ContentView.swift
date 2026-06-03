import SwiftUI
import AVFoundation

struct ContentView: View {
    @StateObject private var camera = ManualCameraController()
    @State private var capabilities: DeviceCapabilities?
    @State private var selection: CaptureFormatSelection?
    @State private var freeDiskBytes: Int64?
    @State private var permissionStatus = PermissionStatus.current(motionAvailable: nil)

    private let scanner = DeviceCapabilityScanner()
    private let selector = CaptureFormatSelector()
    private let diskSpaceMonitor = DiskSpaceMonitor()

    var body: some View {
        NavigationStack {
            List {
                DeviceStatusView(
                    capabilities: capabilities,
                    selection: selection,
                    freeDiskBytes: freeDiskBytes,
                    minimumFreeBytes: diskSpaceMonitor.minimumFreeBytes
                )

                PermissionStatusView(status: permissionStatus)

                CaptureConfigView(selection: selection)

                RecordingView(
                    state: camera.state,
                    frameCount: camera.frameCount,
                    droppedFrameEstimate: camera.droppedFrameEstimate
                )

                Section("Readiness") {
                    Label(readinessText, systemImage: readinessIcon)
                        .foregroundStyle(canStartRecording ? .green : .secondary)
                }

                ExportView(state: camera.state)
            }
            .navigationTitle("RigCapture")
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button("Scan", systemImage: "camera.viewfinder") {
                        scanDevice()
                    }

                    if needsPermissionRequest {
                        Button("Request Access", systemImage: "lock.open") {
                            requestPermissions()
                        }
                    }

                    Button(recordButtonTitle, systemImage: recordButtonIcon) {
                        toggleRecording()
                    }
                    .disabled(!canUseRecordButton)
                }
            }
            .onAppear {
                if capabilities == nil {
                    scanDevice()
                }
            }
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

    private var canUseRecordButton: Bool {
        (isRecording || canStartRecording) && !isBusy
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

    private var needsPermissionRequest: Bool {
        AVCaptureDevice.authorizationStatus(for: .video) == .notDetermined ||
            AVCaptureDevice.authorizationStatus(for: .audio) == .notDetermined
    }

    private var recordButtonTitle: String {
        isRecording ? "Stop" : "Record"
    }

    private var recordButtonIcon: String {
        isRecording ? "stop.circle" : "record.circle"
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

    private var readinessIcon: String {
        canStartRecording ? "checkmark.circle.fill" : "exclamationmark.circle"
    }

    private func scanDevice() {
        let scannedCapabilities = scanner.scan()
        capabilities = scannedCapabilities
        selection = selector.selectBestFormat(from: scannedCapabilities.formats)
        freeDiskBytes = diskSpaceMonitor.freeBytes()
        permissionStatus = PermissionStatus.current(motionAvailable: scannedCapabilities.motionAvailable)
    }

    private func requestPermissions() {
        Task {
            _ = await AVCaptureDevice.requestAccess(for: .video)
            _ = await AVCaptureDevice.requestAccess(for: .audio)
            await MainActor.run {
                permissionStatus = PermissionStatus.current(motionAvailable: capabilities?.motionAvailable)
            }
        }
    }

    private func toggleRecording() {
        guard !isBusy else { return }

        if isRecording {
            camera.stop()
            return
        }

        guard canStartRecording, let selection else { return }
        let config = CaptureConfig(
            selectedFormat: selection.format,
            targetFPS: selection.targetFPS,
            requestedISO: nil,
            requestedExposureDurationSeconds: 1.0 / max(selection.targetFPS * 2.0, 1),
            requestedWhiteBalanceTemperature: nil,
            requestedWhiteBalanceTint: nil,
            requestedLensPosition: nil,
            zoomFactor: 1.0
        )

        Task {
            await camera.start(config: config, selectionReason: selection.reason)
            await MainActor.run {
                freeDiskBytes = diskSpaceMonitor.freeBytes()
            }
        }
    }
}

#Preview {
    ContentView()
}
