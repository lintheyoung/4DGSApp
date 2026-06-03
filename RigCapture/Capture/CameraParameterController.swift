import AVFoundation
import Foundation

final class CameraParameterController {
    struct AppliedParameters {
        let record: CameraParamRecord
        let warnings: [String]
    }

    func applyParameters(to device: AVCaptureDevice, config: CaptureConfig, elapsedSeconds: Double) throws -> AppliedParameters {
        var warnings: [String] = []

        try device.lockForConfiguration()
        defer { device.unlockForConfiguration() }

        if device.isFocusModeSupported(.locked) {
            device.focusMode = .locked
        } else {
            warnings.append("focus_lock_unavailable")
        }

        if device.isWhiteBalanceModeSupported(.locked) {
            device.whiteBalanceMode = .locked
        } else {
            warnings.append("white_balance_lock_unavailable")
        }

        let requestedISO = config.requestedISO
        let appliedISO = clamp(
            requestedISO ?? Double(device.iso),
            min: Double(device.activeFormat.minISO),
            max: Double(device.activeFormat.maxISO)
        )

        let requestedExposure = config.requestedExposureDurationSeconds
        let currentExposure = CMTimeGetSeconds(device.exposureDuration)
        let requestedExposureSeconds = requestedExposure ?? currentExposure
        let appliedExposure = clamp(
            requestedExposureSeconds,
            min: CMTimeGetSeconds(device.activeFormat.minExposureDuration),
            max: CMTimeGetSeconds(device.activeFormat.maxExposureDuration)
        )

        if device.isExposureModeSupported(.custom) {
            let exposureDuration = CMTime(seconds: appliedExposure, preferredTimescale: 1_000_000_000)
            device.setExposureModeCustom(duration: exposureDuration, iso: Float(appliedISO), completionHandler: nil)
        } else {
            warnings.append("custom_exposure_unavailable")
        }

        if let requestedLensPosition = config.requestedLensPosition {
            if device.isFocusModeSupported(.locked) {
                let lensPosition = Float(clamp(requestedLensPosition, min: 0, max: 1))
                device.setFocusModeLocked(lensPosition: lensPosition, completionHandler: nil)
            } else if !warnings.contains("focus_lock_unavailable") {
                warnings.append("focus_lock_unavailable")
            }
        }

        let zoomFactor = clamp(
            config.zoomFactor,
            min: Double(device.minAvailableVideoZoomFactor),
            max: Double(device.maxAvailableVideoZoomFactor)
        )
        device.videoZoomFactor = CGFloat(zoomFactor)

        let record = CameraParamRecord.initial(
            tSeconds: elapsedSeconds,
            requestedISO: requestedISO,
            appliedISO: appliedISO,
            requestedExposureDurationSeconds: requestedExposure,
            appliedExposureDurationSeconds: appliedExposure,
            whiteBalanceTemperature: config.requestedWhiteBalanceTemperature ?? 0,
            whiteBalanceTint: config.requestedWhiteBalanceTint ?? 0,
            lensPosition: Double(device.lensPosition),
            zoomFactor: Double(device.videoZoomFactor),
            focusMode: modeName(device.focusMode, lockedName: "locked"),
            exposureMode: modeName(device.exposureMode, customName: "custom"),
            whiteBalanceMode: modeName(device.whiteBalanceMode, lockedName: "locked")
        )

        return AppliedParameters(record: record, warnings: warnings)
    }

    func snapshot(from device: AVCaptureDevice, elapsedSeconds: Double) -> CameraParamRecord {
        CameraParamRecord.snapshot(
            tSeconds: elapsedSeconds,
            appliedISO: Double(device.iso),
            appliedExposureDurationSeconds: CMTimeGetSeconds(device.exposureDuration),
            whiteBalanceTemperature: 0,
            whiteBalanceTint: 0,
            lensPosition: Double(device.lensPosition),
            zoomFactor: Double(device.videoZoomFactor)
        )
    }

    private func clamp(_ value: Double, min minimum: Double, max maximum: Double) -> Double {
        Swift.max(minimum, Swift.min(maximum, value))
    }

    private func modeName(_ mode: AVCaptureDevice.FocusMode, lockedName: String) -> String {
        mode == .locked ? lockedName : String(mode.rawValue)
    }

    private func modeName(_ mode: AVCaptureDevice.ExposureMode, customName: String) -> String {
        mode == .custom ? customName : String(mode.rawValue)
    }

    private func modeName(_ mode: AVCaptureDevice.WhiteBalanceMode, lockedName: String) -> String {
        mode == .locked ? lockedName : String(mode.rawValue)
    }
}
