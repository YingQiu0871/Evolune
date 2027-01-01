import Foundation

#if DEBUG
enum ScreenshotSeed {
    static let argument = "-EvoluneScreenshotSeed"

    static var isEnabled: Bool {
        ProcessInfo.processInfo.arguments.contains(argument)
    }

    @MainActor
    static func applyIfNeeded(to session: AppSession) {
        guard isEnabled else { return }
        guard session.events.isEmpty, session.plans.isEmpty, session.labs.isEmpty else { return }

        let injectionPlanId = "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa1"
        let antiPlanId = "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa2"
        let now = Date()
        let createdAt = DisplayFormat.epochMillis(now.addingTimeInterval(-3 * 24 * 3600))
        let injectionAt = now.addingTimeInterval(-36 * 3600)
        let cpaAt = now.addingTimeInterval(-20 * 3600)
        let spiroAt = now.addingTimeInterval(-8 * 3600)
        let labAt = now.addingTimeInterval(-30 * 3600)

        let injectionPlan = LocalMedicationPlan(
            id: injectionPlanId,
            name: "Synthetic injection plan",
            route: "INJECTION",
            ester: "EV",
            doseMG: 1.0,
            scheduleType: "DAILY",
            timeOfDay: ["08:00", "18:02"],
            daysOfWeek: [],
            intervalDays: 1,
            isEnabled: true,
            extras: [:],
            createdAtEpochMillis: createdAt
        )
        let antiPlan = LocalMedicationPlan(
            id: antiPlanId,
            name: "Synthetic antiandrogen plan",
            route: "ANTIANDROGEN",
            ester: "EV",
            doseMG: 50,
            scheduleType: "DAILY",
            timeOfDay: ["21:00"],
            daysOfWeek: [],
            intervalDays: 1,
            isEnabled: true,
            extras: ["ANTI_ANDROGEN_TYPE": 0],
            createdAtEpochMillis: createdAt
        )

        do {
            try session.store.upsertPlan(injectionPlan)
            try session.store.replaceSlots(planId: injectionPlanId, localTimes: ["08:00", "18:02"])
            try session.store.upsertPlan(antiPlan)
            try session.store.replaceSlots(planId: antiPlanId, localTimes: ["21:00"])
            try session.store.upsertEvent(
                syntheticEvent(
                    id: "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb1",
                    route: "INJECTION",
                    doseMG: 1.0,
                    ester: "EV",
                    extras: [:],
                    at: injectionAt
                )
            )
            try session.store.upsertEvent(
                syntheticEvent(
                    id: "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb2",
                    route: "ANTIANDROGEN",
                    doseMG: 50,
                    ester: "EV",
                    extras: ["ANTI_ANDROGEN_TYPE": 0],
                    at: cpaAt
                )
            )
            try session.store.upsertEvent(
                syntheticEvent(
                    id: "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb3",
                    route: "ANTIANDROGEN",
                    doseMG: 25,
                    ester: "EV",
                    extras: ["ANTI_ANDROGEN_TYPE": 3],
                    at: spiroAt
                )
            )
            try session.store.upsertLab(
                LocalLabResult(
                    id: "cccccccc-cccc-4ccc-8ccc-ccccccccccc1",
                    measuredAtEpochMillis: DisplayFormat.epochMillis(labAt),
                    value: 100,
                    unit: "PG_PER_ML",
                    revision: 1
                )
            )
            var settings = session.settings
            settings.bodyWeightKg = 55
            try session.store.saveSettings(settings)
            session.reload()
        } catch {
            session.lastError = BackupUserMessage.from(error)
        }
    }

    private static func syntheticEvent(
        id: String,
        route: String,
        doseMG: Double,
        ester: String,
        extras: [String: Double],
        at date: Date
    ) -> LocalDoseEvent {
        let millis = DisplayFormat.epochMillis(date)
        return LocalDoseEvent(
            id: id,
            route: route,
            timeH: SharedPkMapping.epochMillisToTimeH(millis),
            doseMG: doseMG,
            ester: ester,
            extras: extras,
            occurredAtEpochMillis: millis,
            zoneId: TimeZone.current.identifier,
            localDate: DisplayFormat.localDateString(from: date),
            slotId: nil,
            source: "MANUAL",
            status: "RECORDED",
            revision: 1
        )
    }
}
#endif
