import AVFoundation
import Foundation

enum CameraParameterControllerHelpers {
    static func finiteClamp(_ value: Double, min minimum: Double, max maximum: Double, fallback: Double) -> Double {
        guard value.isFinite, minimum.isFinite, maximum.isFinite, fallback.isFinite, minimum <= maximum else {
            return fallback
        }

        return Swift.max(minimum, Swift.min(maximum, value))
    }
}

final class CameraParameterController {
    struct AppliedParameters {
        let record: CameraParamRecord
        let warnings: [String]
    }

    func applyParameters(to device: AVCaptureDevice, config: CaptureConfig, elapsedSeconds: Double) throws -> AppliedParameters {
        var warnings: [String] = []

        try device.lockForConfiguration()
        defer { device.unlockForConfiguration() }

        let focusLockSupported = device.isFocusModeSupported(.locked)
        if focusLockSupported {
            device.focusMode = .locked
        } else {
            warnings.append("focus_lock_unavailable")
        }

        let whiteBalanceLockSupported = device.isWhiteBalanceModeSupported(.locked)
        if whiteBalanceLockSupported {
            applyWhiteBalanceLockIfPossible(to: device, config: config, warnings: &warnings)
        } else {
            warnings.append("white_balance_lock_unavailable")
        }

        let requestedISO = config.requestedISO
        let targetISO = CameraParameterControllerHelpers.finiteClamp(
            requestedISO ?? Double(device.iso),
            min: Double(device.activeFormat.minISO),
            max: Double(device.activeFormat.maxISO),
            fallback: Double(device.iso)
        )

        let requestedExposure = config.requestedExposureDurationSeconds
        let currentExposure = CMTimeGetSeconds(device.exposureDuration)
        let requestedExposureSeconds = requestedExposure ?? currentExposure
        let targetExposure = CameraParameterControllerHelpers.finiteClamp(
            requestedExposureSeconds,
            min: CMTimeGetSeconds(device.activeFormat.minExposureDuration),
            max: CMTimeGetSeconds(device.activeFormat.maxExposureDuration),
            fallback: currentExposure
        )

        if device.isExposureModeSupported(.custom) {
            let exposureDuration = CMTime(seconds: targetExposure, preferredTimescale: 1_000_000_000)
            device.setExposureModeCustom(duration: exposureDuration, iso: Float(targetISO), completionHandler: nil)
            warnings.append("custom_exposure_pending_confirmation")
        } else {
            warnings.append("custom_exposure_unavailable")
        }

        if let requestedLensPosition = config.requestedLensPosition {
            if focusLockSupported {
                let lensPosition = Float(CameraParameterControllerHelpers.finiteClamp(
                    requestedLensPosition,
                    min: 0,
                    max: 1,
                    fallback: Double(device.lensPosition)
                ))
                device.setFocusModeLocked(lensPosition: lensPosition, completionHandler: nil)
                warnings.append("focus_lock_pending_confirmation")
            } else if !warnings.contains("focus_lock_unavailable") {
                warnings.append("focus_lock_unavailable")
            }
        }

        let zoomFactor = CameraParameterControllerHelpers.finiteClamp(
            config.zoomFactor,
            min: Double(device.minAvailableVideoZoomFactor),
            max: Double(device.maxAvailableVideoZoomFactor),
            fallback: Double(device.videoZoomFactor)
        )
        device.videoZoomFactor = CGFloat(zoomFactor)

        let whiteBalance = whiteBalanceTemperatureAndTint(from: device)
        let record = CameraParamRecord.initial(
            tSeconds: elapsedSeconds,
            requestedISO: requestedISO,
            appliedISO: Double(device.iso),
            requestedExposureDurationSeconds: requestedExposure,
            appliedExposureDurationSeconds: CMTimeGetSeconds(device.exposureDuration),
            whiteBalanceTemperature: whiteBalance.temperature,
            whiteBalanceTint: whiteBalance.tint,
            lensPosition: Double(device.lensPosition),
            zoomFactor: Double(device.videoZoomFactor),
            focusMode: modeName(device.focusMode, lockedName: "locked"),
            exposureMode: modeName(device.exposureMode, customName: "custom"),
            whiteBalanceMode: modeName(device.whiteBalanceMode, lockedName: "locked")
        )

        return AppliedParameters(record: record, warnings: warnings)
    }

    func snapshot(from device: AVCaptureDevice, elapsedSeconds: Double) -> CameraParamRecord {
        let whiteBalance = whiteBalanceTemperatureAndTint(from: device)

        return CameraParamRecord.snapshot(
            tSeconds: elapsedSeconds,
            appliedISO: Double(device.iso),
            appliedExposureDurationSeconds: CMTimeGetSeconds(device.exposureDuration),
            whiteBalanceTemperature: whiteBalance.temperature,
            whiteBalanceTint: whiteBalance.tint,
            lensPosition: Double(device.lensPosition),
            zoomFactor: Double(device.videoZoomFactor)
        )
    }

    private func applyWhiteBalanceLockIfPossible(
        to device: AVCaptureDevice,
        config: CaptureConfig,
        warnings: inout [String]
    ) {
        if let temperature = config.requestedWhiteBalanceTemperature,
           let tint = config.requestedWhiteBalanceTint {
            let requestedValues = AVCaptureDevice.WhiteBalanceTemperatureAndTintValues(
                temperature: Float(temperature),
                tint: Float(tint)
            )
            let requestedGains = device.deviceWhiteBalanceGains(for: requestedValues)
            let clampedGains = normalizedWhiteBalanceGains(requestedGains, maxGain: device.maxWhiteBalanceGain)
            device.setWhiteBalanceModeLocked(with: clampedGains, completionHandler: nil)
            warnings.append("white_balance_pending_confirmation")
        } else {
            device.setWhiteBalanceModeLocked(with: device.deviceWhiteBalanceGains, completionHandler: nil)
            warnings.append("white_balance_pending_confirmation")
        }
    }

    private func normalizedWhiteBalanceGains(
        _ gains: AVCaptureDevice.WhiteBalanceGains,
        maxGain: Float
    ) -> AVCaptureDevice.WhiteBalanceGains {
        let fallbackGain: Float = 1
        let safeMaxGain = maxGain.isFinite && maxGain >= fallbackGain ? maxGain : fallbackGain

        return AVCaptureDevice.WhiteBalanceGains(
            redGain: normalizedWhiteBalanceGain(gains.redGain, maxGain: safeMaxGain),
            greenGain: normalizedWhiteBalanceGain(gains.greenGain, maxGain: safeMaxGain),
            blueGain: normalizedWhiteBalanceGain(gains.blueGain, maxGain: safeMaxGain)
        )
    }

    private func normalizedWhiteBalanceGain(_ gain: Float, maxGain: Float) -> Float {
        guard gain.isFinite else { return 1 }
        return Swift.max(1, Swift.min(maxGain, gain))
    }

    private func whiteBalanceTemperatureAndTint(from device: AVCaptureDevice) -> (temperature: Double, tint: Double) {
        let gains = normalizedWhiteBalanceGains(
            device.deviceWhiteBalanceGains,
            maxGain: device.maxWhiteBalanceGain
        )
        let values = device.temperatureAndTintValues(for: gains)

        return (Double(values.temperature), Double(values.tint))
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
