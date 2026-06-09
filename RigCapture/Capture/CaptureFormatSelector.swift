import Foundation

struct CaptureFormatSelection: Equatable {
    let format: CaptureFormatOption
    let targetFPS: Double
    let reason: String
}

struct CaptureFormatSelector {
    private let preferredTargetFPS: Double
    private let preferredCameraPosition: String
    private let preferredLens: String?
    private let allowLowerFPSFallback: Bool
    private let requiresDepthData: Bool

    init(
        preferredTargetFPS: Double = 120,
        preferredCameraPosition: String = "front",
        preferredLens: String? = "true_depth",
        allowLowerFPSFallback: Bool = false,
        requiresDepthData: Bool = false
    ) {
        self.preferredTargetFPS = preferredTargetFPS
        self.preferredCameraPosition = preferredCameraPosition
        self.preferredLens = preferredLens
        self.allowLowerFPSFallback = allowLowerFPSFallback
        self.requiresDepthData = requiresDepthData
    }

    func selectBestFormat(from formats: [CaptureFormatOption]) -> CaptureFormatSelection? {
        let positionCandidates = formats.filter { $0.cameraPosition == preferredCameraPosition }
        let lensScopedCandidates: [CaptureFormatOption]
        if let preferredLens {
            let lensCandidates = positionCandidates.filter { $0.lens == preferredLens }
            lensScopedCandidates = lensCandidates.isEmpty ? positionCandidates : lensCandidates
        } else {
            lensScopedCandidates = positionCandidates
        }

        let candidates = requiresDepthData
            ? lensScopedCandidates.filter { !$0.depthFormats.isEmpty }
            : lensScopedCandidates
        guard !candidates.isEmpty else {
            return nil
        }

        if let selection = bestHighFPSSelection(from: candidates, targetFPS: preferredTargetFPS) {
            return selection
        }

        if !frameRatesMatch(preferredTargetFPS, 120),
           let selection = bestHighFPSSelection(from: candidates, targetFPS: 120) {
            return selection
        }

        guard allowLowerFPSFallback else {
            return nil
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

    private func bestHighFPSSelection(from formats: [CaptureFormatOption], targetFPS: Double) -> CaptureFormatSelection? {
        guard targetFPS.isFinite, targetFPS > 0 else {
            return nil
        }

        guard let format = bestPreferredFPSFormat(
            from: formats.filter { $0.maxFPS >= targetFPS && $0.width >= 1920 && $0.height >= 1080 },
            targetFPS: targetFPS
        ) else {
            return nil
        }

        return CaptureFormatSelection(
            format: format,
            targetFPS: targetFPS,
            reason: "best_available_\(formattedFPS(targetFPS))fps\(requiresDepthData ? "_depth" : "")_format"
        )
    }

    private func bestPreferredFPSFormat(from formats: [CaptureFormatOption], targetFPS: Double) -> CaptureFormatOption? {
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

    private func formattedFPS(_ fps: Double) -> String {
        let rounded = fps.rounded()
        if frameRatesMatch(fps, rounded) {
            return String(Int(rounded))
        }

        return String(format: "%.2f", fps)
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
