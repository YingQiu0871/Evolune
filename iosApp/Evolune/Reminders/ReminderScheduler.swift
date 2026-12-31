import Foundation
import UserNotifications

struct ScheduledReminder: Equatable {
    var identifier: String
    var planId: String
    var fireDate: Date
    var title: String
    var body: String
    var repeats: Bool
    var weekday: Int?
    var hour: Int
    var minute: Int
}

protocol ReminderScheduling: AnyObject {
    func requestAuthorization() async -> Bool
    func replaceReminders(for plan: LocalMedicationPlan, slots: [LocalScheduledDoseSlot], now: Date) async
    func cancelReminders(planId: String) async
    func rescheduleAll(plans: [LocalMedicationPlan], slots: [LocalScheduledDoseSlot], now: Date) async
    func pendingReminders() async -> [ScheduledReminder]
}

enum ReminderPlanner {
    static let identifierPrefix = "evolune.plan."
    static let customOccurrenceCount = 8
    static let customSearchDays = 120

    static func reminders(
        for plan: LocalMedicationPlan,
        slots: [LocalScheduledDoseSlot],
        now: Date,
        calendar: Calendar = .current
    ) -> [ScheduledReminder] {
        guard plan.isEnabled else { return [] }
        let planSlots = slots.filter { $0.planId == plan.id }.sorted { $0.position < $1.position }
        guard !planSlots.isEmpty else { return [] }

        switch plan.scheduleType {
        case "DAILY":
            return planSlots.compactMap { slot in
                guard let hm = hourMinute(slot.localTime) else { return nil }
                return ScheduledReminder(
                    identifier: identifier(planId: plan.id, slotId: slot.id, suffix: "daily"),
                    planId: plan.id,
                    fireDate: nextDaily(hour: hm.hour, minute: hm.minute, now: now, calendar: calendar),
                    title: "用药提醒",
                    body: reminderBody(plan),
                    repeats: true,
                    weekday: nil,
                    hour: hm.hour,
                    minute: hm.minute
                )
            }
        case "WEEKLY":
            var items: [ScheduledReminder] = []
            for slot in planSlots {
                guard let hm = hourMinute(slot.localTime) else { continue }
                for day in plan.daysOfWeek.sorted() {
                    let appleWeekday = appleWeekday(fromJava: day)
                    items.append(
                        ScheduledReminder(
                            identifier: identifier(planId: plan.id, slotId: slot.id, suffix: "w\(day)"),
                            planId: plan.id,
                            fireDate: nextWeekly(
                                weekday: appleWeekday,
                                hour: hm.hour,
                                minute: hm.minute,
                                now: now,
                                calendar: calendar
                            ),
                            title: "用药提醒",
                            body: reminderBody(plan),
                            repeats: true,
                            weekday: appleWeekday,
                            hour: hm.hour,
                            minute: hm.minute
                        )
                    )
                }
            }
            return items
        case "CUSTOM":
            return customReminders(plan: plan, slots: planSlots, now: now, calendar: calendar)
        default:
            return []
        }
    }

    static func identifier(planId: String, slotId: String, suffix: String) -> String {
        "\(identifierPrefix)\(planId).\(slotId).\(suffix)"
    }

    /// Java `DayOfWeek` is 1=Monday…7=Sunday. Apple `Calendar` weekday is 1=Sunday…7=Saturday.
    static func appleWeekday(fromJava day: Int) -> Int {
        day == 7 ? 1 : day + 1
    }

    private static func reminderBody(_ plan: LocalMedicationPlan) -> String {
        let dose = plan.doseMG == floor(plan.doseMG) ? String(format: "%.0f", plan.doseMG) : String(format: "%g", plan.doseMG)
        return "\(plan.name) · \(dose) mg"
    }

    private static func hourMinute(_ localTime: String) -> (hour: Int, minute: Int)? {
        guard let canonical = BackupTime.canonicalLocalTime(localTime) else { return nil }
        let parts = canonical.split(separator: ":")
        guard parts.count == 2, let hour = Int(parts[0]), let minute = Int(parts[1]) else { return nil }
        return (hour, minute)
    }

    private static func nextDaily(hour: Int, minute: Int, now: Date, calendar: Calendar) -> Date {
        var components = calendar.dateComponents([.year, .month, .day], from: now)
        components.hour = hour
        components.minute = minute
        components.second = 0
        let today = calendar.date(from: components) ?? now
        if today > now { return today }
        return calendar.date(byAdding: .day, value: 1, to: today) ?? today
    }

    private static func nextWeekly(weekday: Int, hour: Int, minute: Int, now: Date, calendar: Calendar) -> Date {
        var components = DateComponents()
        components.weekday = weekday
        components.hour = hour
        components.minute = minute
        components.second = 0
        return calendar.nextDate(after: now, matching: components, matchingPolicy: .nextTime) ?? now
    }

    private static func customReminders(
        plan: LocalMedicationPlan,
        slots: [LocalScheduledDoseSlot],
        now: Date,
        calendar: Calendar
    ) -> [ScheduledReminder] {
        let interval = max(plan.intervalDays, 1)
        let created = Date(timeIntervalSince1970: TimeInterval(plan.createdAtEpochMillis) / 1000.0)
        let startDay = calendar.startOfDay(for: created)
        var items: [ScheduledReminder] = []
        // Walk far enough to cover long intervals such as 30 days, then keep the next
        // few occurrences. App launch and foregrounding replenish this queue.
        for offset in 0..<customSearchDays {
            if items.count >= customOccurrenceCount { break }
            guard let day = calendar.date(byAdding: .day, value: offset, to: calendar.startOfDay(for: now)) else { continue }
            let daysFromStart = calendar.dateComponents([.day], from: startDay, to: day).day ?? 0
            guard daysFromStart >= 0, daysFromStart % interval == 0 else { continue }
            for slot in slots {
                guard let hm = hourMinute(slot.localTime) else { continue }
                var components = calendar.dateComponents([.year, .month, .day], from: day)
                components.hour = hm.hour
                components.minute = hm.minute
                components.second = 0
                guard let fire = calendar.date(from: components), fire > now else { continue }
                let stamp = Int(fire.timeIntervalSince1970)
                items.append(
                    ScheduledReminder(
                        identifier: identifier(planId: plan.id, slotId: slot.id, suffix: "c\(stamp)"),
                        planId: plan.id,
                        fireDate: fire,
                        title: "用药提醒",
                        body: reminderBody(plan),
                        repeats: false,
                        weekday: nil,
                        hour: hm.hour,
                        minute: hm.minute
                    )
                )
            }
        }
        return items
    }
}

final class UserNotificationReminderScheduler: ReminderScheduling {
    private let center: UNUserNotificationCenter

    init(center: UNUserNotificationCenter = .current()) {
        self.center = center
    }

    func requestAuthorization() async -> Bool {
        do {
            return try await center.requestAuthorization(options: [.alert, .sound, .badge])
        } catch {
            return false
        }
    }

    func replaceReminders(for plan: LocalMedicationPlan, slots: [LocalScheduledDoseSlot], now: Date) async {
        await cancelReminders(planId: plan.id)
        let planned = ReminderPlanner.reminders(for: plan, slots: slots, now: now)
        for reminder in planned {
            let content = UNMutableNotificationContent()
            content.title = reminder.title
            content.body = reminder.body
            content.sound = .default
            var components = DateComponents()
            components.hour = reminder.hour
            components.minute = reminder.minute
            if let weekday = reminder.weekday {
                components.weekday = weekday
            }
            let trigger: UNNotificationTrigger
            if reminder.repeats {
                trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: true)
            } else {
                trigger = UNTimeIntervalNotificationTrigger(
                    timeInterval: max(reminder.fireDate.timeIntervalSinceNow, 1),
                    repeats: false
                )
            }
            let request = UNNotificationRequest(identifier: reminder.identifier, content: content, trigger: trigger)
            try? await center.add(request)
        }
    }

    func cancelReminders(planId: String) async {
        let pending = await center.pendingNotificationRequests()
        let prefix = ReminderPlanner.identifierPrefix + planId
        let ids = pending.map(\.identifier).filter { $0.hasPrefix(prefix) }
        center.removePendingNotificationRequests(withIdentifiers: ids)
        center.removeDeliveredNotifications(withIdentifiers: ids)
    }

    func rescheduleAll(plans: [LocalMedicationPlan], slots: [LocalScheduledDoseSlot], now: Date) async {
        let pending = await center.pendingNotificationRequests()
        let ids = pending.map(\.identifier).filter { $0.hasPrefix(ReminderPlanner.identifierPrefix) }
        center.removePendingNotificationRequests(withIdentifiers: ids)
        for plan in plans {
            await replaceReminders(for: plan, slots: slots, now: now)
        }
    }

    func pendingReminders() async -> [ScheduledReminder] {
        let pending = await center.pendingNotificationRequests()
        return pending.compactMap { request in
            guard request.identifier.hasPrefix(ReminderPlanner.identifierPrefix) else { return nil }
            return ScheduledReminder(
                identifier: request.identifier,
                planId: "",
                fireDate: Date(),
                title: request.content.title,
                body: request.content.body,
                repeats: (request.trigger as? UNCalendarNotificationTrigger)?.repeats ?? false,
                weekday: (request.trigger as? UNCalendarNotificationTrigger)?.dateComponents.weekday,
                hour: (request.trigger as? UNCalendarNotificationTrigger)?.dateComponents.hour ?? 0,
                minute: (request.trigger as? UNCalendarNotificationTrigger)?.dateComponents.minute ?? 0
            )
        }
    }
}

final class InMemoryReminderScheduler: ReminderScheduling {
    private(set) var authorizationGranted = true
    private(set) var scheduled: [ScheduledReminder] = []
    private(set) var cancelledPlanIds: [String] = []

    func requestAuthorization() async -> Bool { authorizationGranted }

    func replaceReminders(for plan: LocalMedicationPlan, slots: [LocalScheduledDoseSlot], now: Date) async {
        await cancelReminders(planId: plan.id)
        scheduled.append(contentsOf: ReminderPlanner.reminders(for: plan, slots: slots, now: now))
    }

    func cancelReminders(planId: String) async {
        cancelledPlanIds.append(planId)
        scheduled.removeAll { $0.planId == planId }
    }

    func rescheduleAll(plans: [LocalMedicationPlan], slots: [LocalScheduledDoseSlot], now: Date) async {
        scheduled.removeAll()
        for plan in plans {
            await replaceReminders(for: plan, slots: slots, now: now)
        }
    }

    func pendingReminders() async -> [ScheduledReminder] { scheduled }
}
