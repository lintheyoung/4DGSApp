import SwiftUI
import AVFoundation

struct ContentView: View {
    @StateObject private var camera = ManualCameraController()
    @State private var capabilities: DeviceCapabilities?
    @State private var selection: CaptureFormatSelection?
    @State private var freeDiskBytes: Int64?
    @State private var permissionStatus = PermissionStatus.current(motionAvailable: nil)
    @State private var isPreviewVisible = true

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

                Section("Live Preview") {
                    if isPreviewVisible {
                        CameraPreviewView(session: camera.captureSession)
                            .aspectRatio(16.0 / 9.0, contentMode: .fit)
                            .frame(maxWidth: .infinity)
                            .background(Color.black)
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                    }

                    Toggle("Show Preview", isOn: $isPreviewVisible)
                }

                CameraTelemetryView(presentation: telemetryPresentation)

                RecordingView(
                    state: camera.state,
                    frameCount: camera.frameCount,
                    droppedFrameEstimate: camera.droppedFrameEstimate
                )

                Section("Controls") {
                    Button {
                        toggleRecording()
                    } label: {
                        Label(recordingControl.title, systemImage: recordingControl.systemImage)
                            .font(.headline)
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(!recordingControl.isEnabled)
                }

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

                    Button(recordingControl.title, systemImage: recordingControl.systemImage) {
                        toggleRecording()
                    }
                    .disabled(!recordingControl.isEnabled)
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
            print("[RigCapture] start task scheduled")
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
