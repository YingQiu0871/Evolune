import Combine
import Foundation

struct LabDraft: Equatable {
    var id: String?
    var valueText: String = ""
    var unit: String = "PG_PER_ML"
    var measuredAt: Date = Date()
    var note: String = ""
    var revision: Int64 = 1
}

@MainActor
final class LabsViewModel: ObservableObject {
    private let session: AppSession

    @Published var draft = LabDraft()
    @Published var editorPresented = false
    @Published var validationMessage: String?

    init(session: AppSession) {
        self.session = session
    }

    var labs: [LocalLabResult] { session.labs }

    func beginCreate() {
        draft = LabDraft()
        validationMessage = nil
        editorPresented = true
    }

    func beginEdit(_ lab: LocalLabResult) {
        draft = LabDraft(
            id: lab.id,
            valueText: String(lab.value),
            unit: lab.unit,
            measuredAt: Date(timeIntervalSince1970: TimeInterval(lab.measuredAtEpochMillis) / 1000.0),
            note: session.labNotes[lab.id] ?? "",
            revision: lab.revision
        )
        validationMessage = nil
        editorPresented = true
    }

    func saveDraft(now: Date = Date()) -> Bool {
        let text = draft.valueText.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: ",", with: ".")
        guard let value = Double(text), value.isFinite else {
            validationMessage = "请输入化验数值。"
            return false
        }
        guard value > 0 else {
            validationMessage = "化验数值必须大于 0。"
            return false
        }
        guard value <= 100_000 else {
            validationMessage = "化验数值超出可接受范围。"
            return false
        }
        if draft.measuredAt > now.addingTimeInterval(5 * 60) {
            validationMessage = "化验时间不能晚于当前时间。"
            return false
        }
        let existing = draft.id.flatMap { id in session.labs.first(where: { $0.id == id }) }
        let lab = LocalLabResult(
            id: draft.id ?? DisplayFormat.newId(),
            measuredAtEpochMillis: DisplayFormat.epochMillis(draft.measuredAt),
            value: value,
            unit: draft.unit,
            revision: existing == nil ? 1 : (existing?.revision ?? 1) + 1
        )
        session.saveLab(lab, note: draft.note)
        editorPresented = false
        return session.lastError == nil
    }

    func delete(_ lab: LocalLabResult) {
        session.deleteLab(id: lab.id)
    }
}
