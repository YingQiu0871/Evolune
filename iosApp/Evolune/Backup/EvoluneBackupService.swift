import Foundation

/// Bidirectional backup v3 import/export against the iOS local store.
final class EvoluneBackupService {
    private let store: EvoluneLocalStore
    private let codec: EvoluneBackupCodec

    init(store: EvoluneLocalStore, codec: EvoluneBackupCodec = EvoluneBackupCodec()) {
        self.store = store
        self.codec = codec
    }

    func exportV3(
        passphrase: String,
        metadata: BackupProducerMetadata,
        kdfIterations: Int = EvoluneBackupFormat.defaultKdfIterations
    ) throws -> Data {
        let payload = try store.snapshotPayload(includeEmptyLabsAsV3: true)
        return try codec.encrypt(
            payload: payload,
            passphrase: passphrase,
            metadata: metadata,
            kdfIterations: kdfIterations
        )
    }

    func importBackup(bytes: Data, passphrase: String) throws -> EvoluneBackupDecodeSuccess {
        let decoded = try codec.decrypt(bytes: bytes, passphrase: passphrase)
        try store.restore(decoded.payload)
        return decoded
    }
}
