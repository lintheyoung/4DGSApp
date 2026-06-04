import Foundation

struct CaptureFormatSelection: Equatable {
    let format: CaptureFormatOption
    let targetFPS: Double
    let reason: String
}

struct CaptureFormatSelector {
    func selectBestFormat(from formats: [CaptureFormatOption]) -> CaptureFormatSelection? {
        let backFormats = formats.filter { $0.cameraPosition == "back" }
        let candidates = backFormats.isEmpty ? formats : backFormats

        if let format = best120FPSFormat(from: candidates.filter({ $0.maxFPS >= 120 && $0.width >= 1920 && $0.height >= 1080 })) {
            return CaptureFormatSelection(
                format: format,
                targetFPS: 120,
                reason: "best_available_120fps_format"
            )
        }

        if let format = bestFormat(from: candidates.filter({ $0.width >= 3840 && $0.height >= 2160 && $0.maxFPS >= 60 })) {
            return CaptureFormatSelection(
                format: format,
                targetFPS: 60,
                reason: "fallback_4k60_format"
            )
        }

        guard let fallback = bestFormat(from: candidates) else {
            return nil
        }

        return CaptureFormatSelection(
            format: fallback,
            targetFPS: min(60, fallback.maxFPS),
            reason: "fallback_highest_usable_format"
        )
    }

    private func bestFormat(from formats: [CaptureFormatOption]) -> CaptureFormatOption? {
        formats.sorted { lhs, rhs in
            if lhs.maxFPS != rhs.maxFPS {
                return lhs.maxFPS > rhs.maxFPS
            }

            if lhs.pixelCount != rhs.pixelCount {
                return lhs.pixelCount > rhs.pixelCount
            }

            return lhs.stableSortKey < rhs.stableSortKey
        }.first
    }

    private func best120FPSFormat(from formats: [CaptureFormatOption]) -> CaptureFormatOption? {
        let targetFPS = 120.0
        return formats.sorted { lhs, rhs in
            let lhsExactTarget = frameRatesMatch(lhs.maxFPS, targetFPS)
            let rhsExactTarget = frameRatesMatch(rhs.maxFPS, targetFPS)
            if lhsExactTarget != rhsExactTarget {
                return lhsExactTarget
            }

            if lhs.pixelCount != rhs.pixelCount {
                return lhs.pixelCount > rhs.pixelCount
            }

            let lhsSurplus = abs(lhs.maxFPS - targetFPS)
            let rhsSurplus = abs(rhs.maxFPS - targetFPS)
            if !frameRatesMatch(lhsSurplus, rhsSurplus) {
                return lhsSurplus < rhsSurplus
            }

            return lhs.stableSortKey < rhs.stableSortKey
        }.first
    }

    private func frameRatesMatch(_ lhs: Double, _ rhs: Double) -> Bool {
        abs(lhs - rhs) <= 0.01
    }
}

private extension CaptureFormatOption {
    var pixelCount: Int {
        width * height
    }

    var stableSortKey: String {
        id
    }
}
