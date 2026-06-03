import Foundation

struct CaptureConfig: Codable, Equatable {
    let selectedFormat: CaptureFormatOption
    let targetFPS: Double
    let requestedISO: Double?
    let requestedExposureDurationSeconds: Double?
    let requestedWhiteBalanceTemperature: Double?
    let requestedWhiteBalanceTint: Double?
    let requestedLensPosition: Double?
    let zoomFactor: Double

    enum CodingKeys: String, CodingKey {
        case selectedFormat = "selected_format"
        case targetFPS = "target_fps"
        case requestedISO = "requested_iso"
        case requestedExposureDurationSeconds = "requested_exposure_duration_seconds"
        case requestedWhiteBalanceTemperature = "requested_white_balance_temperature"
        case requestedWhiteBalanceTint = "requested_white_balance_tint"
        case requestedLensPosition = "requested_lens_position"
        case zoomFactor = "zoom_factor"
    }
}
