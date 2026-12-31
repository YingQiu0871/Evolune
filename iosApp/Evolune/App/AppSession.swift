import Combine
import Foundation
import SwiftUI

@MainActor
final class AppSession: ObservableObject {
    let store: EvoluneLocalStore
    let reminders: ReminderScheduling
    let backup: EvoluneBackupService

    @Published private(set) var events: [LocalDoseEvent] = []
    @Published private(set) var plans: [LocalMedicationPlan] = []
    @Published private(set) var slots: [LocalScheduledDoseSlot] = []
    @Published private(set) var labs: [LocalLabResult] = []
    @Published private(set) var settings: LocalSettings = .default
    @Published private(set) var eventNotes: [String: String] = [:]
    @Published private(set) var labNotes: [String: String] = [:]
    @Published var lastError: String?

    init(
        store: EvoluneLocalStore,
        reminders: ReminderScheduling,
        backup: EvoluneBackupService? = nil
    ) {
        self.store = store
        self.reminders = reminders
        self.backup = backup ?? EvoluneBackupService(store: store)
        reload()
    }

    static func live() throws -> AppSession {
        let directory = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let path = directory.appendingPathComponent(EvoluneLocalStore.defaultFileName).path
        let store = try EvoluneLocalStore(path: path)
        return AppSession(store: store, reminders: UserNotificationReminderScheduler())
    }

    func reload() {
        do {
            events = try store.events()
            plans = try store.plans()
            slots = try store.slots()
            labs = try store.labs().sorted { $0.measuredAtEpochMillis > $1.measuredAtEpochMillis }
            settings = try store.settings()
            eventNotes = try store.notes(kind: LocalNoteKind.event)
            labNotes = try store.notes(kind: LocalNoteKind.lab)
            lastError = nil
        } catch {
            lastError = BackupUserMessage.from(error)
        }
    }

    var colorScheme: ColorScheme? {
        switch settings.themeMode {
        case "LIGHT": return .light
        case "DARK", "AMOLED": return .dark
        default: return nil
        }
    }

    func saveEvent(_ event: LocalDoseEvent, note: String?) {
        do {
            try store.upsertEvent(event)
            try store.setNote(kind: LocalNoteKind.event, id: event.id, note: note)
            reload()
        } catch {
            lastError = BackupUserMessage.from(error)
        }
    }

    func deleteEvent(id: String) {
        do {
            try store.deleteEvent(id: id)
            reload()
        } catch {
            lastError = BackupUserMessage.from(error)
        }
    }

    func quickRecord(plan: LocalMedicationPlan, slot: LocalScheduledDoseSlot?, now: Date = Date()) {
        let millis = DisplayFormat.epochMillis(now)
        let event = LocalDoseEvent(
            id: DisplayFormat.newId(),
            route: plan.route,
            timeH: SharedPkMapping.epochMillisToTimeH(millis),
            doseMG: plan.doseMG,
            ester: plan.ester,
            extras: plan.extras,
            occurredAtEpochMillis: millis,
            zoneId: TimeZone.current.identifier,
            localDate: DisplayFormat.localDateString(from: now),
            slotId: slot?.id,
            source: "MANUAL",
            status: "RECORDED",
            revision: 1
        )
        saveEvent(event, note: nil)
    }

    func savePlan(_ plan: LocalMedicationPlan, localTimes: [String]) async {
        do {
            try store.upsertPlan(plan)
            try store.replaceSlots(planId: plan.id, localTimes: localTimes)
            reload()
            if plan.isEnabled {
                _ = await reminders.requestAuthorization()
            }
            let latestSlots = (try? store.slots()) ?? []
            if let saved = try? store.plans().first(where: { $0.id == plan.id }) {
                await reminders.replaceReminders(for: saved, slots: latestSlots, now: Date())
            }
        } catch {
            lastError = BackupUserMessage.from(error)
        }
    }

    func setPlanEnabled(_ plan: LocalMedicationPlan, enabled: Bool) async {
        var copy = plan
        copy.isEnabled = enabled
        let times = slots.filter { $0.planId == plan.id }.map(\.localTime)
        await savePlan(copy, localTimes: times)
    }

    func deletePlan(id: String) async {
        do {
            try store.deletePlan(id: id)
            await reminders.cancelReminders(planId: id)
            reload()
        } catch {
            lastError = BackupUserMessage.from(error)
        }
    }

    func saveLab(_ lab: LocalLabResult, note: String?) {
        do {
            try store.upsertLab(lab)
            try store.setNote(kind: LocalNoteKind.lab, id: lab.id, note: note)
            reload()
        } catch {
            lastError = BackupUserMessage.from(error)
        }
    }

    func deleteLab(id: String) {
        do {
            try store.deleteLab(id: id)
            reload()
        } catch {
            lastError = BackupUserMessage.from(error)
        }
    }

    func saveSettings(_ settings: LocalSettings) {
        do {
            try store.saveSettings(settings)
            reload()
        } catch {
            lastError = BackupUserMessage.from(error)
        }
    }

    func rescheduleReminders() async {
        await reminders.rescheduleAll(plans: plans, slots: slots, now: Date())
    }
}
