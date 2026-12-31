import Combine
import Foundation

struct PlanDraft: Equatable {
    var id: String?
    var name: String = ""
    var route: String = "INJECTION"
    var ester: String = "EV"
    var doseMGText: String = "1"
    var scheduleType: String = "DAILY"
    var localTimes: [String] = ["08:00"]
    var daysOfWeek: Set<Int> = [1, 3, 5]
    var intervalDays: Int = 1
    var isEnabled: Bool = true
    var extras: [String: Double] = [:]
    var antiAndrogenType: Double = 0
    var createdAtEpochMillis: Int64 = 0
}

@MainActor
final class PlansViewModel: ObservableObject {
    private let session: AppSession

    @Published var draft = PlanDraft()
    @Published var editorPresented = false
    @Published var validationMessage: String?

    init(session: AppSession) {
        self.session = session
    }

    var plans: [LocalMedicationPlan] { session.plans }

    func slots(for plan: LocalMedicationPlan) -> [LocalScheduledDoseSlot] {
        session.slots.filter { $0.planId == plan.id }.sorted { $0.position < $1.position }
    }

    func beginCreate() {
        draft = PlanDraft(createdAtEpochMillis: DisplayFormat.epochMillis(Date()))
        validationMessage = nil
        editorPresented = true
    }

    func beginEdit(_ plan: LocalMedicationPlan) {
        draft = PlanDraft(
            id: plan.id,
            name: plan.name,
            route: plan.route,
            ester: plan.ester,
            doseMGText: String(plan.doseMG),
            scheduleType: plan.scheduleType,
            localTimes: slots(for: plan).map(\.localTime),
            daysOfWeek: Set(plan.daysOfWeek),
            intervalDays: max(plan.intervalDays, 1),
            isEnabled: plan.isEnabled,
            extras: plan.extras,
            antiAndrogenType: plan.extras["ANTI_ANDROGEN_TYPE"] ?? 0,
            createdAtEpochMillis: plan.createdAtEpochMillis
        )
        if draft.localTimes.isEmpty {
            draft.localTimes = ["08:00"]
        }
        validationMessage = nil
        editorPresented = true
    }

    func saveDraft() async -> Bool {
        let name = draft.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else {
            validationMessage = "请填写方案名称。"
            return false
        }
        let text = draft.doseMGText.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: ",", with: ".")
        guard let dose = Double(text), dose.isFinite, dose > 0 else {
            validationMessage = "请输入大于 0 的剂量。"
            return false
        }
        let times = draft.localTimes.compactMap(BackupTime.canonicalLocalTime)
        guard !times.isEmpty else {
            validationMessage = "请至少添加一个提醒时间。"
            return false
        }
        if draft.scheduleType == "WEEKLY" && draft.daysOfWeek.isEmpty {
            validationMessage = "每周方案需要选择至少一天。"
            return false
        }
        let plan = LocalMedicationPlan(
            id: draft.id ?? DisplayFormat.newId(),
            name: name,
            route: draft.route,
            ester: draft.ester,
            doseMG: dose,
            scheduleType: draft.scheduleType,
            timeOfDay: times.sorted(),
            daysOfWeek: draft.scheduleType == "WEEKLY" ? draft.daysOfWeek.sorted() : [],
            intervalDays: draft.scheduleType == "CUSTOM" ? max(draft.intervalDays, 1) : 1,
            isEnabled: draft.isEnabled,
            extras: extrasForRoute(draft.route, existing: draft.extras, antiAndrogenType: draft.antiAndrogenType),
            createdAtEpochMillis: draft.createdAtEpochMillis == 0 ? DisplayFormat.epochMillis(Date()) : draft.createdAtEpochMillis
        )
        await session.savePlan(plan, localTimes: times)
        editorPresented = session.lastError != nil
        return session.lastError == nil
    }

    func setEnabled(_ plan: LocalMedicationPlan, enabled: Bool) async {
        await session.setPlanEnabled(plan, enabled: enabled)
    }

    func delete(_ plan: LocalMedicationPlan) async {
        await session.deletePlan(id: plan.id)
    }

    private func extrasForRoute(_ route: String, existing: [String: Double], antiAndrogenType: Double) -> [String: Double] {
        if route == "ANTIANDROGEN" {
            var extras = existing
            extras["ANTI_ANDROGEN_TYPE"] = antiAndrogenType
            return extras
        }
        return existing
    }
}
