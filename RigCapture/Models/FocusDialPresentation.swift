import Foundation

struct FocusDialValue {
    static let range = 0.0...1.0
    static let step = 0.01

    static func snapped(_ value: Double) -> Double {
        let clamped = min(max(value, range.lowerBound), range.upperBound)
        return Double(Int((clamped / step).rounded())) * step
    }

    static func formatted(_ value: Double) -> String {
        snapped(value).formatted(.number.grouping(.never).precision(.fractionLength(2)))
    }
}

struct FocusDialTick: Equatable, Identifiable {
    let index: Int
    let value: Double
    let isMajor: Bool

    var id: Int {
        index
    }
}

struct FocusDialPresentation: Equatable {
    let valueText: String
    let ticks: [FocusDialTick]

    init(value: Double) {
        valueText = FocusDialValue.formatted(value)
        ticks = (0...100).map { index in
            FocusDialTick(
                index: index,
                value: Double(index) * FocusDialValue.step,
                isMajor: index.isMultiple(of: 10)
            )
        }
    }
}
