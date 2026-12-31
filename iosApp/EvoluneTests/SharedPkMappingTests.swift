import EvoluneCore
import XCTest
@testable import Evolune

final class SharedPkMappingTests: XCTestCase {
    func testLocalEventMapsToSharedPkRouteAndEster() throws {
        let event = LocalDoseEvent(
            id: SyntheticFixtures.eventId,
            route: "INJECTION",
            timeH: 0.0,
            doseMG: 1.0,
            ester: "EV",
            extras: [:],
            occurredAtEpochMillis: 0,
            zoneId: "UTC",
            localDate: "2026-01-03",
            slotId: SyntheticFixtures.slotId,
            source: "MANUAL",
            status: "RECORDED",
            revision: 1
        )
        let mapped = try XCTUnwrap(SharedPkMapping.pkDoseEvent(from: event))
        XCTAssertEqual(mapped.route, Route.injection)
        XCTAssertEqual(mapped.ester, Ester.ev)
        XCTAssertEqual(mapped.doseMG, 1.0)
        XCTAssertEqual(SharedPkMapping.route(from: "PATCH_APPLY"), Route.patchApply)
        XCTAssertEqual(SharedPkMapping.ester(from: "EC"), Ester.ec)
    }
}
