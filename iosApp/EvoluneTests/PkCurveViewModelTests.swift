import XCTest
@testable import Evolune

@MainActor
final class PkCurveViewModelTests: XCTestCase {
    func testCurveUsesPersistedEventsAndCalibrationStaysOffByDefault() throws {
        let session = try makeSession()
        try seedSyntheticDose(session)
        let model = PkCurveViewModel(session: session)
        model.refresh(now: Date(timeIntervalSince1970: 1_767_427_200 + 24 * 3600))

        XCTAssertFalse(session.settings.calibrateE2Curve)
        XCTAssertFalse(model.calibrateEnabled)
        XCTAssertFalse(model.snapshot.e2Points.isEmpty)
        XCTAssertEqual(model.snapshot.calibrationScale, 1.0)
        XCTAssertNotNil(model.snapshot.currentE2PgMl)
        XCTAssertGreaterThan(model.snapshot.currentE2PgMl ?? 0, 0)
    }

    func testCalibrationDisplayLayerScalesCurveWithoutChangingDefaultOffPath() throws {
        let session = try makeSession()
        try seedSyntheticDose(session)
        try session.store.upsertLab(
            LocalLabResult(
                id: SyntheticFixtures.labId,
                measuredAtEpochMillis: 1_767_427_200_000 + 12 * 3_600_000,
                value: 400.0,
                unit: "PG_PER_ML",
                revision: 1
            )
        )
        session.reload()

        let now = Date(timeIntervalSince1970: 1_767_427_200 + 24 * 3600)
        let model = PkCurveViewModel(session: session)
        model.refresh(now: now)
        let uncalibrated = try XCTUnwrap(model.snapshot.currentE2PgMl)
        let uncalibratedPeak = model.snapshot.e2Points.map(\.concentration).max() ?? 0

        model.setCalibrationDisplay(true)
        model.refresh(now: now)
        XCTAssertTrue(session.settings.calibrateE2Curve)
        XCTAssertGreaterThan(model.snapshot.calibrationLabCount, 0)
        XCTAssertNotEqual(model.snapshot.calibrationScale, 1.0, accuracy: 0.0001)
        let calibrated = try XCTUnwrap(model.snapshot.currentE2PgMl)
        XCTAssertEqual(calibrated, uncalibrated * model.snapshot.calibrationScale, accuracy: 0.05)
        let calibratedPeak = model.snapshot.e2Points.map(\.concentration).max() ?? 0
        XCTAssertEqual(calibratedPeak, uncalibratedPeak * model.snapshot.calibrationScale, accuracy: 0.05)

        model.setWindow(.days30)
        XCTAssertEqual(model.window, .days30)
        XCTAssertFalse(model.snapshot.e2Points.isEmpty)
    }

    func testWindowSwitchingKeepsCurveInsideRequestedSpan() throws {
        let session = try makeSession()
        try seedSyntheticDose(session)
        let now = Date(timeIntervalSince1970: 1_767_427_200 + 2 * 24 * 3600)
        let model = PkCurveViewModel(session: session)
        model.setWindow(.days7)
        model.refresh(now: now)
        let first = try XCTUnwrap(model.snapshot.e2Points.first)
        let last = try XCTUnwrap(model.snapshot.e2Points.last)
        let spanHours = last.timeH - first.timeH
        XCTAssertEqual(spanHours, 7 * 24 + 7 * 8, accuracy: 0.1)
    }

    func testCurrentConcentrationIsEvaluatedAtNowRatherThanChartInterpolation() throws {
        let session = try makeSession()
        let now = Date(timeIntervalSince1970: 1_767_427_200)
        try session.store.upsertEvent(
            LocalDoseEvent(
                id: SyntheticFixtures.eventId,
                route: "ORAL",
                timeH: SharedPkMapping.epochMillisToTimeH(DisplayFormat.epochMillis(now)),
                doseMG: 1.0,
                ester: "E2",
                extras: [:],
                occurredAtEpochMillis: DisplayFormat.epochMillis(now),
                zoneId: "UTC",
                localDate: "2026-01-03",
                slotId: nil,
                source: "MANUAL",
                status: "RECORDED",
                revision: 1
            )
        )
        session.reload()
        let model = PkCurveViewModel(session: session)
        model.setWindow(.days7)
        model.refresh(now: now)
        let current = try XCTUnwrap(model.snapshot.currentE2PgMl)
        XCTAssertEqual(current, 0, accuracy: 0.05)

        model.setWindow(.days30)
        model.refresh(now: now)
        XCTAssertEqual(try XCTUnwrap(model.snapshot.currentE2PgMl), current, accuracy: 0.05)
    }

    private func seedSyntheticDose(_ session: AppSession) throws {
        try session.store.upsertEvent(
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
                slotId: nil,
                source: "MANUAL",
                status: "RECORDED",
                revision: 1
            )
        )
        session.reload()
    }
}
