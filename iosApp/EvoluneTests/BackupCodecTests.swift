import XCTest
@testable import Evolune

final class BackupCodecTests: XCTestCase {
    func testEncryptDecryptRoundTripPreservesSchemaV3Fields() throws {
        let codec = EvoluneBackupCodec()
        let encoded = try codec.encrypt(
            payload: SyntheticFixtures.payload(),
            passphrase: SyntheticFixtures.passphrase,
            metadata: SyntheticFixtures.metadata,
            kdfIterations: SyntheticFixtures.kdfIterations
        )
        let decoded = try codec.decrypt(bytes: encoded, passphrase: SyntheticFixtures.passphrase)
        XCTAssertEqual(decoded.payload, SyntheticFixtures.payload())
        XCTAssertEqual(decoded.metadata, SyntheticFixtures.metadata)
        XCTAssertEqual(decoded.payload.labResults?.count, 1)
        XCTAssertEqual(decoded.payload.doseEvents.first?.zoneId, "UTC")
    }

    func testWrongPasswordIsRejected() throws {
        let codec = EvoluneBackupCodec()
        let encoded = try codec.encrypt(
            payload: SyntheticFixtures.payload(),
            passphrase: SyntheticFixtures.passphrase,
            metadata: SyntheticFixtures.metadata,
            kdfIterations: SyntheticFixtures.kdfIterations
        )
        XCTAssertThrowsError(try codec.decrypt(bytes: encoded, passphrase: "wrong-synthetic-passphrase")) { error in
            XCTAssertEqual(error as? EvoluneBackupError, .wrongPassword)
        }
        switch codec.decodeAndValidate(bytes: encoded, passphrase: "wrong-synthetic-passphrase") {
        case .failure(let error):
            XCTAssertEqual(error.code, .authenticationFailed)
        case .success:
            XCTFail("wrong password must fail")
        }
    }

    func testMalformedAndUnsupportedVersionAreRejected() throws {
        let codec = EvoluneBackupCodec()
        XCTAssertThrowsError(try codec.decrypt(bytes: Data(), passphrase: SyntheticFixtures.passphrase)) { error in
            XCTAssertEqual(error as? EvoluneBackupError, .corrupted)
        }
        XCTAssertThrowsError(try codec.decrypt(bytes: Data("not-json".utf8), passphrase: SyntheticFixtures.passphrase)) { error in
            XCTAssertEqual(error as? EvoluneBackupError, .corrupted)
        }

        let encoded = try codec.encrypt(
            payload: SyntheticFixtures.payload(),
            passphrase: SyntheticFixtures.passphrase,
            metadata: SyntheticFixtures.metadata,
            kdfIterations: SyntheticFixtures.kdfIterations
        )
        var envelope = try JSONSerialization.jsonObject(with: encoded) as! [String: Any]
        envelope["payloadSchemaVersion"] = 4
        let future = try JSONSerialization.data(withJSONObject: envelope)
        XCTAssertThrowsError(try codec.decrypt(bytes: future, passphrase: SyntheticFixtures.passphrase)) { error in
            XCTAssertEqual(error as? EvoluneBackupError, .unsupportedVersion)
        }

        envelope["payloadSchemaVersion"] = 3
        envelope["envelopeFormatVersion"] = 2
        let futureEnvelope = try JSONSerialization.data(withJSONObject: envelope)
        XCTAssertThrowsError(try codec.decrypt(bytes: futureEnvelope, passphrase: SyntheticFixtures.passphrase)) { error in
            XCTAssertEqual(error as? EvoluneBackupError, .unsupportedVersion)
        }
    }

    func testTamperedCiphertextFailsAuthentication() throws {
        let codec = EvoluneBackupCodec()
        let encoded = try codec.encrypt(
            payload: SyntheticFixtures.payload(),
            passphrase: SyntheticFixtures.passphrase,
            metadata: SyntheticFixtures.metadata,
            kdfIterations: SyntheticFixtures.kdfIterations
        )
        var envelope = try JSONSerialization.jsonObject(with: encoded) as! [String: Any]
        var ciphertext = Data(base64Encoded: envelope["ciphertext"] as! String)!
        ciphertext[0] ^= 0x01
        envelope["ciphertext"] = ciphertext.base64EncodedString()
        let tampered = try JSONSerialization.data(withJSONObject: envelope)
        XCTAssertThrowsError(try codec.decrypt(bytes: tampered, passphrase: SyntheticFixtures.passphrase)) { error in
            XCTAssertEqual(error as? EvoluneBackupError, .wrongPassword)
        }
    }

    func testJavaFixedOffsetZoneIdsRoundTrip() throws {
        XCTAssertTrue(BackupTime.isValidZoneId("Z"))
        XCTAssertTrue(BackupTime.isValidZoneId("+08:00"))
        XCTAssertTrue(BackupTime.isValidZoneId("GMT+08:00"))
        XCTAssertTrue(BackupTime.isValidZoneId("UTC"))
        XCTAssertTrue(BackupTime.isValidZoneId("UT"))
        XCTAssertTrue(BackupTime.isValidZoneId("GMT0"))
        XCTAssertTrue(BackupTime.isValidZoneId("UCT"))
        XCTAssertTrue(BackupTime.isValidZoneId("Asia/Shanghai"))
        XCTAssertTrue(BackupTime.isValidZoneId("America/Los_Angeles"))
        XCTAssertFalse(BackupTime.isValidZoneId("+08:60"))
        XCTAssertFalse(BackupTime.isValidZoneId("+8:00"))
        // Android ZoneId.of rejects PST; Apple TimeZone(identifier:) may still resolve it.
        XCTAssertFalse(BackupTime.isValidZoneId("PST"))

        var payload = SyntheticFixtures.payload()
        payload.doseEvents[0].zoneId = "+08:00"
        let codec = EvoluneBackupCodec()
        let encoded = try codec.encrypt(
            payload: payload,
            passphrase: SyntheticFixtures.passphrase,
            metadata: SyntheticFixtures.metadata,
            kdfIterations: SyntheticFixtures.kdfIterations
        )
        let decoded = try codec.decrypt(bytes: encoded, passphrase: SyntheticFixtures.passphrase)
        XCTAssertEqual(decoded.payload.doseEvents.first?.zoneId, "+08:00")

        payload.doseEvents[0].zoneId = "GMT0"
        let encodedGmt0 = try codec.encrypt(
            payload: payload,
            passphrase: SyntheticFixtures.passphrase,
            metadata: SyntheticFixtures.metadata,
            kdfIterations: SyntheticFixtures.kdfIterations
        )
        XCTAssertEqual(
            try codec.decrypt(bytes: encodedGmt0, passphrase: SyntheticFixtures.passphrase).payload.doseEvents.first?.zoneId,
            "GMT0"
        )

        payload.doseEvents[0].zoneId = "Z"
        let encodedZ = try codec.encrypt(
            payload: payload,
            passphrase: SyntheticFixtures.passphrase,
            metadata: SyntheticFixtures.metadata,
            kdfIterations: SyntheticFixtures.kdfIterations
        )
        XCTAssertEqual(
            try codec.decrypt(bytes: encodedZ, passphrase: SyntheticFixtures.passphrase).payload.doseEvents.first?.zoneId,
            "Z"
        )
    }
}
