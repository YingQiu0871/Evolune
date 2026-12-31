import Foundation
@testable import Evolune

enum SyntheticFixtures {
    static let passphrase = "synthetic-ios-slice3-passphrase"
    static let kdfIterations = 100_000
    static let metadata = BackupProducerMetadata(
        createdAt: "2026-01-05T12:00:00Z",
        producerAppVersionName: "1.12.0",
        producerAppVersionCode: 101_120_000
    )

    static let planId = "11111111-1111-4111-8111-111111111111"
    static let slotId = "22222222-2222-4222-8222-222222222222"
    static let eventId = "33333333-3333-4333-8333-333333333333"
    static let labId = "44444444-4444-4444-8444-444444444444"

    static func payload() -> EvoluneBackupPayload {
        EvoluneBackupPayload(
            medicationPlans: [
                BackupMedicationPlan(
                    id: planId,
                    name: "Synthetic weekly plan",
                    route: "INJECTION",
                    ester: "EV",
                    doseMG: 1.0,
                    scheduleType: "WEEKLY",
                    daysOfWeek: [1, 3, 5],
                    intervalDays: 1,
                    isEnabled: true,
                    extras: [:],
                    createdAt: "2026-01-02T08:00:00Z"
                )
            ],
            scheduledDoseSlots: [
                BackupScheduledDoseSlot(id: slotId, planId: planId, localTime: "08:00", position: 0)
            ],
            doseEvents: [
                BackupDoseEvent(
                    id: eventId,
                    route: "INJECTION",
                    occurredAt: "2026-01-03T08:00:00Z",
                    zoneId: "UTC",
                    localDate: "2026-01-03",
                    doseMG: 1.0,
                    ester: "EV",
                    extras: [:],
                    slotId: slotId,
                    source: "MANUAL",
                    status: "RECORDED",
                    revision: 1
                )
            ],
            settings: BackupSettings(
                bodyWeightKg: 55.0,
                themeMode: "SYSTEM",
                colorTheme: "DYNAMIC",
                autoCheckUpdates: true,
                timeFormat: "SYSTEM",
                themeColorSource: "DYNAMIC",
                themePresetId: nil
            ),
            labResults: [
                BackupLabResult(
                    id: labId,
                    measuredAt: "2026-01-04T09:30:00.125Z",
                    value: 100.0,
                    unit: "PG_PER_ML",
                    revision: 1
                )
            ]
        )
    }

    static func goldenBytes() throws -> Data {
        let bundle = Bundle(for: BundleToken.self)
        if let url = bundle.url(forResource: "schema-v3-synthetic.evolune", withExtension: "json") {
            return try Data(contentsOf: url)
        }
        let fallback = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .appendingPathComponent("Fixtures/schema-v3-synthetic.evolune.json")
        return try Data(contentsOf: fallback)
    }
}

private final class BundleToken {}

struct FixedBackupRandomSource: BackupRandomSource {
    func nextBytes(_ length: Int) throws -> Data {
        switch length {
        case EvoluneBackupFormat.saltBytes:
            return Data((1...16).map { UInt8($0) })
        case EvoluneBackupFormat.nonceBytes:
            return Data((33...44).map { UInt8($0) })
        default:
            throw BackupCodecError(.cryptoFailure)
        }
    }
}
