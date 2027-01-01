import XCTest
@testable import Evolune

final class DisplayFormatTests: XCTestCase {
    func testAntiandrogenCompoundUsesSelectedDrugRatherThanEsterPlaceholder() {
        XCTAssertEqual(
            DisplayFormat.compoundTitle(route: "ANTIANDROGEN", ester: "EV", extras: ["ANTI_ANDROGEN_TYPE": 0]),
            "醋酸环丙孕酮"
        )
        XCTAssertEqual(
            DisplayFormat.compoundTitle(route: "ANTIANDROGEN", ester: "EV", extras: ["ANTI_ANDROGEN_TYPE": 2]),
            "比卡鲁胺"
        )
        XCTAssertEqual(
            DisplayFormat.compoundTitle(route: "ANTIANDROGEN", ester: "E2", extras: ["ANTI_ANDROGEN_TYPE": 3]),
            "螺内酯"
        )
        XCTAssertEqual(
            DisplayFormat.medicationSummary(
                route: "ANTIANDROGEN",
                ester: "EV",
                doseMG: 50,
                extras: ["ANTI_ANDROGEN_TYPE": 0]
            ),
            "抗雄药物 · 醋酸环丙孕酮 · 50 mg"
        )
        XCTAssertEqual(
            DisplayFormat.compoundTitle(route: "INJECTION", ester: "EV", extras: [:]),
            "戊酸雌二醇"
        )
    }

    func testChartDayLabelsStayCompact() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let december = calendar.date(from: DateComponents(year: 2026, month: 12, day: 28))!
        let january = calendar.date(from: DateComponents(year: 2027, month: 1, day: 1))!
        XCTAssertEqual(DisplayFormat.chartDay(december, calendar: calendar), "12/28")
        XCTAssertEqual(DisplayFormat.chartDay(january, calendar: calendar), "1/1")
        XCTAssertEqual(DisplayFormat.chartDayStride(for: 7), 1)
        XCTAssertEqual(DisplayFormat.chartDayStride(for: 30), 5)
        XCTAssertEqual(DisplayFormat.chartDayStride(for: 90), 14)
        XCTAssertFalse(DisplayFormat.chartDay(december, calendar: calendar).contains("年"))
    }

    func testDoseAndWeightUnits() {
        XCTAssertEqual(DisplayFormat.doseLabel(1), "1 mg")
        XCTAssertEqual(DisplayFormat.doseLabel(7.5), "7.5 mg")
        XCTAssertEqual(DisplayFormat.weightLabel(55), "55 kg")
        XCTAssertTrue(DisplayFormat.isValidBodyWeight(55))
        XCTAssertFalse(DisplayFormat.isValidBodyWeight(0))
        XCTAssertFalse(DisplayFormat.isValidBodyWeight(301))
    }
}
