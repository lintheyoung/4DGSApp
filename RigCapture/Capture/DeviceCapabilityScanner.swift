import AVFoundation
import CoreMedia
import CoreMotion
import Foundation
import UIKit

struct DeviceCapabilityScanner {
    func scan() -> DeviceCapabilities {
        DeviceCapabilities(
            schemaVersion: 1,
            deviceName: UIDevice.current.name,
            systemVersion: UIDevice.current.systemVersion,
            formats: scanCameraFormats(),
            microphoneAvailable: AVCaptureDevice.default(for: .audio) != nil,
            motionAvailable: motionManager.isDeviceMotionAvailable,
            freeDiskBytes: availableDiskBytes()
        )
    }

    private let motionManager = CMMotionManager()

    private func scanCameraFormats() -> [CaptureFormatOption] {
        let discovery = AVCaptureDevice.DiscoverySession(
            deviceTypes: [
                .builtInWideAngleCamera,
                .builtInUltraWideCamera,
                .builtInTelephotoCamera
            ],
            mediaType: .video,
            position: .back
        )

        return discovery.devices.flatMap { device in
            device.formats.enumerated().flatMap { formatIndex, format in
                let dimensions = CMVideoFormatDescriptionGetDimensions(format.formatDescription)
                let pixelFormat = pixelFormatName(for: format)

                return format.videoSupportedFrameRateRanges.enumerated().map { rangeIndex, range in
                    CaptureFormatOption(
                        deviceUniqueID: device.uniqueID,
                        formatIndex: formatIndex,
                        frameRateRangeIndex: rangeIndex,
                        pixelFormat: pixelFormat,
                        formatIdentifier: "\(device.uniqueID)-format-\(formatIndex)-range-\(rangeIndex)-\(pixelFormat)",
                        cameraPosition: cameraPositionName(device.position),
                        lens: lensName(device.deviceType),
                        width: Int(dimensions.width),
                        height: Int(dimensions.height),
                        minFPS: range.minFrameRate,
                        maxFPS: range.maxFrameRate,
                        supportsCustomExposure: device.isExposureModeSupported(.custom),
                        supportsWhiteBalanceLock: device.isWhiteBalanceModeSupported(.locked),
                        supportsFocusLock: device.isFocusModeSupported(.locked)
                    )
                }
            }
        }
    }

    private func pixelFormatName(for format: AVCaptureDevice.Format) -> String {
        let subtype = CMFormatDescriptionGetMediaSubType(format.formatDescription)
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
        default:
            return deviceType.rawValue
        }
    }

    private func availableDiskBytes() -> Int64 {
        do {
            let values = try FileManager.default
                .urls(for: .documentDirectory, in: .userDomainMask)[0]
                .resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])

            return values.volumeAvailableCapacityForImportantUsage ?? 0
        } catch {
            return 0
        }
    }
}
