import XCTest
@testable import Evolune

final class LocalStoreTests: XCTestCase {
    func testCrudRoundTripPreservesPlansSlotsEventsLabsAndSettings() throws {
        let store = try EvoluneLocalStore.inMemory()

        try store.upsertPlan(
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
        try store.upsertSlot(
            LocalScheduledDoseSlot(
                id: SyntheticFixtures.slotId,
                planId: SyntheticFixtures.planId,
                localTime: "08:00",
                position: 0
            )
        )
        try store.upsertEvent(
            LocalDoseEvent(
                id: SyntheticFixtures.eventId,
                route: "INJECTION",
                timeH: SharedPkMapping.epochMillisToTimeH(1_767_427_200_000),
                doseMG: 1.0,
                ester: "EV",
                extras: [:],
                occurredAtEpochMillis: 1_767_427_200_000,
                zoneId: "UTC",
                localDate: "2026-01-03",
                slotId: SyntheticFixtures.slotId,
                source: "MANUAL",
                status: "RECORDED",
                revision: 1
            )
        )
        try store.upsertLab(
            LocalLabResult(
                id: SyntheticFixtures.labId,
                measuredAtEpochMillis: 1_767_517_800_125,
                value: 100.0,
                unit: "PG_PER_ML",
                revision: 1
            )
        )
        var settings = LocalSettings.default
        settings.calibrateE2Curve = true
        settings.bodyWeightKg = 55.0
        try store.saveSettings(settings)

        XCTAssertEqual(try store.plans().count, 1)
        XCTAssertEqual(try store.slots().first?.localTime, "08:00")
        XCTAssertEqual(try store.events().first?.ester, "EV")
        XCTAssertEqual(try store.labs().first?.value, 100.0)
        XCTAssertEqual(try store.settings().calibrateE2Curve, true)

        try store.deleteEvent(id: SyntheticFixtures.eventId)
        XCTAssertTrue(try store.events().isEmpty)
        try store.deleteLab(id: SyntheticFixtures.labId)
        XCTAssertTrue(try store.labs().isEmpty)
        try store.deleteSlot(id: SyntheticFixtures.slotId)
        try store.deletePlan(id: SyntheticFixtures.planId)
        XCTAssertTrue(try store.plans().isEmpty)
    }

    func testRestoreThenSnapshotRoundTrip() throws {
        let store = try EvoluneLocalStore.inMemory()
        try store.restore(SyntheticFixtures.payload())
        let snapshot = try store.snapshotPayload()
        XCTAssertEqual(snapshot.medicationPlans, SyntheticFixtures.payload().medicationPlans)
        XCTAssertEqual(snapshot.scheduledDoseSlots, SyntheticFixtures.payload().scheduledDoseSlots)
        XCTAssertEqual(snapshot.doseEvents.first?.id, SyntheticFixtures.eventId)
        XCTAssertEqual(snapshot.labResults?.first?.unit, "PG_PER_ML")
        XCTAssertEqual(snapshot.settings.bodyWeightKg, 55.0)
        XCTAssertEqual(try store.settings().calibrateE2Curve, false)
    }

    func testDeletingSlotRenumbersRemainingPositionsAndExportSucceeds() throws {
        let store = try EvoluneLocalStore.inMemory()
        try store.restore(SyntheticFixtures.payload())
        let secondSlotId = "55555555-5555-4555-8555-555555555555"
        try store.upsertSlot(
            LocalScheduledDoseSlot(
                id: secondSlotId,
                planId: SyntheticFixtures.planId,
                localTime: "20:00",
                position: 1
            )
        )

        try store.deleteSlot(id: SyntheticFixtures.slotId)

        let remaining = try store.slots()
        XCTAssertEqual(remaining.map(\.id), [secondSlotId])
        XCTAssertEqual(remaining.map(\.position), [0])
        XCTAssertEqual(try store.plans().first?.timeOfDay, ["20:00"])

        let snapshot = try store.snapshotPayload()
        switch EvoluneBackupCodec().validate(snapshot) {
        case .valid:
            break
        case .invalid(let error):
            XCTFail("export snapshot should stay valid after slot deletion: \(error)")
        }
        let exported = try EvoluneBackupService(store: store).exportV3(
            passphrase: SyntheticFixtures.passphrase,
            metadata: SyntheticFixtures.metadata,
            kdfIterations: SyntheticFixtures.kdfIterations
        )
        XCTAssertFalse(exported.isEmpty)
    }
}
