import AVFoundation
import CoreMedia
import XCTest
@testable import RigCapture

final class CaptureFormatSelectorTests: XCTestCase {
    func testDefaultSelectorPrefersFront120FPSForFrontCameraTestBuild() {
        let selection = CaptureFormatSelector().selectBestFormat(from: [
            format(cameraPosition: "back", lens: "wide", width: 1920, height: 1080, maxFPS: 120),
            format(cameraPosition: "front", lens: "true_depth", width: 1920, height: 1080, maxFPS: 120)
        ])

        XCTAssertEqual(selection?.format.cameraPosition, "front")
        XCTAssertEqual(selection?.format.lens, "true_depth")
        XCTAssertEqual(selection?.targetFPS, 120)
        XCTAssertEqual(selection?.reason, "best_available_120fps_format")
    }

    func testDefaultSelectorPrefersTrueDepthWhenFrontWideAndTrueDepthBothSupport120FPS() {
        let selection = CaptureFormatSelector().selectBestFormat(from: [
            format(cameraPosition: "front", lens: "wide", width: 1920, height: 1080, maxFPS: 120),
            format(cameraPosition: "front", lens: "true_depth", width: 1920, height: 1080, maxFPS: 120)
        ])

        XCTAssertEqual(selection?.format.lens, "true_depth")
        XCTAssertEqual(selection?.targetFPS, 120)
    }

    func testDepthRequiredSelectorPrefers1080p60FormatWithDepthOver120FPSWithoutDepth() {
        let selection = CaptureFormatSelector(preferredTargetFPS: 60, requiresDepthData: true).selectBestFormat(from: [
            format(cameraPosition: "front", lens: "true_depth", width: 1920, height: 1080, maxFPS: 120),
            format(
                cameraPosition: "front",
                lens: "true_depth",
                width: 1920,
                height: 1080,
                maxFPS: 60,
                depthFormats: [
                    depthFormat(width: 640, height: 360, maxFPS: 30)
                ]
            )
        ])

        XCTAssertEqual(selection?.format.width, 1920)
        XCTAssertEqual(selection?.format.height, 1080)
        XCTAssertEqual(selection?.format.maxFPS, 60)
        XCTAssertEqual(selection?.targetFPS, 60)
        XCTAssertEqual(selection?.reason, "best_available_60fps_depth_format")
    }

    func testDepthModeCanRequireExact1080pInsteadOfChoosingTallerFormat() {
        let selection = CaptureFormatSelector(
            preferredTargetFPS: 60,
            preferredWidth: 1920,
            preferredHeight: 1080,
            requiresExactResolution: true,
            requiresDepthData: true
        ).selectBestFormat(from: [
            format(
                cameraPosition: "front",
                lens: "true_depth",
                width: 1920,
                height: 1440,
                maxFPS: 60,
                depthFormats: [
                    depthFormat(width: 640, height: 480, maxFPS: 30)
                ]
            ),
            format(
                cameraPosition: "front",
                lens: "true_depth",
                width: 1920,
                height: 1080,
                maxFPS: 60,
                depthFormats: [
                    depthFormat(width: 640, height: 360, maxFPS: 30)
                ]
            )
        ])

        XCTAssertEqual(selection?.format.width, 1920)
        XCTAssertEqual(selection?.format.height, 1080)
        XCTAssertEqual(selection?.targetFPS, 60)
    }

    func testCaptureModePresetsSelectExpectedCameraModes() {
        let formats = [
            format(cameraPosition: "back", lens: "wide", width: 1920, height: 1080, maxFPS: 120),
            format(cameraPosition: "front", lens: "true_depth", width: 1920, height: 1080, maxFPS: 120),
            format(
                cameraPosition: "front",
                lens: "true_depth",
                width: 1920,
                height: 1080,
                maxFPS: 60,
                depthFormats: [
                    depthFormat(width: 640, height: 360, maxFPS: 30)
                ]
            )
        ]

        let back = CaptureModePreset.backWide1080p120.selectBestFormat(from: formats)
        XCTAssertEqual(back?.format.cameraPosition, "back")
        XCTAssertEqual(back?.format.lens, "wide")
        XCTAssertEqual(back?.targetFPS, 120)

        let front = CaptureModePreset.frontTrueDepth1080p120.selectBestFormat(from: formats)
        XCTAssertEqual(front?.format.cameraPosition, "front")
        XCTAssertEqual(front?.format.lens, "true_depth")
        XCTAssertEqual(front?.targetFPS, 120)

        let depth = CaptureModePreset.frontTrueDepth1080p60Depth.selectBestFormat(from: formats)
        XCTAssertEqual(depth?.format.cameraPosition, "front")
        XCTAssertEqual(depth?.format.lens, "true_depth")
        XCTAssertEqual(depth?.targetFPS, 60)
        XCTAssertFalse(depth?.format.depthFormats.isEmpty ?? true)
    }

    func testDefaultSelectorDoesNotFallBackTo60FPSForFrontCameraTestBuild() {
        let selection = CaptureFormatSelector().selectBestFormat(from: [
            format(cameraPosition: "front", lens: "true_depth", width: 1920, height: 1080, maxFPS: 60),
            format(cameraPosition: "back", lens: "wide", width: 1920, height: 1080, maxFPS: 120)
        ])

        XCTAssertNil(selection)
    }

    func testPrefers120FPSOver4K60() {
        let selection = CaptureFormatSelector().selectBestFormat(from: [
            format(width: 3840, height: 2160, maxFPS: 60),
            format(width: 1920, height: 1080, maxFPS: 120)
        ])

        XCTAssertEqual(selection?.format.width, 1920)
        XCTAssertEqual(selection?.format.height, 1080)
        XCTAssertEqual(selection?.targetFPS, 120)
        XCTAssertEqual(selection?.reason, "best_available_120fps_format")
    }

    func testFallsBackTo4K60When120Unavailable() {
        let selection = CaptureFormatSelector(allowLowerFPSFallback: true).selectBestFormat(from: [
            format(width: 1920, height: 1080, maxFPS: 30),
            format(width: 3840, height: 2160, maxFPS: 60)
        ])

        XCTAssertEqual(selection?.format.width, 3840)
        XCTAssertEqual(selection?.format.height, 2160)
        XCTAssertEqual(selection?.targetFPS, 60)
        XCTAssertEqual(selection?.reason, "fallback_4k60_format")
    }

    func testIgnoresSub1080HighFPSWhen1080OrBetterExists() {
        let selection = CaptureFormatSelector().selectBestFormat(from: [
            format(width: 1280, height: 720, maxFPS: 240),
            format(width: 1920, height: 1080, maxFPS: 120)
        ])

        XCTAssertEqual(selection?.format.width, 1920)
        XCTAssertEqual(selection?.format.height, 1080)
        XCTAssertEqual(selection?.targetFPS, 120)
        XCTAssertEqual(selection?.reason, "best_available_120fps_format")
    }

    func testPrefersHigherResolutionBeforeSurplusFPSIn120FPSTier() {
        let selection = CaptureFormatSelector().selectBestFormat(from: [
            format(width: 1920, height: 1080, maxFPS: 240),
            format(width: 3840, height: 2160, maxFPS: 120)
        ])

        XCTAssertEqual(selection?.format.width, 3840)
        XCTAssertEqual(selection?.format.height, 2160)
        XCTAssertEqual(selection?.targetFPS, 120)
        XCTAssertEqual(selection?.reason, "best_available_120fps_format")
    }

    func testPrefersExact120FPSFormatOver240FPSWhenResolutionMatches() {
        let selection = CaptureFormatSelector().selectBestFormat(from: [
            format(width: 1920, height: 1080, maxFPS: 240),
            format(width: 1920, height: 1080, maxFPS: 120)
        ])

        XCTAssertEqual(selection?.format.width, 1920)
        XCTAssertEqual(selection?.format.height, 1080)
        XCTAssertEqual(selection?.format.maxFPS, 120)
        XCTAssertEqual(selection?.targetFPS, 120)
        XCTAssertEqual(selection?.reason, "best_available_120fps_format")
    }

    func testCanPreferExact240FPSFormatForHighFPSTestBuild() {
        let selection = CaptureFormatSelector(preferredTargetFPS: 240).selectBestFormat(from: [
            format(width: 1920, height: 1080, maxFPS: 120),
            format(width: 1920, height: 1080, maxFPS: 240)
        ])

        XCTAssertEqual(selection?.format.width, 1920)
        XCTAssertEqual(selection?.format.height, 1080)
        XCTAssertEqual(selection?.format.maxFPS, 240)
        XCTAssertEqual(selection?.targetFPS, 240)
        XCTAssertEqual(selection?.reason, "best_available_240fps_format")
    }

    func testPreferred240FPSFallsBackTo120FPSWhenUnavailable() {
        let selection = CaptureFormatSelector(preferredTargetFPS: 240).selectBestFormat(from: [
            format(width: 3840, height: 2160, maxFPS: 60),
            format(width: 1920, height: 1080, maxFPS: 120)
        ])

        XCTAssertEqual(selection?.format.width, 1920)
        XCTAssertEqual(selection?.format.height, 1080)
        XCTAssertEqual(selection?.targetFPS, 120)
        XCTAssertEqual(selection?.reason, "best_available_120fps_format")
    }

    func testFormatIdentityDistinguishesDuplicateSummaries() {
        let first = format(
            width: 1920,
            height: 1080,
            maxFPS: 120,
            deviceUniqueID: "device-a",
            formatIndex: 3,
            frameRateRangeIndex: 1,
            pixelFormat: "420f"
        )
        let second = format(
            width: 1920,
            height: 1080,
            maxFPS: 120,
            deviceUniqueID: "device-a",
            formatIndex: 4,
            frameRateRangeIndex: 1,
            pixelFormat: "420f"
        )

        XCTAssertEqual(first.deviceUniqueID, "device-a")
        XCTAssertEqual(first.formatIndex, 3)
        XCTAssertEqual(first.frameRateRangeIndex, 1)
        XCTAssertEqual(first.pixelFormat, "420f")
        XCTAssertNotEqual(first.id, second.id)
    }

    private func format(
        cameraPosition: String = "front",
        lens: String = "true_depth",
        width: Int,
        height: Int,
        minFPS: Double = 30,
        maxFPS: Double,
        deviceUniqueID: String? = nil,
        formatIndex: Int? = nil,
        frameRateRangeIndex: Int? = nil,
        pixelFormat: String? = nil,
        depthFormats: [DepthFormatOption] = []
    ) -> CaptureFormatOption {
        CaptureFormatOption(
            deviceUniqueID: deviceUniqueID,
            formatIndex: formatIndex,
            frameRateRangeIndex: frameRateRangeIndex,
            pixelFormat: pixelFormat,
            cameraPosition: cameraPosition,
            lens: lens,
            width: width,
            height: height,
            minFPS: minFPS,
            maxFPS: maxFPS,
            supportsCustomExposure: true,
            supportsWhiteBalanceLock: true,
            supportsFocusLock: true,
            depthFormats: depthFormats
        )
    }

    private func depthFormat(
        width: Int,
        height: Int,
        minFPS: Double = 1,
        maxFPS: Double
    ) -> DepthFormatOption {
        DepthFormatOption(
            formatIndex: 0,
            frameRateRangeIndex: 0,
            pixelFormat: "hdep",
            width: width,
            height: height,
            minFPS: minFPS,
            maxFPS: maxFPS
        )
    }
}

final class CaptureFormatIdentityTests: XCTestCase {
    func testScannerIdentifierMatchesCapabilityScannerScheme() {
        XCTAssertEqual(
            CaptureFormatIdentity.scannerIdentifier(
                deviceUniqueID: "device-a",
                formatIndex: 2,
                frameRateRangeIndex: 1,
                pixelFormat: "420f"
            ),
            "device-a-format-2-range-1-420f"
        )
    }

    func testIndexedFrameRateRangeRequiresTargetCoverageAndMatchingBounds() {
        XCTAssertTrue(
            CaptureFormatIdentity.indexedFrameRateRangeMatchesOption(
                minFPS: 29.9998,
                maxFPS: 120.0002,
                optionMinFPS: 30,
                optionMaxFPS: 120,
                targetFPS: 120
            )
        )

        XCTAssertFalse(
            CaptureFormatIdentity.indexedFrameRateRangeMatchesOption(
                minFPS: 24,
                maxFPS: 120,
                optionMinFPS: 30,
                optionMaxFPS: 120,
                targetFPS: 120
            )
        )

        XCTAssertFalse(
            CaptureFormatIdentity.indexedFrameRateRangeMatchesOption(
                minFPS: 30,
                maxFPS: 60,
                optionMinFPS: 30,
                optionMaxFPS: 60,
                targetFPS: 120
            )
        )
    }

    func testFrameDurationOverrideIsOnlyNeededForSurplusFrameRateFormats() {
        XCTAssertFalse(CaptureFormatIdentity.requiresFrameDurationOverride(optionMaxFPS: 120, targetFPS: 120))
        XCTAssertTrue(CaptureFormatIdentity.requiresFrameDurationOverride(optionMaxFPS: 240, targetFPS: 120))
        XCTAssertFalse(CaptureFormatIdentity.requiresFrameDurationOverride(optionMaxFPS: 60, targetFPS: 120))
    }

    func testTargetFrameDurationUsesExactIntegralFPSRatio() {
        let duration = CaptureFormatIdentity.targetFrameDuration(
            targetFPS: 120,
            optionMinFPS: 1,
            optionMaxFPS: 120
        )

        XCTAssertEqual(duration?.value, 1)
        XCTAssertEqual(duration?.timescale, 120)
        XCTAssertEqual(CMTimeGetSeconds(duration ?? .zero), 1.0 / 120.0, accuracy: 0.000001)
    }

    func testTargetFrameDurationRejectsFPSOutsideFormatRange() {
        XCTAssertNil(
            CaptureFormatIdentity.targetFrameDuration(
                targetFPS: 120,
                optionMinFPS: 1,
                optionMaxFPS: 60
            )
        )
    }
}

final class CaptureCameraDiscoveryPreferenceTests: XCTestCase {
    func testScannerDiscoversFrontAndBackCameraTypes() {
        XCTAssertEqual(CaptureCameraDiscoveryPreference.positions, [.back, .front])
        XCTAssertEqual(
            CaptureCameraDiscoveryPreference.deviceTypes,
            [.builtInWideAngleCamera, .builtInUltraWideCamera, .builtInTelephotoCamera, .builtInTrueDepthCamera]
        )
    }
}
