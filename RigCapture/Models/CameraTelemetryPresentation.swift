import Foundation

struct CameraTelemetryPresentation: Equatable {
    let targetFPS: String
    let frames: String
    let droppedFrames: String
    let iso: String
    let exposure: String
    let whiteBalance: String
    let lensPosition: String
    let zoom: String

    init(
        record: CameraParamRecord?,
        targetFPS: Double?,
        frameCount: Int,
        droppedFrameEstimate: Int
    ) {
        self.targetFPS = Self.formatFPS(targetFPS)
        frames = "\(frameCount)"
        droppedFrames = "\(droppedFrameEstimate)"

        guard let record else {
            iso = "--"
            exposure = "--"
            whiteBalance = "--"
            lensPosition = "--"
            zoom = "--"
            return
        }

        iso = Self.formatRounded(record.appliedISO)
        exposure = Self.formatExposure(record.appliedExposureDurationSeconds)
        whiteBalance = "\(Self.formatRounded(record.whiteBalanceTemperature)) K / \(Self.formatDecimal(record.whiteBalanceTint, digits: 1))"
        lensPosition = Self.formatDecimal(record.lensPosition, digits: 2)
        zoom = "\(Self.formatDecimal(record.zoomFactor, digits: 2))x"
    }

    private static func formatFPS(_ value: Double?) -> String {
        guard let value, value.isFinite else { return "--" }
        return "\(formatRounded(value)) fps"
    }

    private static func formatExposure(_ seconds: Double) -> String {
        guard seconds.isFinite, seconds > 0 else { return "--" }

        let reciprocal = 1.0 / seconds
        if reciprocal >= 2, reciprocal.isFinite {
            return "1/\(formatRounded(reciprocal)) s"
        }

        return "\(formatDecimal(seconds, digits: 3)) s"
    }

    private static func formatRounded(_ value: Double) -> String {
        guard value.isFinite else { return "--" }
        return String(format: "%.0f", value)
    }

    private static func formatDecimal(_ value: Double, digits: Int) -> String {
        guard value.isFinite else { return "--" }
        return String(format: "%.\(digits)f", value)
    }
}
