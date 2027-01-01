import Combine
import Foundation

@MainActor
final class SettingsViewModel: ObservableObject {
    private let session: AppSession

    @Published var weightText: String
    @Published var validationMessage: String?
    @Published private(set) var savedConfirmationVisible = false

    init(session: AppSession) {
        self.session = session
        self.weightText = DisplayFormat.weightText(session.settings.bodyWeightKg)
    }

    var parsedWeight: Double? {
        let text = weightText.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: ",", with: ".")
        guard !text.isEmpty else { return nil }
        return Double(text)
    }

    var isWeightUnchanged: Bool {
        guard let value = parsedWeight, DisplayFormat.isValidBodyWeight(value) else { return false }
        return abs(value - session.settings.bodyWeightKg) < 0.000_000_1
    }

    var canSaveWeight: Bool {
        guard let value = parsedWeight else { return false }
        return DisplayFormat.isValidBodyWeight(value) && !isWeightUnchanged
    }

    var labCountSummary: String {
        session.labs.isEmpty ? "暂无" : "\(session.labs.count) 条"
    }

    func weightTextDidChange() {
        savedConfirmationVisible = false
        validationMessage = currentValidationMessage()
    }

    func refreshFromSession() {
        if isWeightUnchanged || weightText == DisplayFormat.weightText(session.settings.bodyWeightKg) {
            weightText = DisplayFormat.weightText(session.settings.bodyWeightKg)
        }
    }

    @discardableResult
    func saveWeight() -> Bool {
        savedConfirmationVisible = false
        guard let value = parsedWeight, DisplayFormat.isValidBodyWeight(value) else {
            validationMessage = "请输入有效的体重 (0–300 kg)。"
            return false
        }
        if abs(value - session.settings.bodyWeightKg) < 0.000_000_1 {
            validationMessage = nil
            return false
        }
        var settings = session.settings
        settings.bodyWeightKg = value
        session.saveSettings(settings)
        if session.lastError != nil {
            validationMessage = session.lastError
            return false
        }
        weightText = DisplayFormat.weightText(value)
        validationMessage = nil
        savedConfirmationVisible = true
        return true
    }

    private func currentValidationMessage() -> String? {
        let trimmed = weightText.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return nil }
        guard let value = parsedWeight, DisplayFormat.isValidBodyWeight(value) else {
            return "请输入有效的体重 (0–300 kg)。"
        }
        return nil
    }
}
