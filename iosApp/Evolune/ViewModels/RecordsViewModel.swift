import Combine
import Foundation

struct DoseEventDraft: Equatable {
    var id: String?
    var route: String = "INJECTION"
    var ester: String = "EV"
    var doseMGText: String = "1"
    var occurredAt: Date = Date()
    var note: String = ""
    var extras: [String: Double] = [:]
    var antiAndrogenType: Double = 0
    var slotId: String?
    var revision: Int64 = 1
}

@MainActor
final class RecordsViewModel: ObservableObject {
    private let session: AppSession

    @Published var draft = DoseEventDraft()
    @Published var editorPresented = false
    @Published var validationMessage: String?

    init(session: AppSession) {
        self.session = session
    }

    var groupedEvents: [(day: String, events: [LocalDoseEvent])] {
        var groups: [(String, [LocalDoseEvent])] = []
        for event in session.events {
            let day = DisplayFormat.dayHeader(event.occurredAtEpochMillis)
            if groups.last?.0 == day {
                groups[groups.count - 1].1.append(event)
            } else {
                groups.append((day, [event]))
            }
        }
        return groups
    }

    var enabledPlans: [LocalMedicationPlan] {
        session.plans.filter(\.isEnabled)
    }

    func slots(for plan: LocalMedicationPlan) -> [LocalScheduledDoseSlot] {
        session.slots.filter { $0.planId == plan.id }.sorted { $0.position < $1.position }
    }

    func beginCreate() {
        draft = DoseEventDraft()
        validationMessage = nil
        editorPresented = true
    }

    func beginEdit(_ event: LocalDoseEvent) {
        draft = DoseEventDraft(
            id: event.id,
            route: event.route,
            ester: event.ester,
            doseMGText: String(event.doseMG),
            occurredAt: Date(timeIntervalSince1970: TimeInterval(event.occurredAtEpochMillis) / 1000.0),
            note: session.eventNotes[event.id] ?? "",
            extras: event.extras,
            antiAndrogenType: event.extras["ANTI_ANDROGEN_TYPE"] ?? 0,
            slotId: event.slotId,
            revision: event.revision
        )
        validationMessage = nil
        editorPresented = true
    }

    func saveDraft() -> Bool {
        let text = draft.doseMGText.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: ",", with: ".")
        guard let dose = Double(text), dose.isFinite, dose > 0 else {
            validationMessage = "请输入大于 0 的剂量。"
            return false
        }
        let millis = DisplayFormat.epochMillis(draft.occurredAt)
        let existing = draft.id.flatMap { id in session.events.first(where: { $0.id == id }) }
        var extras = draft.extras
        if draft.route == "ANTIANDROGEN" {
            extras["ANTI_ANDROGEN_TYPE"] = draft.antiAndrogenType
        }
        let event = LocalDoseEvent(
            id: draft.id ?? DisplayFormat.newId(),
            route: draft.route,
            timeH: SharedPkMapping.epochMillisToTimeH(millis),
            doseMG: dose,
            ester: draft.ester,
            extras: extras,
            occurredAtEpochMillis: millis,
            zoneId: existing?.zoneId ?? TimeZone.current.identifier,
            localDate: DisplayFormat.localDateString(from: draft.occurredAt),
            slotId: draft.slotId,
            source: existing?.source ?? "MANUAL",
            status: "RECORDED",
            revision: existing == nil ? 1 : (existing?.revision ?? 1) + 1
        )
        session.saveEvent(event, note: draft.note)
        editorPresented = false
        return session.lastError == nil
    }

    func delete(_ event: LocalDoseEvent) {
        session.deleteEvent(id: event.id)
    }

    func quickRecord(plan: LocalMedicationPlan, slot: LocalScheduledDoseSlot?) {
        session.quickRecord(plan: plan, slot: slot)
    }
}
