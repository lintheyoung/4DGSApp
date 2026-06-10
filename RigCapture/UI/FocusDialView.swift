import SwiftUI
import UIKit

struct FocusDialView: View {
    @Binding var value: Double

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("Lens Position")
                Spacer()
                Text(FocusDialValue.formatted(value))
                    .font(.body.monospacedDigit())
                    .foregroundStyle(.secondary)
            }

            LiveFocusWheelView(value: $value)
                .frame(height: 126)

            HStack {
                Text("Far 0.00")
                Spacer()
                Text("Near 1.00")
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .padding(.vertical, 6)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Lens Position")
        .accessibilityValue(FocusDialValue.formatted(value))
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment:
                setSelectionIndex(FocusDialValue.index(for: value) + 1)
            case .decrement:
                setSelectionIndex(FocusDialValue.index(for: value) - 1)
            @unknown default:
                break
            }
        }
    }

    private func setSelectionIndex(_ index: Int) {
        value = FocusDialValue.value(for: index)
    }
}

private struct LiveFocusWheelView: UIViewRepresentable {
    @Binding var value: Double

    private let rowHeight: CGFloat = 36

    func makeUIView(context: Context) -> FocusWheelUIKitView {
        let view = FocusWheelUIKitView(rowHeight: rowHeight)
        view.scrollView.delegate = context.coordinator
        view.configure(options: FocusDialPresentation(value: value).options)
        view.setIndex(FocusDialValue.index(for: value), animated: false)
        return view
    }

    func updateUIView(_ uiView: FocusWheelUIKitView, context: Context) {
        context.coordinator.value = $value
        uiView.configure(options: FocusDialPresentation(value: value).options)

        let index = FocusDialValue.index(for: value)
        context.coordinator.lastIndex = index

        if !uiView.isUserScrolling {
            uiView.setIndex(index, animated: false)
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(value: $value, rowHeight: rowHeight)
    }

    final class Coordinator: NSObject, UIScrollViewDelegate {
        var value: Binding<Double>
        var lastIndex: Int

        private let rowHeight: CGFloat
        private let feedbackGenerator = UISelectionFeedbackGenerator()

        init(value: Binding<Double>, rowHeight: CGFloat) {
            self.value = value
            self.rowHeight = rowHeight
            self.lastIndex = FocusDialValue.index(for: value.wrappedValue)
            super.init()
        }

        func scrollViewWillBeginDragging(_ scrollView: UIScrollView) {
            feedbackGenerator.prepare()
        }

        func scrollViewDidScroll(_ scrollView: UIScrollView) {
            let index = FocusWheelScrollMapper.index(
                forContentOffsetY: Double(scrollView.contentOffset.y),
                rowHeight: Double(rowHeight)
            )
            (scrollView.superview as? FocusWheelUIKitView)?.updateAppearance(
                forContentOffsetY: scrollView.contentOffset.y
            )

            guard index != lastIndex else {
                return
            }

            lastIndex = index
            value.wrappedValue = FocusDialValue.value(for: index)
            feedbackGenerator.selectionChanged()
            feedbackGenerator.prepare()
        }

        func scrollViewWillEndDragging(
            _ scrollView: UIScrollView,
            withVelocity velocity: CGPoint,
            targetContentOffset: UnsafeMutablePointer<CGPoint>
        ) {
            let index = FocusWheelScrollMapper.index(
                forContentOffsetY: Double(targetContentOffset.pointee.y),
                rowHeight: Double(rowHeight)
            )
            targetContentOffset.pointee.y = FocusWheelScrollMapper.contentOffsetY(
                forIndex: index,
                rowHeight: Double(rowHeight)
            )
        }

        func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool) {
            guard !decelerate else { return }
            snapToNearestIndex(scrollView)
        }

        func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) {
            snapToNearestIndex(scrollView)
        }

        private func snapToNearestIndex(_ scrollView: UIScrollView) {
            let index = FocusWheelScrollMapper.index(
                forContentOffsetY: Double(scrollView.contentOffset.y),
                rowHeight: Double(rowHeight)
            )
            scrollView.setContentOffset(
                CGPoint(
                    x: 0,
                    y: FocusWheelScrollMapper.contentOffsetY(forIndex: index, rowHeight: Double(rowHeight))
                ),
                animated: true
            )
        }
    }
}

private final class FocusWheelUIKitView: UIView {
    let scrollView = UIScrollView()

    private let rowHeight: CGFloat
    private let selectionView = UIView()
    private let topSeparator = UIView()
    private let bottomSeparator = UIView()
    private var labels: [UILabel] = []
    private var options: [FocusDialOption] = []
    private var requestedIndex = 0

    var isUserScrolling: Bool {
        scrollView.isTracking || scrollView.isDragging || scrollView.isDecelerating
    }

    init(rowHeight: CGFloat) {
        self.rowHeight = rowHeight
        super.init(frame: .zero)
        setUpViews()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configure(options: [FocusDialOption]) {
        guard self.options != options else {
            return
        }

        self.options = options
        labels.forEach { $0.removeFromSuperview() }
        labels = options.map { option in
            let label = UILabel()
            label.text = option.label
            label.textAlignment = .center
            label.font = .monospacedDigitSystemFont(ofSize: 21, weight: .semibold)
            label.textColor = .label
            scrollView.addSubview(label)
            return label
        }
        setNeedsLayout()
    }

    func setIndex(_ index: Int, animated: Bool) {
        requestedIndex = min(max(index, 0), FocusDialValue.maximumIndex)
        let targetOffset = FocusWheelScrollMapper.contentOffsetY(
            forIndex: requestedIndex,
            rowHeight: Double(rowHeight)
        )
        guard bounds.height > 0, scrollView.contentSize.height > 0 else {
            return
        }
        scrollView.setContentOffset(CGPoint(x: 0, y: targetOffset), animated: animated)
        updateAppearance(forContentOffsetY: CGFloat(targetOffset))
    }

    func updateAppearance(forContentOffsetY contentOffsetY: CGFloat) {
        let centerIndex = contentOffsetY / rowHeight
        for (index, label) in labels.enumerated() {
            let distance = abs(CGFloat(index) - centerIndex)
            let alpha = max(0.28, 1 - distance * 0.32)
            let scale = max(0.88, 1 - distance * 0.035)
            label.alpha = alpha
            label.transform = CGAffineTransform(scaleX: scale, y: scale)
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        scrollView.frame = bounds
        let spacerHeight = max(0, (bounds.height - rowHeight) / 2)
        let contentHeight = spacerHeight * 2 + CGFloat(options.count) * rowHeight
        scrollView.contentSize = CGSize(width: bounds.width, height: contentHeight)

        for (index, label) in labels.enumerated() {
            label.frame = CGRect(
                x: 0,
                y: spacerHeight + CGFloat(index) * rowHeight,
                width: bounds.width,
                height: rowHeight
            )
        }

        selectionView.frame = CGRect(
            x: 0,
            y: (bounds.height - rowHeight) / 2,
            width: bounds.width,
            height: rowHeight
        ).insetBy(dx: 8, dy: 0)
        selectionView.layer.cornerRadius = 8

        topSeparator.frame = CGRect(
            x: 12,
            y: selectionView.frame.minY,
            width: bounds.width - 24,
            height: 1 / UIScreen.main.scale
        )
        bottomSeparator.frame = CGRect(
            x: 12,
            y: selectionView.frame.maxY,
            width: bounds.width - 24,
            height: 1 / UIScreen.main.scale
        )

        updateAppearance(forContentOffsetY: scrollView.contentOffset.y)

        if !isUserScrolling {
            let targetOffset = FocusWheelScrollMapper.contentOffsetY(
                forIndex: requestedIndex,
                rowHeight: Double(rowHeight)
            )
            if abs(Double(scrollView.contentOffset.y) - targetOffset) > 0.5 {
                scrollView.setContentOffset(CGPoint(x: 0, y: targetOffset), animated: false)
                updateAppearance(forContentOffsetY: CGFloat(targetOffset))
            }
        }
    }

    private func setUpViews() {
        backgroundColor = .clear

        selectionView.backgroundColor = UIColor.tertiarySystemFill
        selectionView.isUserInteractionEnabled = false
        addSubview(selectionView)

        scrollView.backgroundColor = .clear
        scrollView.showsVerticalScrollIndicator = false
        scrollView.showsHorizontalScrollIndicator = false
        scrollView.alwaysBounceVertical = true
        scrollView.decelerationRate = .fast
        scrollView.contentInsetAdjustmentBehavior = .never
        addSubview(scrollView)

        [topSeparator, bottomSeparator].forEach { separator in
            separator.backgroundColor = UIColor.separator.withAlphaComponent(0.35)
            separator.isUserInteractionEnabled = false
            addSubview(separator)
        }
    }
}
