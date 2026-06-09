import Foundation

struct DepthFormatOption: Codable, Equatable, Identifiable {
    var id: String {
        [
            formatIndex.map(String.init) ?? "unknown_depth_format_index",
            frameRateRangeIndex.map(String.init) ?? "unknown_depth_range_index",
            pixelFormat ?? "unknown_depth_pixel_format",
            "\(width)x\(height)",
            "\(minFPS)-\(maxFPS)"
        ].joined(separator: "-")
    }

    let formatIndex: Int?
    let frameRateRangeIndex: Int?
    let pixelFormat: String?
    let width: Int
    let height: Int
    let minFPS: Double
    let maxFPS: Double

    enum CodingKeys: String, CodingKey {
        case formatIndex = "format_index"
        case frameRateRangeIndex = "frame_rate_range_index"
        case pixelFormat = "pixel_format"
        case width
        case height
        case minFPS = "min_fps"
        case maxFPS = "max_fps"
    }
}
