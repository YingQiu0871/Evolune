import Foundation

/// Local dose event mirroring Android Room `dose_events` plus backup v3 fields.
struct LocalDoseEvent: Equatable, Identifiable {
    var id: String
    var route: String
    var timeH: Double
    var doseMG: Double
    var ester: String
    var extras: [String: Double]
    var occurredAtEpochMillis: Int64
    var zoneId: String?
    var localDate: String?
    var slotId: String?
    var source: String
    var status: String
    var revision: Int64
}

/// Local medication plan mirroring Android Room `medication_plans`.
struct LocalMedicationPlan: Equatable, Identifiable {
    var id: String
    var name: String
    var route: String
    var ester: String
    var doseMG: Double
    var scheduleType: String
    var timeOfDay: [String]
    var daysOfWeek: [Int]
    var intervalDays: Int
    var isEnabled: Bool
    var extras: [String: Double]
    var createdAtEpochMillis: Int64
}

/// Local scheduled slot mirroring Android Room `scheduled_dose_slots`.
struct LocalScheduledDoseSlot: Equatable, Identifiable {
    var id: String
    var planId: String
    var localTime: String
    var position: Int
}

/// Local lab result mirroring Android `evolune_labs.lab_results`.
struct LocalLabResult: Equatable, Identifiable {
    var id: String
    var measuredAtEpochMillis: Int64
    var value: Double
    var unit: String
    var revision: Int64
}

/// Settings + local-only calibration/display flags. Backup v3 writes only the backup subset.
struct LocalSettings: Equatable {
    var bodyWeightKg: Double
    var themeMode: String
    var colorTheme: String
    var autoCheckUpdates: Bool
    var timeFormat: String
    var themeColorSource: String
    var themePresetId: String?
    var showCpaCurve: Bool
    var calibrateE2Curve: Bool

    static let `default` = LocalSettings(
        bodyWeightKg: 55.0,
        themeMode: "SYSTEM",
        colorTheme: "DYNAMIC",
        autoCheckUpdates: true,
        timeFormat: "SYSTEM",
        themeColorSource: "DYNAMIC",
        themePresetId: nil,
        showCpaCurve: false,
        calibrateE2Curve: false
    )

    func toBackupSettings() -> BackupSettings {
        BackupSettings(
            bodyWeightKg: bodyWeightKg,
            themeMode: themeMode,
            colorTheme: themeColorSource == "PRESET" ? "BUILTIN" : "DYNAMIC",
            autoCheckUpdates: autoCheckUpdates,
            timeFormat: timeFormat,
            themeColorSource: themeColorSource,
            themePresetId: themeColorSource == "PRESET" ? (themePresetId ?? EvoluneBackupFormat.legacyBuiltinPresetId) : nil
        )
    }

    static func fromBackup(_ settings: BackupSettings, preservingLocal local: LocalSettings) -> LocalSettings {
        let canonical = settings.withCanonicalThemeState()
        let source = canonical.themeColorSource ?? (canonical.colorTheme == "BUILTIN" ? "PRESET" : "DYNAMIC")
        return LocalSettings(
            bodyWeightKg: canonical.bodyWeightKg,
            themeMode: canonical.themeMode,
            colorTheme: source == "PRESET" ? "BUILTIN" : "DYNAMIC",
            autoCheckUpdates: canonical.autoCheckUpdates,
            timeFormat: canonical.timeFormat,
            themeColorSource: source,
            themePresetId: source == "PRESET" ? (canonical.themePresetId ?? EvoluneBackupFormat.legacyBuiltinPresetId) : nil,
            showCpaCurve: local.showCpaCurve,
            calibrateE2Curve: local.calibrateE2Curve
        )
    }
}

enum LocalNoteKind {
    static let event = "EVENT"
    static let lab = "LAB"
}

enum LocalStoreError: Error, Equatable {
    case sqlite(String)
    case invalidData(String)
}
