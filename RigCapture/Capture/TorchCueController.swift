import AVFoundation
import Combine
import Foundation

@MainActor
final class TorchCueController: ObservableObject {
    private var cueTask: Task<Void, Never>?

    deinit {
        cueTask?.cancel()
        Self.setTorchActive(false)
    }

    func play(_ pattern: TorchCuePattern = .threeFlashes()) {
        cueTask?.cancel()
        cueTask = Task {
            defer { Self.setTorchActive(false) }

            for step in pattern.steps {
                guard !Task.isCancelled else { return }
                Self.setTorchActive(step.isOn)
                do {
                    try await Task.sleep(for: .milliseconds(step.durationMilliseconds))
                } catch {
                    return
                }
            }
        }
    }

    func cancel() {
        cueTask?.cancel()
        cueTask = nil
        Self.setTorchActive(false)
    }

    private nonisolated static func setTorchActive(_ isActive: Bool) {
        guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
              device.hasTorch else {
            return
        }

        do {
            try device.lockForConfiguration()
            defer { device.unlockForConfiguration() }

            if isActive {
                guard device.isTorchModeSupported(.on) else { return }
                try device.setTorchModeOn(level: AVCaptureDevice.maxAvailableTorchLevel)
            } else if device.isTorchModeSupported(.off) {
                device.torchMode = .off
            }
        } catch {
            print("[RigCapture] torch cue skipped: \(error.localizedDescription)")
        }
    }
}
