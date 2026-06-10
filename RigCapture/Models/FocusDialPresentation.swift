import Foundation

struct FocusDialValue {
    static let range = 0.0...1.0
    static let step = 0.01
    static let maximumIndex = 100

    static func snapped(_ value: Double) -> Double {
        let clamped = min(max(value, range.lowerBound), range.upperBound)
        return Double(Int((clamped / step).rounded())) * step
    }

    static func index(for value: Double) -> Int {
        Int((snapped(value) / step).rounded())
    }

    static func value(for index: Int) -> Double {
        let clampedIndex = min(max(index, 0), maximumIndex)
        return Double(clampedIndex) * step
    }

    static func formatted(_ value: Double) -> String {
        snapped(value).formatted(.number.grouping(.never).precision(.fractionLength(2)))
    }
}

struct FocusWheelScrollMapper {
    static func index(forContentOffsetY contentOffsetY: Double, rowHeight: Double) -> Int {
        guard rowHeight.isFinite, rowHeight > 0 else {
            return 0
        }
        let roundedIndex = Int((contentOffsetY / rowHeight).rounded())
        return min(max(roundedIndex, 0), FocusDialValue.maximumIndex)
    }

    static func contentOffsetY(forIndex index: Int, rowHeight: Double) -> Double {
        guard rowHeight.isFinite, rowHeight > 0 else {
            return 0
        }
        let clampedIndex = min(max(index, 0), FocusDialValue.maximumIndex)
        return Double(clampedIndex) * rowHeight
    }

    static func value(forContentOffsetY contentOffsetY: Double, rowHeight: Double) -> Double {
        FocusDialValue.value(for: index(forContentOffsetY: contentOffsetY, rowHeight: rowHeight))
    }
}

struct FocusDialOption: Equatable, Identifiable {
    let index: Int
    let value: Double
    let label: String

    var id: Int {
        index
    }
}

struct FocusDialPresentation: Equatable {
    let valueText: String
    let selectionIndex: Int
    let options: [FocusDialOption]

    init(value: Double) {
        valueText = FocusDialValue.formatted(value)
        selectionIndex = FocusDialValue.index(for: value)
        options = (0...FocusDialValue.maximumIndex).map { index in
            let optionValue = FocusDialValue.value(for: index)
            return FocusDialOption(
                index: index,
                value: optionValue,
                label: FocusDialValue.formatted(optionValue)
            )
        }
    }
}
