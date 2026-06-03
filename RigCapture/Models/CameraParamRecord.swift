import Foundation

struct CameraParamRecord: Codable, Equatable {
    let kind: String
    let tSeconds: Double
    let requestedISO: Double?
    let appliedISO: Double
    let requestedExposureDurationSeconds: Double?
    let appliedExposureDurationSeconds: Double
    let whiteBalanceTemperature: Double
    let whiteBalanceTint: Double
    let lensPosition: Double
    let zoomFactor: Double
    let focusMode: String?
    let exposureMode: String?
    let whiteBalanceMode: String?

    enum CodingKeys: String, CodingKey {
        case kind
        case tSeconds = "t_seconds"
        case requestedISO = "requested_iso"
        case appliedISO = "applied_iso"
        case requestedExposureDurationSeconds = "requested_exposure_duration_seconds"
        case appliedExposureDurationSeconds = "applied_exposure_duration_seconds"
        case whiteBalanceTemperature = "white_balance_temperature"
        case whiteBalanceTint = "white_balance_tint"
        case lensPosition = "lens_position"
        case zoomFactor = "zoom_factor"
        case focusMode = "focus_mode"
        case exposureMode = "exposure_mode"
        case whiteBalanceMode = "white_balance_mode"
    }

    static func initial(
        tSeconds: Double,
        requestedISO: Double?,
        appliedISO: Double,
        requestedExposureDurationSeconds: Double?,
        appliedExposureDurationSeconds: Double,
        whiteBalanceTemperature: Double,
        whiteBalanceTint: Double,
        lensPosition: Double,
        zoomFactor: Double,
        focusMode: String,
        exposureMode: String,
        whiteBalanceMode: String
    ) -> CameraParamRecord {
        CameraParamRecord(
            kind: "initial",
            tSeconds: tSeconds,
            requestedISO: requestedISO,
            appliedISO: appliedISO,
            requestedExposureDurationSeconds: requestedExposureDurationSeconds,
            appliedExposureDurationSeconds: appliedExposureDurationSeconds,
            whiteBalanceTemperature: whiteBalanceTemperature,
            whiteBalanceTint: whiteBalanceTint,
            lensPosition: lensPosition,
            zoomFactor: zoomFactor,
            focusMode: focusMode,
            exposureMode: exposureMode,
            whiteBalanceMode: whiteBalanceMode
        )
    }

    static func snapshot(
        tSeconds: Double,
        appliedISO: Double,
        appliedExposureDurationSeconds: Double,
        whiteBalanceTemperature: Double,
        whiteBalanceTint: Double,
        lensPosition: Double,
        zoomFactor: Double
    ) -> CameraParamRecord {
        CameraParamRecord(
            kind: "snapshot",
            tSeconds: tSeconds,
            requestedISO: nil,
            appliedISO: appliedISO,
            requestedExposureDurationSeconds: nil,
            appliedExposureDurationSeconds: appliedExposureDurationSeconds,
            whiteBalanceTemperature: whiteBalanceTemperature,
            whiteBalanceTint: whiteBalanceTint,
            lensPosition: lensPosition,
            zoomFactor: zoomFactor,
            focusMode: nil,
            exposureMode: nil,
            whiteBalanceMode: nil
        )
    }
}
