import CommonCrypto
import CryptoKit
import Foundation
import Security

protocol BackupRandomSource {
    func nextBytes(_ length: Int) throws -> Data
}

struct SecureBackupRandomSource: BackupRandomSource {
    func nextBytes(_ length: Int) throws -> Data {
        var bytes = Data(count: length)
        let status = bytes.withUnsafeMutableBytes { buffer in
            SecRandomCopyBytes(kSecRandomDefault, length, buffer.baseAddress!)
        }
        guard status == errSecSuccess else {
            throw BackupCodecError(.cryptoFailure)
        }
        return bytes
    }
}

enum EvoluneBackupCrypto {
    /// PBKDF2-HMAC-SHA256, 256-bit key. Password is UTF-8, matching Android `PBEKeySpec`.
    static func deriveKey(passphrase: String, salt: Data, iterations: Int) throws -> Data {
        var derived = Data(count: EvoluneBackupFormat.derivedKeyLengthBits / 8)
        let password = Array(passphrase.utf8)
        let status = derived.withUnsafeMutableBytes { derivedBuffer in
            salt.withUnsafeBytes { saltBuffer in
                CCKeyDerivationPBKDF(
                    CCPBKDFAlgorithm(kCCPBKDF2),
                    password,
                    password.count,
                    saltBuffer.bindMemory(to: UInt8.self).baseAddress,
                    salt.count,
                    CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256),
                    UInt32(iterations),
                    derivedBuffer.bindMemory(to: UInt8.self).baseAddress,
                    EvoluneBackupFormat.derivedKeyLengthBits / 8
                )
            }
        }
        guard status == kCCSuccess else {
            throw BackupCodecError(.cryptoFailure)
        }
        return derived
    }

    /// AES-256-GCM with 12-byte nonce and 128-bit tag. Output is ciphertext || tag, matching Java `doFinal`.
    static func seal(plaintext: Data, key: Data, nonce: Data, aad: Data) throws -> Data {
        let symmetricKey = SymmetricKey(data: key)
        let gcmNonce = try AES.GCM.Nonce(data: nonce)
        let sealed = try AES.GCM.seal(plaintext, using: symmetricKey, nonce: gcmNonce, authenticating: aad)
        var combined = Data(sealed.ciphertext)
        combined.append(sealed.tag)
        return combined
    }

    static func open(ciphertextAndTag: Data, key: Data, nonce: Data, aad: Data) throws -> Data {
        guard ciphertextAndTag.count > EvoluneBackupFormat.gcmTagBytes else {
            throw BackupCodecError(.malformedEnvelope, field: "ciphertext")
        }
        let tagStart = ciphertextAndTag.count - EvoluneBackupFormat.gcmTagBytes
        let ciphertext = ciphertextAndTag.prefix(tagStart)
        let tag = ciphertextAndTag.suffix(EvoluneBackupFormat.gcmTagBytes)
        let symmetricKey = SymmetricKey(data: key)
        let gcmNonce = try AES.GCM.Nonce(data: nonce)
        let box = try AES.GCM.SealedBox(nonce: gcmNonce, ciphertext: ciphertext, tag: tag)
        do {
            return try AES.GCM.open(box, using: symmetricKey, authenticating: aad)
        } catch {
            throw BackupCodecError(.authenticationFailed)
        }
    }
}
