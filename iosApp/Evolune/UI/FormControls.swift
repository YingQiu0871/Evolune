import SwiftUI

struct DoseInputRow: View {
    @Binding var text: String
    var unit: String = DisplayFormat.doseUnit

    var body: some View {
        LabeledContent("剂量") {
            HStack(spacing: 6) {
                TextField("0", text: $text)
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.trailing)
                    .monospacedDigit()
                    .frame(minWidth: 64)
                Text(unit)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("剂量")
        .accessibilityValue("\(text) \(unit)")
    }
}

struct WeightInputRow: View {
    @Binding var text: String

    var body: some View {
        LabeledContent("体重") {
            HStack(spacing: 6) {
                TextField("0", text: $text)
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.trailing)
                    .monospacedDigit()
                    .frame(minWidth: 64)
                Text(DisplayFormat.weightUnit)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("体重")
        .accessibilityValue("\(text) \(DisplayFormat.weightUnit)")
    }
}

struct GroupedCard<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        content
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}
