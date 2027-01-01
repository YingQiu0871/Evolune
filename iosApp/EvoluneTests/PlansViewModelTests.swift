import XCTest
@testable import Evolune

@MainActor
final class PlansViewModelTests: XCTestCase {
    func testExistingReminderTimesCanBeEditedAndDeleted() async throws {
        let session = try makeSession()
        let plans = PlansViewModel(session: session)
        plans.beginCreate()
        plans.draft.name = "Synthetic editable plan"
        plans.draft.localTimes = ["08:00", "18:02"]
        XCTAssertEqual(plans.draft.reminderTimes.count, 2)

        let firstId = try XCTUnwrap(plans.draft.reminderTimes.first?.id)
        var calendar = Calendar.current
        calendar.timeZone = .current
        let edited = try XCTUnwrap(calendar.date(bySettingHour: 9, minute: 15, second: 0, of: Date()))
        plans.setReminderTime(id: firstId, date: edited)
        XCTAssertEqual(plans.draft.reminderTimes.first?.localTime, "09:15")
        XCTAssertEqual(plans.draft.localTimes, ["09:15", "18:02"])

        let secondId = try XCTUnwrap(plans.draft.reminderTimes.last?.id)
        plans.deleteReminderTime(id: secondId)
        XCTAssertEqual(plans.draft.localTimes, ["09:15"])

        plans.addReminderTime(now: DisplayFormat.date(fromLocalTime: "21:30"))
        XCTAssertTrue(plans.draft.localTimes.contains("21:30"))
        XCTAssertEqual(Set(plans.draft.localTimes).count, plans.draft.localTimes.count)

        let saved = await plans.saveDraft()
        XCTAssertTrue(saved)
        let stored = try XCTUnwrap(session.plans.first)
        XCTAssertEqual(Set(plans.slots(for: stored).map(\.localTime)), Set(["09:15", "21:30"]))
    }

    func testDuplicateAndEmptyReminderTimesAreRejected() async throws {
        let session = try makeSession()
        let plans = PlansViewModel(session: session)
        plans.beginCreate()
        plans.draft.name = "Synthetic duplicate plan"
        plans.draft.localTimes = ["08:00", "08:00"]
        let duplicateSaved = await plans.saveDraft()
        XCTAssertFalse(duplicateSaved)
        XCTAssertEqual(plans.validationMessage, "提醒时间不能重复。")
        XCTAssertTrue(session.plans.isEmpty)

        plans.draft.localTimes = []
        let emptySaved = await plans.saveDraft()
        XCTAssertFalse(emptySaved)
        XCTAssertEqual(plans.validationMessage, "请至少添加一个提醒时间。")
        XCTAssertTrue(session.plans.isEmpty)
    }

    func testSwipeDeleteRemovesReminderTime() throws {
        let session = try makeSession()
        let plans = PlansViewModel(session: session)
        plans.beginCreate()
        plans.draft.localTimes = ["08:00", "12:00", "18:02"]
        plans.deleteReminderTimes(at: IndexSet(integer: 1))
        XCTAssertEqual(plans.draft.localTimes, ["08:00", "18:02"])
    }

    func testAntiandrogenPlanSummaryUsesCompoundName() async throws {
        let session = try makeSession()
        let plans = PlansViewModel(session: session)
        plans.beginCreate()
        plans.draft.name = "Synthetic CPA plan"
        plans.draft.route = "ANTIANDROGEN"
        plans.draft.ester = "EV"
        plans.draft.doseMGText = "50"
        plans.draft.antiAndrogenType = 0
        plans.draft.localTimes = ["21:00"]
        let saved = await plans.saveDraft()
        XCTAssertTrue(saved)
        let stored = try XCTUnwrap(session.plans.first)
        XCTAssertEqual(
            DisplayFormat.medicationSummary(
                route: stored.route,
                ester: stored.ester,
                doseMG: stored.doseMG,
                extras: stored.extras
            ),
            "抗雄药物 · 醋酸环丙孕酮 · 50 mg"
        )
        XCTAssertNotEqual(
            DisplayFormat.compoundTitle(route: stored.route, ester: stored.ester, extras: stored.extras),
            "戊酸雌二醇"
        )
    }
}
