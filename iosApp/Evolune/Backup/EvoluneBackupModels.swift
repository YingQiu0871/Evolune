import Foundation

struct EvoluneBackupPayload: Equatable {
    var medicationPlans: [BackupMedicationPlan]
    var scheduledDoseSlots: [BackupScheduledDoseSlot]
    var doseEvents: [BackupDoseEvent]
    var settings: BackupSettings
    /// Schema v3 only. `nil` means the payload has no lab section (schema v1/v2).
    var labResults: [BackupLabResult]?
}

struct BackupLabResult: Equatable {
    var id: String
    var measuredAt: String
    var value: Double
    var unit: String
    var revision: Int64
}

struct BackupMedicationPlan: Equatable {
    var id: String
    var name: String
    var route: String
    var ester: String
    var doseMG: Double
    var scheduleType: String
    var daysOfWeek: [Int]
    var intervalDays: Int
    var isEnabled: Bool
    var extras: [String: Double]
    var createdAt: String
}

struct BackupScheduledDoseSlot: Equatable {
    var id: String
    var planId: String
    var localTime: String
    var position: Int
}

struct BackupDoseEvent: Equatable {
    var id: String
    var route: String
    var occurredAt: String
    var zoneId: String?
    var localDate: String?
    var doseMG: Double
    var ester: String
    var extras: [String: Double]
    var slotId: String?
    var source: String
    var status: String
    var revision: Int64
}

struct BackupSettings: Equatable {
    var bodyWeightKg: Double
    var themeMode: String
    var colorTheme: String
    var autoCheckUpdates: Bool
    var timeFormat: String
    var themeColorSource: String?
    var themePresetId: String?

    /// Matches Android `withCanonicalThemeState()` used on every encode.
    func withCanonicalThemeState() -> BackupSettings {
        if themeColorSource != nil { return self }
        if colorTheme == "DYNAMIC" {
            var copy = self
            copy.themeColorSource = "DYNAMIC"
            copy.themePresetId = nil
            return copy
        }
        var copy = self
        copy.themeColorSource = "PRESET"
        copy.themePresetId = EvoluneBackupFormat.legacyBuiltinPresetId
        return copy
    }
}

struct BackupProducerMetadata: Equatable {
    var createdAt: String
    var producerAppVersionName: String
    var producerAppVersionCode: Int
}

struct EvoluneBackupEnvelope: Equatable {
    var magic: String
    var envelopeFormatVersion: Int
    var payloadSchemaVersion: Int
    var createdAt: String
    var producerAppVersionName: String
    var producerAppVersionCode: Int
    var encryptionAlgorithm: String
    var kdfAlgorithm: String
    var kdfIterations: Int
    var derivedKeyLengthBits: Int
    var saltBase64: String
    var nonceBase64: String
    var ciphertextBase64: String
}

struct EvoluneBackupDecodeSuccess: Equatable {
    var payload: EvoluneBackupPayload
    var metadata: BackupProducerMetadata
}
