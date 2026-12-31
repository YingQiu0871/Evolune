import Foundation

/// Codec error codes matching Android `BackupCodecErrorCode`.
enum BackupCodecErrorCode: String, Equatable {
    case notEvoluneBackup = "NOT_EVOLUNE_BACKUP"
    case malformedEnvelope = "MALFORMED_ENVELOPE"
    case unsupportedEnvelopeVersion = "UNSUPPORTED_ENVELOPE_VERSION"
    case unsupportedPayloadVersion = "UNSUPPORTED_PAYLOAD_VERSION"
    case unsupportedCrypto = "UNSUPPORTED_CRYPTO"
    case invalidKdfParameters = "INVALID_KDF_PARAMETERS"
    case authenticationFailed = "AUTHENTICATION_FAILED"
    case malformedPayload = "MALFORMED_PAYLOAD"
    case invalidPayload = "INVALID_PAYLOAD"
    case cryptoFailure = "CRYPTO_FAILURE"
    case invalidSecret = "INVALID_SECRET"
}

struct BackupCodecError: Error, Equatable {
    var code: BackupCodecErrorCode
    var field: String?

    init(_ code: BackupCodecErrorCode, field: String? = nil) {
        self.code = code
        self.field = field
    }
}

/// High-level typed failures requested for Slice 3 import/export.
enum EvoluneBackupError: Error, Equatable {
    case wrongPassword
    case corrupted
    case unsupportedVersion
    case invalidSecret
    case invalidPayload(field: String?)
    case cryptoFailure

    static func from(_ error: BackupCodecError) -> EvoluneBackupError {
        switch error.code {
        case .authenticationFailed:
            return .wrongPassword
        case .unsupportedEnvelopeVersion, .unsupportedPayloadVersion, .unsupportedCrypto:
            return .unsupportedVersion
        case .invalidSecret:
            return .invalidSecret
        case .invalidPayload:
            return .invalidPayload(field: error.field)
        case .cryptoFailure:
            return .cryptoFailure
        case .notEvoluneBackup, .malformedEnvelope, .invalidKdfParameters, .malformedPayload:
            return .corrupted
        }
    }
}

enum BackupEncodeResult {
    case success(Data)
    case failure(BackupCodecError)
}

enum BackupDecodeResult {
    case success(EvoluneBackupDecodeSuccess)
    case failure(BackupCodecError)
}

enum BackupValidationResult {
    case valid(EvoluneBackupPayload)
    case invalid(BackupCodecError)
}
