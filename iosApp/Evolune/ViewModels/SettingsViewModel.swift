import Combine
import Foundation

@MainActor
final class SettingsViewModel: ObservableObject {
    private let session: AppSession
    private var loadedWeightKg: Double
    private var applyingProgrammaticWeightText = false

    @Published var weightText: String
    @Published var validationMessage: String?
    @Published private(set) var savedConfirmationVisible = false

    init(session: AppSession) {
        self.session = session
        self.loadedWeightKg = session.settings.bodyWeightKg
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
        if applyingProgrammaticWeightText {
            return
        }
        if savedConfirmationVisible && isWeightUnchanged {
            validationMessage = currentValidationMessage()
            return
        }
        savedConfirmationVisible = false
        validationMessage = currentValidationMessage()
    }

    func refreshFromSession() {
        let sessionWeight = session.settings.bodyWeightKg
        guard isUntouchedWeightField else { return }
        let restoredDifferentWeight = abs(sessionWeight - loadedWeightKg) >= 0.000_000_1
        loadedWeightKg = sessionWeight
        applyProgrammaticWeightText(DisplayFormat.weightText(sessionWeight))
        validationMessage = nil
        if restoredDifferentWeight {
            savedConfirmationVisible = false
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
        loadedWeightKg = value
        applyProgrammaticWeightText(DisplayFormat.weightText(value))
        validationMessage = nil
        savedConfirmationVisible = true
        return true
    }

    private var isUntouchedWeightField: Bool {
        if weightText == DisplayFormat.weightText(loadedWeightKg) {
            return true
        }
        guard let value = parsedWeight else { return false }
        return abs(value - loadedWeightKg) < 0.000_000_1
    }

    private func applyProgrammaticWeightText(_ text: String) {
        applyingProgrammaticWeightText = true
        weightText = text
        applyingProgrammaticWeightText = false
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
