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
}
