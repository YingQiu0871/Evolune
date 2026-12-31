import XCTest
@testable import Evolune

@MainActor
final class ReminderSchedulerTests: XCTestCase {
    func testDailyPlanSchedulesRepeatingSlotAndDisableCancels() async throws {
        let scheduler = InMemoryReminderScheduler()
        let session = AppSession(store: try EvoluneLocalStore.inMemory(), reminders: scheduler)
        let plans = PlansViewModel(session: session)
        plans.beginCreate()
        plans.draft.name = "Synthetic daily plan"
        plans.draft.scheduleType = "DAILY"
        plans.draft.localTimes = ["08:00"]
        plans.draft.doseMGText = "1"
        let saved = await plans.saveDraft()
        XCTAssertTrue(saved)
        XCTAssertEqual(scheduler.scheduled.count, 1)
        XCTAssertEqual(scheduler.scheduled.first?.hour, 8)
        XCTAssertEqual(scheduler.scheduled.first?.minute, 0)
        XCTAssertTrue(scheduler.scheduled.first?.repeats ?? false)

        let plan = try XCTUnwrap(session.plans.first)
        await plans.setEnabled(plan, enabled: false)
        XCTAssertTrue(scheduler.scheduled.isEmpty)
        XCTAssertTrue(scheduler.cancelledPlanIds.contains(plan.id))
    }

    func testWeeklyPlannerUsesJavaWeekdaysAndDeleteCancels() async throws {
        let plan = LocalMedicationPlan(
            id: SyntheticFixtures.planId,
            name: "Synthetic weekly plan",
            route: "INJECTION",
            ester: "EV",
            doseMG: 1.0,
            scheduleType: "WEEKLY",
            timeOfDay: ["08:00"],
            daysOfWeek: [1, 3, 5],
            intervalDays: 1,
            isEnabled: true,
            extras: [:],
            createdAtEpochMillis: 1_767_340_800_000
        )
        let slot = LocalScheduledDoseSlot(
            id: SyntheticFixtures.slotId,
            planId: plan.id,
            localTime: "08:00",
            position: 0
        )
        let reminders = ReminderPlanner.reminders(
            for: plan,
            slots: [slot],
            now: Date(timeIntervalSince1970: 1_767_427_200)
        )
        XCTAssertEqual(reminders.count, 3)
        XCTAssertEqual(Set(reminders.compactMap(\.weekday)), Set([2, 4, 6]))

        let scheduler = InMemoryReminderScheduler()
        let session = AppSession(store: try EvoluneLocalStore.inMemory(), reminders: scheduler)
        try session.store.upsertPlan(plan)
        try session.store.upsertSlot(slot)
        session.reload()
        await session.rescheduleReminders()
        XCTAssertEqual(scheduler.scheduled.count, 3)
        await PlansViewModel(session: session).delete(plan)
        XCTAssertTrue(scheduler.scheduled.isEmpty)
    }

    func testDisabledPlanProducesNoReminders() {
        var plan = LocalMedicationPlan(
            id: SyntheticFixtures.planId,
            name: "Synthetic weekly plan",
            route: "INJECTION",
            ester: "EV",
            doseMG: 1.0,
            scheduleType: "DAILY",
            timeOfDay: ["08:00"],
            daysOfWeek: [],
            intervalDays: 1,
            isEnabled: false,
            extras: [:],
            createdAtEpochMillis: 1_767_340_800_000
        )
        let slot = LocalScheduledDoseSlot(
            id: SyntheticFixtures.slotId,
            planId: plan.id,
            localTime: "08:00",
            position: 0
        )
        XCTAssertTrue(ReminderPlanner.reminders(for: plan, slots: [slot], now: Date()).isEmpty)
        plan.isEnabled = true
        XCTAssertEqual(ReminderPlanner.reminders(for: plan, slots: [slot], now: Date()).count, 1)
    }

    func testCustomThirtyDayPlanSchedulesNextOccurrenceBeyondSixteenDays() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let created = Date(timeIntervalSince1970: 1_767_340_800) // 2026-01-02 08:00 UTC
        let now = calendar.date(byAdding: .day, value: 10, to: created)!
        let plan = LocalMedicationPlan(
            id: SyntheticFixtures.planId,
            name: "Synthetic custom plan",
            route: "INJECTION",
            ester: "EV",
            doseMG: 1.0,
            scheduleType: "CUSTOM",
            timeOfDay: ["08:00"],
            daysOfWeek: [],
            intervalDays: 30,
            isEnabled: true,
            extras: [:],
            createdAtEpochMillis: DisplayFormat.epochMillis(created)
        )
        let slot = LocalScheduledDoseSlot(
            id: SyntheticFixtures.slotId,
            planId: plan.id,
            localTime: "08:00",
            position: 0
        )
        let reminders = ReminderPlanner.reminders(for: plan, slots: [slot], now: now, calendar: calendar)
        XCTAssertFalse(reminders.isEmpty)
        let first = try XCTUnwrap(reminders.first)
        XCTAssertGreaterThan(first.fireDate.timeIntervalSince(now), 16 * 24 * 3600)
    }
}
