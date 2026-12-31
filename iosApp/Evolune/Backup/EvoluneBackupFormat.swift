import Foundation

/// Wire constants copied from Android `EvoluneBackupFormat`. Do not invent values.
enum EvoluneBackupFormat {
    static let magic = "EVOLUNE_BACKUP"
    static let envelopeFormatVersion = 1
    static let payloadSchemaVersionLegacy = 1
    static let payloadSchemaVersion = 2
    static let payloadSchemaVersionLabResults = 3
    static let supportedPayloadSchemaVersions: Set<Int> = [1, 2, 3]

    static let encryptionAlgorithm = "AES-256-GCM"
    static let kdfAlgorithm = "PBKDF2-HMAC-SHA256"
    static let defaultKdfIterations = 600_000
    static let minKdfIterations = 100_000
    static let maxKdfIterations = 1_000_000
    static let derivedKeyLengthBits = 256
    static let saltBytes = 16
    static let nonceBytes = 12
    static let gcmTagBits = 128
    static let gcmTagBytes = 16

    static let maxBodyWeightKg = 300.0

    static let supportedRoutes: Set<String> = [
        "INJECTION", "ORAL", "SUBLINGUAL", "GEL", "PATCH_APPLY", "PATCH_REMOVE", "ANTIANDROGEN"
    ]
    static let supportedEsters: Set<String> = ["E2", "EB", "EV", "EC", "EN"]
    static let supportedScheduleTypes: Set<String> = ["DAILY", "WEEKLY", "CUSTOM"]
    static let supportedEventSources: Set<String> = [
        "LEGACY", "MANUAL", "JSON_V1", "REMINDER", "WIDGET", "WEAR"
    ]
    static let supportedEventStatuses: Set<String> = ["RECORDED"]
    static let supportedExtraKeys: Set<String> = [
        "CONCENTRATION_MG_ML",
        "AREA_CM2",
        "RELEASE_RATE_UG_PER_DAY",
        "SUBLINGUAL_THETA",
        "SUBLINGUAL_TIER",
        "ANTI_ANDROGEN_TYPE"
    ]
    static let supportedThemeModes: Set<String> = ["LIGHT", "DARK", "AMOLED", "SYSTEM"]
    static let supportedColorThemes: Set<String> = ["DYNAMIC", "BUILTIN"]
    static let supportedTimeFormats: Set<String> = ["SYSTEM", "HOUR_12", "HOUR_24"]
    static let supportedThemePresetIds: Set<String> = [
        "MONET_BLUE", "MONET_VIOLET", "MONET_SAKURA", "MONET_MINT",
        "MONET_TEAL", "MONET_AMBER", "MONET_NEUTRAL", "MONET_LAVENDER",
        "LEGACY_BUILTIN"
    ]
    static let supportedLabUnits: Set<String> = [
        "PG_PER_ML", "PMOL_PER_L", "NG_PER_DL", "NMOL_PER_L"
    ]
    static let legacyBuiltinPresetId = "LEGACY_BUILTIN"

    static let envelopeFields: Set<String> = [
        "magic",
        "envelopeFormatVersion",
        "payloadSchemaVersion",
        "createdAt",
        "producerAppVersionName",
        "producerAppVersionCode",
        "encryptionAlgorithm",
        "kdfAlgorithm",
        "kdfIterations",
        "derivedKeyLengthBits",
        "salt",
        "nonce",
        "ciphertext"
    ]
    static let payloadFieldsV2: Set<String> = [
        "payloadSchemaVersion", "medicationPlans", "scheduledDoseSlots", "doseEvents", "settings"
    ]
    static let payloadFieldsV3: Set<String> = payloadFieldsV2.union(["labResults"])
    static let planFields: Set<String> = [
        "id", "name", "route", "ester", "doseMG", "scheduleType", "daysOfWeek",
        "intervalDays", "isEnabled", "extras", "createdAt"
    ]
    static let slotFields: Set<String> = ["id", "planId", "localTime", "position"]
    static let eventFields: Set<String> = [
        "id", "route", "occurredAt", "zoneId", "localDate", "doseMG", "ester", "extras",
        "slotId", "source", "status", "revision"
    ]
    static let labResultFields: Set<String> = ["id", "measuredAt", "value", "unit", "revision"]
    static let settingsFieldsV1: Set<String> = [
        "bodyWeightKg", "themeMode", "colorTheme", "autoCheckUpdates", "timeFormat"
    ]
    static let settingsFieldsV2: Set<String> = settingsFieldsV1.union([
        "themeColorSource", "themePresetId"
    ])

    static func payloadSchemaVersion(for payload: EvoluneBackupPayload) -> Int {
        payload.labResults != nil ? payloadSchemaVersionLabResults : payloadSchemaVersion
    }
}
