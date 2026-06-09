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
    let autoParameterSettleDurationSeconds: Double

    enum CodingKeys: String, CodingKey {
        case selectedFormat = "selected_format"
        case targetFPS = "target_fps"
        case requestedISO = "requested_iso"
        case requestedExposureDurationSeconds = "requested_exposure_duration_seconds"
        case requestedWhiteBalanceTemperature = "requested_white_balance_temperature"
        case requestedWhiteBalanceTint = "requested_white_balance_tint"
        case requestedLensPosition = "requested_lens_position"
        case zoomFactor = "zoom_factor"
        case autoParameterSettleDurationSeconds = "auto_parameter_settle_duration_seconds"
    }

    static func manualHighFPSDefault(
        selectedFormat: CaptureFormatOption,
        targetFPS: Double
    ) -> CaptureConfig {
        CaptureConfig(
            selectedFormat: selectedFormat,
            targetFPS: targetFPS,
            requestedISO: nil,
            requestedExposureDurationSeconds: nil,
            requestedWhiteBalanceTemperature: nil,
            requestedWhiteBalanceTint: nil,
            requestedLensPosition: nil,
            zoomFactor: 1.0,
            autoParameterSettleDurationSeconds: 1.5
        )
    }
}

struct ManualCaptureSettings: Equatable {
    enum ExposureMode: Equatable {
        case auto
        case preset(Double)
    }

    enum ISOMode: Equatable {
        case auto
        case manual(Double)
    }

    enum WhiteBalanceMode: Equatable {
        case lockCurrent
        case manual(temperature: Double, tint: Double)
    }

    enum FocusMode: Equatable {
        case lockCurrent
        case manual(Double)
    }

    let exposureMode: ExposureMode
    let isoMode: ISOMode
    let whiteBalanceMode: WhiteBalanceMode
    let focusMode: FocusMode
    let zoomFactor: Double
    let autoParameterSettleEnabled: Bool

    static let `default` = ManualCaptureSettings(
        exposureMode: .auto,
        isoMode: .auto,
        whiteBalanceMode: .lockCurrent,
        focusMode: .lockCurrent,
        zoomFactor: 1.0,
        autoParameterSettleEnabled: true
    )

    func captureConfig(selectedFormat: CaptureFormatOption, targetFPS: Double) -> CaptureConfig {
        let exposureSeconds: Double?
        switch exposureMode {
        case .auto:
            exposureSeconds = nil
        case .preset(let value):
            exposureSeconds = value
        }

        let iso: Double?
        switch isoMode {
        case .auto:
            iso = nil
        case .manual(let value):
            iso = value
        }

        let whiteBalanceTemperature: Double?
        let whiteBalanceTint: Double?
        switch whiteBalanceMode {
        case .lockCurrent:
            whiteBalanceTemperature = nil
            whiteBalanceTint = nil
        case .manual(let temperature, let tint):
            whiteBalanceTemperature = temperature
            whiteBalanceTint = tint
        }

        let lensPosition: Double?
        switch focusMode {
        case .lockCurrent:
            lensPosition = nil
        case .manual(let value):
            lensPosition = value
        }

        return CaptureConfig(
            selectedFormat: selectedFormat,
            targetFPS: targetFPS,
            requestedISO: iso,
            requestedExposureDurationSeconds: exposureSeconds,
            requestedWhiteBalanceTemperature: whiteBalanceTemperature,
            requestedWhiteBalanceTint: whiteBalanceTint,
            requestedLensPosition: lensPosition,
            zoomFactor: zoomFactor,
            autoParameterSettleDurationSeconds: autoParameterSettleEnabled ? 1.5 : 0
        )
    }
}

enum ExposurePreset: String, CaseIterable, Identifiable {
    case auto
    case oneSixtieth
    case oneOneTwentieth
    case oneTwoFortieth
    case oneFourEightieth
    case oneOneThousandth

    var id: String { rawValue }

    var title: String {
        switch self {
        case .auto:
            return "Auto"
        case .oneSixtieth:
            return "1/60 s"
        case .oneOneTwentieth:
            return "1/120 s"
        case .oneTwoFortieth:
            return "1/240 s"
        case .oneFourEightieth:
            return "1/480 s"
        case .oneOneThousandth:
            return "1/1000 s"
        }
    }

    var durationSeconds: Double? {
        switch self {
        case .auto:
            return nil
        case .oneSixtieth:
            return 1.0 / 60.0
        case .oneOneTwentieth:
            return 1.0 / 120.0
        case .oneTwoFortieth:
            return 1.0 / 240.0
        case .oneFourEightieth:
            return 1.0 / 480.0
        case .oneOneThousandth:
            return 1.0 / 1000.0
        }
    }

    var exposureMode: ManualCaptureSettings.ExposureMode {
        guard let durationSeconds else {
            return .auto
        }

        return .preset(durationSeconds)
    }
}
