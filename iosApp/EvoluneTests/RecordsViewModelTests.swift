import XCTest
@testable import Evolune

@MainActor
final class RecordsViewModelTests: XCTestCase {
    func testCreateEditDeleteAndQuickRecordRoundTrip() throws {
        let session = try makeSession()
        let records = RecordsViewModel(session: session)

        records.beginCreate()
        records.draft.route = "INJECTION"
        records.draft.ester = "EV"
        records.draft.doseMGText = "1.5"
        records.draft.occurredAt = Date(timeIntervalSince1970: 1_767_427_200)
        records.draft.note = "synthetic note"
        XCTAssertTrue(records.saveDraft())
        XCTAssertEqual(session.events.count, 1)
        XCTAssertEqual(session.events.first?.doseMG, 1.5)
        XCTAssertEqual(session.eventNotes[session.events[0].id], "synthetic note")
        XCTAssertEqual(records.groupedEvents.count, 1)

        let created = try XCTUnwrap(session.events.first)
        records.beginEdit(created)
        records.draft.doseMGText = "2"
        records.draft.note = "updated synthetic note"
        XCTAssertTrue(records.saveDraft())
        XCTAssertEqual(session.events.first?.doseMG, 2)
        XCTAssertEqual(session.events.first?.revision, 2)
        XCTAssertEqual(session.eventNotes[created.id], "updated synthetic note")

        records.delete(try XCTUnwrap(session.events.first))
        XCTAssertTrue(session.events.isEmpty)

        try session.store.upsertPlan(
            LocalMedicationPlan(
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
        )
        try session.store.upsertSlot(
            LocalScheduledDoseSlot(
                id: SyntheticFixtures.slotId,
                planId: SyntheticFixtures.planId,
                localTime: "08:00",
                position: 0
            )
        )
        session.reload()
        let plan = try XCTUnwrap(session.plans.first)
        records.quickRecord(plan: plan, slot: session.slots.first)
        XCTAssertEqual(session.events.count, 1)
        XCTAssertEqual(session.events.first?.slotId, SyntheticFixtures.slotId)
        XCTAssertEqual(session.events.first?.source, "MANUAL")
        XCTAssertEqual(session.events.first?.ester, "EV")
    }

    func testInvalidDoseIsRejected() throws {
        let session = try makeSession()
        let records = RecordsViewModel(session: session)
        records.beginCreate()
        records.draft.doseMGText = "0"
        XCTAssertFalse(records.saveDraft())
        XCTAssertTrue(session.events.isEmpty)
        XCTAssertEqual(records.validationMessage, "请输入大于 0 的剂量。")
    }

    func testManualAntiandrogenRecordStoresCpaTypeForCurveDisplay() throws {
        let session = try makeSession()
        let records = RecordsViewModel(session: session)
        records.beginCreate()
        records.draft.route = "ANTIANDROGEN"
        records.draft.ester = "E2"
        records.draft.doseMGText = "50"
        records.draft.antiAndrogenType = 0
        XCTAssertTrue(records.saveDraft())
        XCTAssertEqual(session.events.first?.extras["ANTI_ANDROGEN_TYPE"], 0)
        let stored = try XCTUnwrap(session.events.first)
        XCTAssertEqual(
            DisplayFormat.compoundTitle(route: stored.route, ester: stored.ester, extras: stored.extras),
            "醋酸环丙孕酮"
        )
        XCTAssertEqual(
            DisplayFormat.medicationSummary(
                route: stored.route,
                ester: stored.ester,
                doseMG: stored.doseMG,
                extras: stored.extras
            ),
            "抗雄药物 · 醋酸环丙孕酮 · 50 mg"
        )
    }
}

@MainActor
func makeSession() throws -> AppSession {
    AppSession(store: try EvoluneLocalStore.inMemory(), reminders: InMemoryReminderScheduler())
}
