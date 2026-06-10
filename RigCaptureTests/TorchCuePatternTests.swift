import XCTest
@testable import RigCapture

final class TorchCuePatternTests: XCTestCase {
    func testThreeFlashPatternUsesThreeOnOffPairs() {
        let pattern = TorchCuePattern.threeFlashes()

        XCTAssertEqual(pattern.steps.count, 6)
        XCTAssertEqual(pattern.steps.map(\.isOn), [true, false, true, false, true, false])
        XCTAssertEqual(pattern.steps.map(\.durationMilliseconds), [120, 180, 120, 180, 120, 180])
        XCTAssertEqual(pattern.totalDurationMilliseconds, 900)
    }

    func testCueDelayStartsPatternBeforeScheduledStart() {
        let pattern = TorchCuePattern.threeFlashes()
        let nowNs: UInt64 = 10_000_000_000
        let scheduledStartNs: UInt64 = 15_000_000_000

        let delayNs = TorchCueTiming.delayNs(
            nowNs: nowNs,
            scheduledStartNs: scheduledStartNs,
            pattern: pattern
        )

        XCTAssertEqual(delayNs, 4_000_000_000)
    }

    func testCueDelaySkipsWhenScheduledStartIsTooClose() {
        let pattern = TorchCuePattern.threeFlashes()

        let delayNs = TorchCueTiming.delayNs(
            nowNs: 10_000_000_000,
            scheduledStartNs: 10_500_000_000,
            pattern: pattern
        )

        XCTAssertNil(delayNs)
    }

    func testCueDelaySkipsWhenOnlyExactPatternDurationRemains() {
        let pattern = TorchCuePattern.threeFlashes()

        let delayNs = TorchCueTiming.delayNs(
            nowNs: 10_000_000_000,
            scheduledStartNs: 10_900_000_000,
            pattern: pattern
        )

        XCTAssertNil(delayNs)
    }
}
