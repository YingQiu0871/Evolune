import XCTest
@testable import Evolune

@MainActor
final class LabsAndBackupViewModelTests: XCTestCase {
    func testLabCrudAndValidation() throws {
        let session = try makeSession()
        let labs = LabsViewModel(session: session)
        labs.beginCreate()
        labs.draft.valueText = "100"
        labs.draft.unit = "PG_PER_ML"
        labs.draft.measuredAt = Date(timeIntervalSince1970: 1_767_517_800)
        labs.draft.note = "synthetic lab note"
        XCTAssertTrue(labs.saveDraft(now: Date(timeIntervalSince1970: 1_767_600_000)))
        XCTAssertEqual(session.labs.count, 1)
        XCTAssertEqual(session.labNotes[session.labs[0].id], "synthetic lab note")

        let created = try XCTUnwrap(session.labs.first)
        labs.beginEdit(created)
        labs.draft.valueText = "120"
        XCTAssertTrue(labs.saveDraft(now: Date(timeIntervalSince1970: 1_767_600_000)))
        XCTAssertEqual(session.labs.first?.value, 120)
        XCTAssertEqual(session.labs.first?.revision, 2)

        labs.delete(try XCTUnwrap(session.labs.first))
        XCTAssertTrue(session.labs.isEmpty)

        labs.beginCreate()
        labs.draft.valueText = "-1"
        XCTAssertFalse(labs.saveDraft())
        XCTAssertEqual(labs.validationMessage, "化验数值必须大于 0。")
    }

    func testBackupExportImportAndTypedErrors() throws {
        let source = try makeSession()
        try source.store.restore(SyntheticFixtures.payload())
        source.reload()
        let exporter = BackupViewModel(session: source, kdfIterations: SyntheticFixtures.kdfIterations)
        exporter.exportPassword = SyntheticFixtures.passphrase
        exporter.exportNow(now: Date(timeIntervalSince1970: 1_767_600_000))
        let exported = try XCTUnwrap(exporter.exportDocument?.data)
        XCTAssertFalse(exported.isEmpty)

        let destination = try makeSession()
        let importer = BackupViewModel(session: destination, kdfIterations: SyntheticFixtures.kdfIterations)
        importer.pendingImportBytes = exported
        importer.importPassword = SyntheticFixtures.passphrase
        importer.importNow()
        XCTAssertEqual(destination.events.first?.id, SyntheticFixtures.eventId)
        XCTAssertEqual(destination.labs.first?.value, 100)
        XCTAssertEqual(importer.statusMessage, "备份已导入。")
        XCTAssertNil(importer.errorMessage)

        importer.pendingImportBytes = exported
        importer.importPassword = "wrong-synthetic-passphrase"
        importer.importNow()
        XCTAssertEqual(importer.errorMessage, "密码不正确，无法打开这份备份。")

        importer.pendingImportBytes = Data("not-a-backup".utf8)
        importer.importPassword = SyntheticFixtures.passphrase
        importer.importNow()
        XCTAssertEqual(importer.errorMessage, "备份文件已损坏，或不是 Evolune 加密备份。")
    }

    func testUnsupportedVersionMessage() throws {
        let session = try makeSession()
        let codec = EvoluneBackupCodec()
        var encoded = try codec.encrypt(
            payload: SyntheticFixtures.payload(),
            passphrase: SyntheticFixtures.passphrase,
            metadata: SyntheticFixtures.metadata,
            kdfIterations: SyntheticFixtures.kdfIterations
        )
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        object["payloadSchemaVersion"] = 99
        encoded = try JSONSerialization.data(withJSONObject: object)
        let backup = BackupViewModel(session: session, kdfIterations: SyntheticFixtures.kdfIterations)
        backup.pendingImportBytes = encoded
        backup.importPassword = SyntheticFixtures.passphrase
        backup.importNow()
        XCTAssertEqual(backup.errorMessage, "这份备份的版本不受当前应用支持。")
    }
}
