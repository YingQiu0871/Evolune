import XCTest
@testable import Evolune

final class GoldenFixtureTests: XCTestCase {
    func testAndroidCompatibleGoldenFixtureDecryptsToSyntheticPayload() throws {
        let codec = EvoluneBackupCodec()
        let decoded = try codec.decrypt(
            bytes: try SyntheticFixtures.goldenBytes(),
            passphrase: SyntheticFixtures.passphrase
        )
        XCTAssertEqual(decoded.payload, SyntheticFixtures.payload())
        XCTAssertEqual(decoded.metadata, SyntheticFixtures.metadata)
        XCTAssertEqual(decoded.payload.labResults?.first?.measuredAt, "2026-01-04T09:30:00.125Z")
    }

    func testFixedSaltAndNonceReproduceGoldenEnvelope() throws {
        let codec = EvoluneBackupCodec(randomSource: FixedBackupRandomSource())
        let encoded = try codec.encrypt(
            payload: SyntheticFixtures.payload(),
            passphrase: SyntheticFixtures.passphrase,
            metadata: SyntheticFixtures.metadata,
            kdfIterations: SyntheticFixtures.kdfIterations
        )
        XCTAssertEqual(encoded, try SyntheticFixtures.goldenBytes())
    }

    func testExportImportRestoresLocalStore() throws {
        let source = try EvoluneLocalStore.inMemory()
        try source.restore(SyntheticFixtures.payload())
        var settings = try source.settings()
        settings.calibrateE2Curve = true
        try source.saveSettings(settings)

        let service = EvoluneBackupService(
            store: source,
            codec: EvoluneBackupCodec(randomSource: FixedBackupRandomSource())
        )
        let exported = try service.exportV3(
            passphrase: SyntheticFixtures.passphrase,
            metadata: SyntheticFixtures.metadata,
            kdfIterations: SyntheticFixtures.kdfIterations
        )

        let destination = try EvoluneLocalStore.inMemory()
        let importer = EvoluneBackupService(store: destination)
        let decoded = try importer.importBackup(bytes: exported, passphrase: SyntheticFixtures.passphrase)
        XCTAssertEqual(decoded.payload.labResults?.first?.id, SyntheticFixtures.labId)
        XCTAssertEqual(try destination.events().first?.id, SyntheticFixtures.eventId)
        XCTAssertEqual(try destination.labs().first?.value, 100.0)
        XCTAssertEqual(try destination.settings().calibrateE2Curve, false)
        XCTAssertEqual(try destination.snapshotPayload().medicationPlans.first?.name, "Synthetic weekly plan")
    }
}
