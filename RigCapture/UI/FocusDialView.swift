import SwiftUI

struct FocusDialView: View {
    @Binding var value: Double
    @State private var dragStartValue: Double?

    private let tickSlotWidth: CGFloat = 9
    private let pointsPerStep: CGFloat = 8

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("Lens Position")
                Spacer()
                Text(FocusDialValue.formatted(value))
                    .font(.body.monospacedDigit())
                    .foregroundStyle(.secondary)
            }

            dial

            HStack {
                Text("Far")
                Spacer()
                Text("Near")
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
                value = FocusDialValue.snapped(value + FocusDialValue.step)
            case .decrement:
                value = FocusDialValue.snapped(value - FocusDialValue.step)
            @unknown default:
                break
            }
        }
    }

    private var dial: some View {
        GeometryReader { proxy in
            let presentation = FocusDialPresentation(value: value)
            let snappedValue = FocusDialValue.snapped(value)
            let selectedTickIndex = CGFloat(snappedValue / FocusDialValue.step)

            ZStack {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color.secondary.opacity(0.12))

                HStack(alignment: .center, spacing: 0) {
                    ForEach(presentation.ticks) { tick in
                        FocusDialTickMark(tick: tick)
                            .frame(width: tickSlotWidth)
                    }
                }
                .padding(.horizontal, max(0, proxy.size.width / 2 - tickSlotWidth / 2))
                .offset(x: -selectedTickIndex * tickSlotWidth)
                .animation(.snappy(duration: 0.12), value: snappedValue)

                Rectangle()
                    .fill(Color.accentColor)
                    .frame(width: 2, height: 48)
                    .shadow(color: Color.accentColor.opacity(0.35), radius: 4)
            }
            .clipped()
            .contentShape(Rectangle())
            .gesture(dragGesture)
        }
        .frame(height: 72)
    }

    private var dragGesture: some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { gesture in
                if dragStartValue == nil {
                    dragStartValue = value
                }

                let stepDelta = gesture.translation.width / pointsPerStep
                let nextValue = (dragStartValue ?? value) + Double(stepDelta) * FocusDialValue.step
                value = FocusDialValue.snapped(nextValue)
            }
            .onEnded { _ in
                dragStartValue = nil
            }
    }
}

private struct FocusDialTickMark: View {
    let tick: FocusDialTick

    var body: some View {
        Rectangle()
            .fill(tick.isMajor ? Color.primary.opacity(0.7) : Color.secondary.opacity(0.5))
            .frame(width: tick.isMajor ? 1.5 : 1, height: tick.isMajor ? 32 : 18)
            .frame(maxHeight: .infinity, alignment: .center)
    }
}
