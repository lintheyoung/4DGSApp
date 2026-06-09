import Foundation

struct CaptureFormatOption: Codable, Equatable, Identifiable {
    var id: String {
        [
            deviceUniqueID ?? "unknown_device",
            formatIdentifier ?? "unknown_format",
            formatIndex.map(String.init) ?? "unknown_format_index",
            frameRateRangeIndex.map(String.init) ?? "unknown_range_index",
            pixelFormat ?? "unknown_pixel_format",
            cameraPosition,
            lens,
            "\(width)x\(height)",
            "\(minFPS)-\(maxFPS)"
        ].joined(separator: "-")
    }

    let deviceUniqueID: String?
    let formatIndex: Int?
    let frameRateRangeIndex: Int?
    let pixelFormat: String?
    let formatIdentifier: String?
    let cameraPosition: String
    let lens: String
    let width: Int
    let height: Int
    let minFPS: Double
    let maxFPS: Double
    let supportsCustomExposure: Bool
    let supportsWhiteBalanceLock: Bool
    let supportsFocusLock: Bool
    let depthFormats: [DepthFormatOption]

    init(
        deviceUniqueID: String? = nil,
        formatIndex: Int? = nil,
        frameRateRangeIndex: Int? = nil,
        pixelFormat: String? = nil,
        formatIdentifier: String? = nil,
        cameraPosition: String,
        lens: String,
        width: Int,
        height: Int,
        minFPS: Double,
        maxFPS: Double,
        supportsCustomExposure: Bool,
        supportsWhiteBalanceLock: Bool,
        supportsFocusLock: Bool,
        depthFormats: [DepthFormatOption] = []
    ) {
        self.deviceUniqueID = deviceUniqueID
        self.formatIndex = formatIndex
        self.frameRateRangeIndex = frameRateRangeIndex
        self.pixelFormat = pixelFormat
        self.formatIdentifier = formatIdentifier
        self.cameraPosition = cameraPosition
        self.lens = lens
        self.width = width
        self.height = height
        self.minFPS = minFPS
        self.maxFPS = maxFPS
        self.supportsCustomExposure = supportsCustomExposure
        self.supportsWhiteBalanceLock = supportsWhiteBalanceLock
        self.supportsFocusLock = supportsFocusLock
        self.depthFormats = depthFormats
    }

    enum CodingKeys: String, CodingKey {
        case deviceUniqueID = "device_unique_id"
        case formatIndex = "format_index"
        case frameRateRangeIndex = "frame_rate_range_index"
        case pixelFormat = "pixel_format"
        case formatIdentifier = "format_identifier"
        case cameraPosition = "camera_position"
        case lens
        case width
        case height
        case minFPS = "min_fps"
        case maxFPS = "max_fps"
        case supportsCustomExposure = "supports_custom_exposure"
        case supportsWhiteBalanceLock = "supports_white_balance_lock"
        case supportsFocusLock = "supports_focus_lock"
        case depthFormats = "depth_formats"
    }
}
