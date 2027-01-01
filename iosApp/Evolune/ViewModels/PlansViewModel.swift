import Combine
import Foundation

struct ReminderTimeDraft: Identifiable, Equatable {
    var id: UUID
    var localTime: String

    init(id: UUID = UUID(), localTime: String) {
        self.id = id
        self.localTime = localTime
    }
}

struct PlanDraft: Equatable {
    var id: String?
    var name: String = ""
    var route: String = "INJECTION"
    var ester: String = "EV"
    var doseMGText: String = "1"
    var scheduleType: String = "DAILY"
    var reminderTimes: [ReminderTimeDraft] = [ReminderTimeDraft(localTime: "08:00")]
    var daysOfWeek: Set<Int> = [1, 3, 5]
    var intervalDays: Int = 1
    var isEnabled: Bool = true
    var extras: [String: Double] = [:]
    var antiAndrogenType: Double = 0
    var createdAtEpochMillis: Int64 = 0

    var localTimes: [String] {
        get { reminderTimes.map(\.localTime) }
        set { reminderTimes = newValue.map { ReminderTimeDraft(localTime: $0) } }
    }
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
        let times = slots(for: plan).map(\.localTime)
        draft = PlanDraft(
            id: plan.id,
            name: plan.name,
            route: plan.route,
            ester: plan.ester,
            doseMGText: String(plan.doseMG),
            scheduleType: plan.scheduleType,
            reminderTimes: (times.isEmpty ? ["08:00"] : times).map { ReminderTimeDraft(localTime: $0) },
            daysOfWeek: Set(plan.daysOfWeek),
            intervalDays: max(plan.intervalDays, 1),
            isEnabled: plan.isEnabled,
            extras: plan.extras,
            antiAndrogenType: plan.extras["ANTI_ANDROGEN_TYPE"] ?? 0,
            createdAtEpochMillis: plan.createdAtEpochMillis
        )
        validationMessage = nil
        editorPresented = true
    }

    func reminderDate(for id: UUID) -> Date {
        let value = draft.reminderTimes.first(where: { $0.id == id })?.localTime ?? "08:00"
        return DisplayFormat.date(fromLocalTime: value)
    }

    func setReminderTime(id: UUID, date: Date) {
        guard let index = draft.reminderTimes.firstIndex(where: { $0.id == id }) else { return }
        draft.reminderTimes[index].localTime = DisplayFormat.localTimeString(from: date)
        refreshReminderValidation()
    }

    func addReminderTime(now: Date = Date()) {
        let candidate = nextAvailableLocalTime(from: now)
        draft.reminderTimes.append(ReminderTimeDraft(localTime: candidate))
        draft.reminderTimes.sort { $0.localTime < $1.localTime }
        refreshReminderValidation()
    }

    func deleteReminderTime(id: UUID) {
        draft.reminderTimes.removeAll { $0.id == id }
        refreshReminderValidation()
    }

    func deleteReminderTimes(at offsets: IndexSet) {
        draft.reminderTimes.remove(atOffsets: offsets)
        refreshReminderValidation()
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
        if Set(times).count != times.count {
            validationMessage = "提醒时间不能重复。"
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
        await session.savePlan(plan, localTimes: times.sorted())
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

    private func refreshReminderValidation() {
        let times = draft.localTimes.compactMap(BackupTime.canonicalLocalTime)
        if times.isEmpty {
            validationMessage = "请至少添加一个提醒时间。"
        } else if Set(times).count != times.count {
            validationMessage = "提醒时间不能重复。"
        } else if validationMessage == "请至少添加一个提醒时间。" || validationMessage == "提醒时间不能重复。" {
            validationMessage = nil
        }
    }

    private func nextAvailableLocalTime(from now: Date) -> String {
        let existing = Set(draft.localTimes)
        var calendar = Calendar.current
        calendar.locale = Locale(identifier: "zh_CN")
        var candidate = calendar.date(bySettingHour: calendar.component(.hour, from: now), minute: calendar.component(.minute, from: now), second: 0, of: now) ?? now
        for _ in 0..<(24 * 60) {
            let value = DisplayFormat.localTimeString(from: candidate, calendar: calendar)
            if !existing.contains(value) {
                return value
            }
            candidate = calendar.date(byAdding: .minute, value: 1, to: candidate) ?? candidate.addingTimeInterval(60)
        }
        return "08:00"
    }
}
