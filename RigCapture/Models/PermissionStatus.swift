import AVFoundation
import Foundation

struct PermissionState: Equatable {
    let displayText: String

    init(authorizationStatus: AVAuthorizationStatus) {
        switch authorizationStatus {
        case .authorized:
            displayText = "Authorized"
        case .notDetermined:
            displayText = "Not requested"
        case .denied:
            displayText = "Denied"
        case .restricted:
            displayText = "Restricted"
        @unknown default:
            displayText = "Unknown"
        }
    }

    init(motionAvailable: Bool?) {
        guard let motionAvailable else {
            displayText = "Not scanned"
            return
        }

        displayText = motionAvailable ? "Available" : "Unavailable"
    }
}

struct PermissionStatus: Equatable {
    let camera: PermissionState
    let microphone: PermissionState
    let motion: PermissionState

    init(
        cameraAuthorizationStatus: AVAuthorizationStatus,
        microphoneAuthorizationStatus: AVAuthorizationStatus,
        motionAvailable: Bool?
    ) {
        camera = PermissionState(authorizationStatus: cameraAuthorizationStatus)
        microphone = PermissionState(authorizationStatus: microphoneAuthorizationStatus)
        motion = PermissionState(motionAvailable: motionAvailable)
    }

    static func current(motionAvailable: Bool?) -> PermissionStatus {
        PermissionStatus(
            cameraAuthorizationStatus: AVCaptureDevice.authorizationStatus(for: .video),
            microphoneAuthorizationStatus: AVCaptureDevice.authorizationStatus(for: .audio),
            motionAvailable: motionAvailable
        )
    }
}
