import XCTest
@testable import Evolune

@MainActor
final class SettingsAndNavigationTests: XCTestCase {
    func testRootTabsAreRecordsTrendPlansAndSettings() {
        XCTAssertEqual(RootTab.allCases.map(\.title), ["记录", "趋势", "计划", "设置"])
        XCTAssertEqual(RootTab.allCases.count, 4)
        XCTAssertFalse(RootTab.allCases.map(\.title).contains("化验"))
    }

    func testBodyWeightSaveRequiresChangeAndValidRange() throws {
        let session = try makeSession()
        let settings = SettingsViewModel(session: session)
        XCTAssertEqual(session.settings.bodyWeightKg, 55)
        XCTAssertFalse(settings.canSaveWeight)
        XCTAssertFalse(settings.savedConfirmationVisible)

        settings.weightText = "0"
        settings.weightTextDidChange()
        XCTAssertFalse(settings.canSaveWeight)
        XCTAssertEqual(settings.validationMessage, "请输入有效的体重 (0–300 kg)。")
        XCTAssertFalse(settings.saveWeight())
        XCTAssertEqual(session.settings.bodyWeightKg, 55)

        settings.weightText = "301"
        settings.weightTextDidChange()
        XCTAssertFalse(settings.canSaveWeight)
        XCTAssertEqual(settings.validationMessage, "请输入有效的体重 (0–300 kg)。")

        settings.weightText = "62.5"
        settings.weightTextDidChange()
        XCTAssertTrue(settings.canSaveWeight)
        XCTAssertNil(settings.validationMessage)
        XCTAssertTrue(settings.saveWeight())
        XCTAssertEqual(session.settings.bodyWeightKg, 62.5)
        XCTAssertTrue(settings.savedConfirmationVisible)
        XCTAssertFalse(settings.canSaveWeight)

        settings.weightText = "62.5"
        settings.weightTextDidChange()
        XCTAssertFalse(settings.savedConfirmationVisible)
        XCTAssertFalse(settings.canSaveWeight)
    }

    func testLabsLiveInSettingsSummaryRatherThanATab() throws {
        let session = try makeSession()
        let settings = SettingsViewModel(session: session)
        XCTAssertEqual(settings.labCountSummary, "暂无")

        try session.store.upsertLab(
            LocalLabResult(
                id: SyntheticFixtures.labId,
                measuredAtEpochMillis: 1_767_517_800_000,
                value: 100,
                unit: "PG_PER_ML",
                revision: 1
            )
        )
        session.reload()
        XCTAssertEqual(SettingsViewModel(session: session).labCountSummary, "1 条")
        XCTAssertEqual(RootTab.allCases.count, 4)
    }
}
