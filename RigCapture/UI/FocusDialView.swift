import SwiftUI

struct FocusDialView: View {
    @Binding var value: Double
    @State private var feedbackTrigger = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("Lens Position")
                Spacer()
                Text(FocusDialValue.formatted(value))
                    .font(.body.monospacedDigit())
                    .foregroundStyle(.secondary)
            }

            wheelPicker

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

    private var wheelPicker: some View {
        let presentation = FocusDialPresentation(value: value)

        return Picker("Lens Position", selection: selectionBinding) {
            ForEach(presentation.options) { option in
                Text(option.label)
                    .font(.title3.monospacedDigit())
                    .tag(option.index)
            }
        }
        .pickerStyle(.wheel)
        .frame(height: 126)
        .clipped()
        .sensoryFeedback(.selection, trigger: feedbackTrigger)
    }

    private var selectionBinding: Binding<Int> {
        Binding(
            get: {
                FocusDialValue.index(for: value)
            },
            set: { newIndex in
                setSelectionIndex(newIndex)
            }
        )
    }

    private func setSelectionIndex(_ index: Int) {
        let nextValue = FocusDialValue.value(for: index)
        guard FocusDialValue.index(for: nextValue) != FocusDialValue.index(for: value) else {
            return
        }
        value = nextValue
        feedbackTrigger &+= 1
    }
}
