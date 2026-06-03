import Foundation

struct CaptureFormatOption: Codable, Equatable, Identifiable {
    var id: String { "\(cameraPosition)-\(lens)-\(width)x\(height)-\(maxFPS)" }
    let cameraPosition: String
    let lens: String
    let width: Int
    let height: Int
    let minFPS: Double
    let maxFPS: Double
    let supportsCustomExposure: Bool
    let supportsWhiteBalanceLock: Bool
    let supportsFocusLock: Bool

    enum CodingKeys: String, CodingKey {
        case cameraPosition = "camera_position"
        case lens
        case width
        case height
        case minFPS = "min_fps"
        case maxFPS = "max_fps"
        case supportsCustomExposure = "supports_custom_exposure"
        case supportsWhiteBalanceLock = "supports_white_balance_lock"
        case supportsFocusLock = "supports_focus_lock"
    }
}
