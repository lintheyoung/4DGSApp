import SwiftUI
import AVFoundation

struct ContentView: View {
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

                Section("Readiness") {
                    Label(readinessText, systemImage: readinessIcon)
                        .foregroundStyle(canStartRecording ? .green : .secondary)
                }
            }
            .navigationTitle("RigCapture")
            .toolbar {
                Button("Scan", systemImage: "camera.viewfinder") {
                    scanDevice()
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
        guard selection != nil, let freeDiskBytes else {
            return false
        }

        return freeDiskBytes >= diskSpaceMonitor.minimumFreeBytes
    }

    private var readinessText: String {
        if capabilities == nil {
            return "Not scanned"
        }

        if selection == nil {
            return "No usable camera format selected"
        }

        if canStartRecording {
            return "Ready for recording setup"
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
}

#Preview {
    ContentView()
}
