import Foundation
import SQLite3

/// iOS source of truth. SQLite tables mirror Android Room v3 + labs v1.
final class EvoluneLocalStore {
    private var db: OpaquePointer?
    private let path: String

    static let defaultFileName = "evolune_local.sqlite"

    init(path: String) throws {
        self.path = path
        try open()
        try migrate()
    }

    static func inMemory() throws -> EvoluneLocalStore {
        try EvoluneLocalStore(path: ":memory:")
    }

    deinit {
        if db != nil { sqlite3_close(db) }
    }

    func upsertPlan(_ plan: LocalMedicationPlan) throws {
        try exec(
            """
            INSERT INTO medication_plans
            (id, name, route, ester, doseMG, scheduleType, timeOfDay, daysOfWeek, intervalDays, isEnabled, extras, createdAt)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            ON CONFLICT(id) DO UPDATE SET
              name=excluded.name, route=excluded.route, ester=excluded.ester, doseMG=excluded.doseMG,
              scheduleType=excluded.scheduleType, timeOfDay=excluded.timeOfDay, daysOfWeek=excluded.daysOfWeek,
              intervalDays=excluded.intervalDays, isEnabled=excluded.isEnabled, extras=excluded.extras,
              createdAt=excluded.createdAt
            """,
            bind: { stmt in
                try self.bindText(stmt, 1, plan.id)
                try self.bindText(stmt, 2, plan.name)
                try self.bindText(stmt, 3, plan.route)
                try self.bindText(stmt, 4, plan.ester)
                sqlite3_bind_double(stmt, 5, plan.doseMG)
                try self.bindText(stmt, 6, plan.scheduleType)
                try self.bindText(stmt, 7, try self.encodeJson(plan.timeOfDay))
                try self.bindText(stmt, 8, try self.encodeJson(plan.daysOfWeek))
                sqlite3_bind_int(stmt, 9, Int32(plan.intervalDays))
                sqlite3_bind_int(stmt, 10, plan.isEnabled ? 1 : 0)
                try self.bindText(stmt, 11, try self.encodeJson(plan.extras))
                sqlite3_bind_int64(stmt, 12, plan.createdAtEpochMillis)
            }
        )
    }

    func deletePlan(id: String) throws {
        try exec("DELETE FROM scheduled_dose_slots WHERE planId = ?", bind: { try self.bindText($0, 1, id) })
        try exec("DELETE FROM medication_plans WHERE id = ?", bind: { try self.bindText($0, 1, id) })
    }

    func plans() throws -> [LocalMedicationPlan] {
        try query("SELECT id, name, route, ester, doseMG, scheduleType, timeOfDay, daysOfWeek, intervalDays, isEnabled, extras, createdAt FROM medication_plans ORDER BY id") { stmt in
            LocalMedicationPlan(
                id: try self.string(stmt, 0),
                name: try self.string(stmt, 1),
                route: try self.string(stmt, 2),
                ester: try self.string(stmt, 3),
                doseMG: sqlite3_column_double(stmt, 4),
                scheduleType: try self.string(stmt, 5),
                timeOfDay: try self.decodeJson(self.string(stmt, 6)),
                daysOfWeek: try self.decodeJson(self.string(stmt, 7)),
                intervalDays: Int(sqlite3_column_int(stmt, 8)),
                isEnabled: sqlite3_column_int(stmt, 9) != 0,
                extras: try self.decodeJson(self.string(stmt, 10)),
                createdAtEpochMillis: sqlite3_column_int64(stmt, 11)
            )
        }
    }

    func upsertSlot(_ slot: LocalScheduledDoseSlot) throws {
        try exec(
            """
            INSERT INTO scheduled_dose_slots (id, planId, localTime, position)
            VALUES (?, ?, ?, ?)
            ON CONFLICT(id) DO UPDATE SET planId=excluded.planId, localTime=excluded.localTime, position=excluded.position
            """,
            bind: { stmt in
                try self.bindText(stmt, 1, slot.id)
                try self.bindText(stmt, 2, slot.planId)
                try self.bindText(stmt, 3, slot.localTime)
                sqlite3_bind_int(stmt, 4, Int32(slot.position))
            }
        )
    }

    func deleteSlot(id: String) throws {
        try exec("BEGIN IMMEDIATE")
        do {
            let existing: [LocalScheduledDoseSlot] = try query(
                "SELECT id, planId, localTime, position FROM scheduled_dose_slots WHERE id = ?",
                bind: { try self.bindText($0, 1, id) }
            ) { stmt in
                LocalScheduledDoseSlot(
                    id: try self.string(stmt, 0),
                    planId: try self.string(stmt, 1),
                    localTime: try self.string(stmt, 2),
                    position: Int(sqlite3_column_int(stmt, 3))
                )
            }
            try exec("DELETE FROM scheduled_dose_slots WHERE id = ?", bind: { try self.bindText($0, 1, id) })
            if let planId = existing.first?.planId {
                try renumberSlots(planId: planId)
            }
            try exec("COMMIT")
        } catch {
            try? exec("ROLLBACK")
            throw error
        }
    }

    func slots() throws -> [LocalScheduledDoseSlot] {
        try query("SELECT id, planId, localTime, position FROM scheduled_dose_slots ORDER BY planId, position, id") { stmt in
            LocalScheduledDoseSlot(
                id: try self.string(stmt, 0),
                planId: try self.string(stmt, 1),
                localTime: try self.string(stmt, 2),
                position: Int(sqlite3_column_int(stmt, 3))
            )
        }
    }

    func upsertEvent(_ event: LocalDoseEvent) throws {
        try exec(
            """
            INSERT INTO dose_events
            (id, route, timeH, doseMG, ester, extras, occurredAtEpochMillis, zoneId, localDate, slotId, source, status, revision)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            ON CONFLICT(id) DO UPDATE SET
              route=excluded.route, timeH=excluded.timeH, doseMG=excluded.doseMG, ester=excluded.ester,
              extras=excluded.extras, occurredAtEpochMillis=excluded.occurredAtEpochMillis, zoneId=excluded.zoneId,
              localDate=excluded.localDate, slotId=excluded.slotId, source=excluded.source, status=excluded.status,
              revision=excluded.revision
            """,
            bind: { stmt in
                try self.bindText(stmt, 1, event.id)
                try self.bindText(stmt, 2, event.route)
                sqlite3_bind_double(stmt, 3, event.timeH)
                sqlite3_bind_double(stmt, 4, event.doseMG)
                try self.bindText(stmt, 5, event.ester)
                try self.bindText(stmt, 6, try self.encodeJson(event.extras))
                sqlite3_bind_int64(stmt, 7, event.occurredAtEpochMillis)
                try self.bindOptionalText(stmt, 8, event.zoneId)
                try self.bindOptionalText(stmt, 9, event.localDate)
                try self.bindOptionalText(stmt, 10, event.slotId)
                try self.bindText(stmt, 11, event.source)
                try self.bindText(stmt, 12, event.status)
                sqlite3_bind_int64(stmt, 13, event.revision)
            }
        )
    }

    func deleteEvent(id: String) throws {
        try exec("DELETE FROM dose_events WHERE id = ?", bind: { try self.bindText($0, 1, id) })
        try setNote(kind: LocalNoteKind.event, id: id, note: nil)
    }

    func events() throws -> [LocalDoseEvent] {
        try query(
            """
            SELECT id, route, timeH, doseMG, ester, extras, occurredAtEpochMillis, zoneId, localDate, slotId, source, status, revision
            FROM dose_events ORDER BY occurredAtEpochMillis DESC, id ASC
            """
        ) { stmt in
            LocalDoseEvent(
                id: try self.string(stmt, 0),
                route: try self.string(stmt, 1),
                timeH: sqlite3_column_double(stmt, 2),
                doseMG: sqlite3_column_double(stmt, 3),
                ester: try self.string(stmt, 4),
                extras: try self.decodeJson(self.string(stmt, 5)),
                occurredAtEpochMillis: sqlite3_column_int64(stmt, 6),
                zoneId: self.optionalString(stmt, 7),
                localDate: self.optionalString(stmt, 8),
                slotId: self.optionalString(stmt, 9),
                source: try self.string(stmt, 10),
                status: try self.string(stmt, 11),
                revision: sqlite3_column_int64(stmt, 12)
            )
        }
    }

    func upsertLab(_ lab: LocalLabResult) throws {
        try exec(
            """
            INSERT INTO lab_results (id, measuredAtEpochMillis, value, unit, revision)
            VALUES (?, ?, ?, ?, ?)
            ON CONFLICT(id) DO UPDATE SET
              measuredAtEpochMillis=excluded.measuredAtEpochMillis, value=excluded.value,
              unit=excluded.unit, revision=excluded.revision
            """,
            bind: { stmt in
                try self.bindText(stmt, 1, lab.id)
                sqlite3_bind_int64(stmt, 2, lab.measuredAtEpochMillis)
                sqlite3_bind_double(stmt, 3, lab.value)
                try self.bindText(stmt, 4, lab.unit)
                sqlite3_bind_int64(stmt, 5, lab.revision)
            }
        )
    }

    func deleteLab(id: String) throws {
        try exec("DELETE FROM lab_results WHERE id = ?", bind: { try self.bindText($0, 1, id) })
        try setNote(kind: LocalNoteKind.lab, id: id, note: nil)
    }

    func labs() throws -> [LocalLabResult] {
        try query("SELECT id, measuredAtEpochMillis, value, unit, revision FROM lab_results ORDER BY measuredAtEpochMillis, id") { stmt in
            LocalLabResult(
                id: try self.string(stmt, 0),
                measuredAtEpochMillis: sqlite3_column_int64(stmt, 1),
                value: sqlite3_column_double(stmt, 2),
                unit: try self.string(stmt, 3),
                revision: sqlite3_column_int64(stmt, 4)
            )
        }
    }

    func settings() throws -> LocalSettings {
        let rows: [LocalSettings] = try query(
            """
            SELECT bodyWeightKg, themeMode, colorTheme, autoCheckUpdates, timeFormat,
                   themeColorSource, themePresetId, showCpaCurve, calibrateE2Curve
            FROM settings WHERE id = 1
            """
        ) { stmt in
            LocalSettings(
                bodyWeightKg: sqlite3_column_double(stmt, 0),
                themeMode: try self.string(stmt, 1),
                colorTheme: try self.string(stmt, 2),
                autoCheckUpdates: sqlite3_column_int(stmt, 3) != 0,
                timeFormat: try self.string(stmt, 4),
                themeColorSource: try self.string(stmt, 5),
                themePresetId: self.optionalString(stmt, 6),
                showCpaCurve: sqlite3_column_int(stmt, 7) != 0,
                calibrateE2Curve: sqlite3_column_int(stmt, 8) != 0
            )
        }
        return rows.first ?? .default
    }

    func saveSettings(_ settings: LocalSettings) throws {
        try exec(
            """
            INSERT INTO settings
            (id, bodyWeightKg, themeMode, colorTheme, autoCheckUpdates, timeFormat, themeColorSource, themePresetId, showCpaCurve, calibrateE2Curve)
            VALUES (1, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            ON CONFLICT(id) DO UPDATE SET
              bodyWeightKg=excluded.bodyWeightKg, themeMode=excluded.themeMode, colorTheme=excluded.colorTheme,
              autoCheckUpdates=excluded.autoCheckUpdates, timeFormat=excluded.timeFormat,
              themeColorSource=excluded.themeColorSource, themePresetId=excluded.themePresetId,
              showCpaCurve=excluded.showCpaCurve, calibrateE2Curve=excluded.calibrateE2Curve
            """,
            bind: { stmt in
                sqlite3_bind_double(stmt, 1, settings.bodyWeightKg)
                try self.bindText(stmt, 2, settings.themeMode)
                try self.bindText(stmt, 3, settings.colorTheme)
                sqlite3_bind_int(stmt, 4, settings.autoCheckUpdates ? 1 : 0)
                try self.bindText(stmt, 5, settings.timeFormat)
                try self.bindText(stmt, 6, settings.themeColorSource)
                try self.bindOptionalText(stmt, 7, settings.themePresetId)
                sqlite3_bind_int(stmt, 8, settings.showCpaCurve ? 1 : 0)
                sqlite3_bind_int(stmt, 9, settings.calibrateE2Curve ? 1 : 0)
            }
        )
    }

    /// Snapshot for schema v3 export. Empty labs still emit `labResults: []` so iOS writes v3.
    func snapshotPayload(includeEmptyLabsAsV3: Bool = true) throws -> EvoluneBackupPayload {
        let localPlans = try plans()
        let localSlots = try slots()
        let localEvents = try events()
        let localLabs = try labs()
        let localSettings = try settings()
        let payloadLabs: [BackupLabResult]?
        if includeEmptyLabsAsV3 || !localLabs.isEmpty {
            payloadLabs = localLabs.map {
                BackupLabResult(
                    id: $0.id,
                    measuredAt: BackupTime.canonicalInstant(epochMillis: $0.measuredAtEpochMillis),
                    value: $0.value,
                    unit: $0.unit,
                    revision: $0.revision
                )
            }
        } else {
            payloadLabs = nil
        }
        return EvoluneBackupPayload(
            medicationPlans: localPlans.map { plan in
                BackupMedicationPlan(
                    id: plan.id,
                    name: plan.name,
                    route: plan.route,
                    ester: plan.ester,
                    doseMG: plan.doseMG,
                    scheduleType: plan.scheduleType,
                    daysOfWeek: plan.daysOfWeek.sorted(),
                    intervalDays: plan.intervalDays,
                    isEnabled: plan.isEnabled,
                    extras: plan.extras,
                    createdAt: BackupTime.canonicalInstant(epochMillis: plan.createdAtEpochMillis)
                )
            },
            scheduledDoseSlots: localSlots.map {
                BackupScheduledDoseSlot(id: $0.id, planId: $0.planId, localTime: $0.localTime, position: $0.position)
            },
            doseEvents: localEvents.map { event in
                BackupDoseEvent(
                    id: event.id,
                    route: event.route,
                    occurredAt: BackupTime.canonicalInstant(epochMillis: event.occurredAtEpochMillis),
                    zoneId: event.zoneId,
                    localDate: event.localDate,
                    doseMG: event.doseMG,
                    ester: event.ester,
                    extras: event.extras,
                    slotId: event.slotId,
                    source: event.source,
                    status: event.status,
                    revision: event.revision
                )
            },
            settings: localSettings.toBackupSettings(),
            labResults: payloadLabs
        )
    }

    /// Replace local SoT from a validated backup. Schema v1/v2 (`labResults == nil`) leaves labs untouched.
    func restore(_ payload: EvoluneBackupPayload) throws {
        try exec("BEGIN IMMEDIATE")
        do {
            try exec("DELETE FROM dose_events")
            try exec("DELETE FROM scheduled_dose_slots")
            try exec("DELETE FROM medication_plans")
            let slotsByPlan = Dictionary(grouping: payload.scheduledDoseSlots, by: \.planId)
            for plan in payload.medicationPlans {
                let planSlots = (slotsByPlan[plan.id] ?? []).sorted { $0.position < $1.position }
                guard let createdAt = BackupTime.epochMillis(from: plan.createdAt) else {
                    throw LocalStoreError.invalidData("createdAt")
                }
                try upsertPlan(
                    LocalMedicationPlan(
                        id: plan.id,
                        name: plan.name,
                        route: plan.route,
                        ester: plan.ester,
                        doseMG: plan.doseMG,
                        scheduleType: plan.scheduleType,
                        timeOfDay: planSlots.map(\.localTime),
                        daysOfWeek: plan.daysOfWeek.sorted(),
                        intervalDays: plan.intervalDays,
                        isEnabled: plan.isEnabled,
                        extras: plan.extras,
                        createdAtEpochMillis: createdAt
                    )
                )
            }
            for slot in payload.scheduledDoseSlots {
                try upsertSlot(
                    LocalScheduledDoseSlot(id: slot.id, planId: slot.planId, localTime: slot.localTime, position: slot.position)
                )
            }
            for event in payload.doseEvents {
                guard let occurredAt = BackupTime.epochMillis(from: event.occurredAt) else {
                    throw LocalStoreError.invalidData("occurredAt")
                }
                try upsertEvent(
                    LocalDoseEvent(
                        id: event.id,
                        route: event.route,
                        timeH: SharedPkMapping.epochMillisToTimeH(occurredAt),
                        doseMG: event.doseMG,
                        ester: event.ester,
                        extras: event.extras,
                        occurredAtEpochMillis: occurredAt,
                        zoneId: event.zoneId,
                        localDate: event.localDate,
                        slotId: event.slotId,
                        source: event.source,
                        status: event.status,
                        revision: event.revision
                    )
                )
            }
            if let labs = payload.labResults {
                try exec("DELETE FROM lab_results")
                for lab in labs {
                    guard let measuredAt = BackupTime.epochMillis(from: lab.measuredAt) else {
                        throw LocalStoreError.invalidData("measuredAt")
                    }
                    try upsertLab(
                        LocalLabResult(
                            id: lab.id,
                            measuredAtEpochMillis: measuredAt,
                            value: lab.value,
                            unit: lab.unit,
                            revision: lab.revision
                        )
                    )
                }
            }
            let preserved = try settings()
            try saveSettings(.fromBackup(payload.settings, preservingLocal: preserved))
            try pruneOrphanNotes()
            try exec("COMMIT")
        } catch {
            try? exec("ROLLBACK")
            throw error
        }
    }

    private func open() throws {
        if sqlite3_open(path, &db) != SQLITE_OK {
            throw LocalStoreError.sqlite(lastError())
        }
        try exec("PRAGMA foreign_keys = ON")
    }

    private func migrate() throws {
        try exec(
            """
            CREATE TABLE IF NOT EXISTS dose_events (
              id TEXT NOT NULL PRIMARY KEY,
              route TEXT NOT NULL,
              timeH REAL NOT NULL,
              doseMG REAL NOT NULL,
              ester TEXT NOT NULL,
              extras TEXT NOT NULL,
              occurredAtEpochMillis INTEGER NOT NULL DEFAULT 0,
              zoneId TEXT,
              localDate TEXT,
              slotId TEXT,
              source TEXT NOT NULL DEFAULT 'LEGACY',
              status TEXT NOT NULL DEFAULT 'RECORDED',
              revision INTEGER NOT NULL DEFAULT 1
            )
            """
        )
        try exec(
            """
            CREATE TABLE IF NOT EXISTS medication_plans (
              id TEXT NOT NULL PRIMARY KEY,
              name TEXT NOT NULL,
              route TEXT NOT NULL,
              ester TEXT NOT NULL,
              doseMG REAL NOT NULL,
              scheduleType TEXT NOT NULL,
              timeOfDay TEXT NOT NULL,
              daysOfWeek TEXT NOT NULL,
              intervalDays INTEGER NOT NULL,
              isEnabled INTEGER NOT NULL,
              extras TEXT NOT NULL,
              createdAt INTEGER NOT NULL
            )
            """
        )
        try exec(
            """
            CREATE TABLE IF NOT EXISTS scheduled_dose_slots (
              id TEXT NOT NULL PRIMARY KEY,
              planId TEXT NOT NULL,
              localTime TEXT NOT NULL,
              position INTEGER NOT NULL,
              FOREIGN KEY(planId) REFERENCES medication_plans(id) ON UPDATE NO ACTION ON DELETE CASCADE
            )
            """
        )
        try exec("CREATE INDEX IF NOT EXISTS index_scheduled_dose_slots_planId ON scheduled_dose_slots(planId)")
        try exec("CREATE UNIQUE INDEX IF NOT EXISTS index_scheduled_dose_slots_planId_position ON scheduled_dose_slots(planId, position)")
        try exec(
            """
            CREATE TABLE IF NOT EXISTS lab_results (
              id TEXT NOT NULL PRIMARY KEY,
              measuredAtEpochMillis INTEGER NOT NULL,
              value REAL NOT NULL,
              unit TEXT NOT NULL,
              revision INTEGER NOT NULL
            )
            """
        )
        try exec(
            """
            CREATE TABLE IF NOT EXISTS settings (
              id INTEGER NOT NULL PRIMARY KEY CHECK (id = 1),
              bodyWeightKg REAL NOT NULL,
              themeMode TEXT NOT NULL,
              colorTheme TEXT NOT NULL,
              autoCheckUpdates INTEGER NOT NULL,
              timeFormat TEXT NOT NULL,
              themeColorSource TEXT NOT NULL,
              themePresetId TEXT,
              showCpaCurve INTEGER NOT NULL,
              calibrateE2Curve INTEGER NOT NULL
            )
            """
        )
        try exec(
            """
            CREATE TABLE IF NOT EXISTS local_notes (
              entityKind TEXT NOT NULL,
              entityId TEXT NOT NULL,
              note TEXT NOT NULL,
              PRIMARY KEY (entityKind, entityId)
            )
            """
        )
        if try settingsRowMissing() {
            try saveSettings(.default)
        }
    }

    func note(kind: String, id: String) throws -> String? {
        let rows: [String] = try query(
            "SELECT note FROM local_notes WHERE entityKind = ? AND entityId = ?",
            bind: { stmt in
                try self.bindText(stmt, 1, kind)
                try self.bindText(stmt, 2, id)
            }
        ) { stmt in
            try self.string(stmt, 0)
        }
        return rows.first
    }

    func notes(kind: String) throws -> [String: String] {
        let rows: [(String, String)] = try query(
            "SELECT entityId, note FROM local_notes WHERE entityKind = ?",
            bind: { try self.bindText($0, 1, kind) }
        ) { stmt in
            (try self.string(stmt, 0), try self.string(stmt, 1))
        }
        return Dictionary(uniqueKeysWithValues: rows)
    }

    func setNote(kind: String, id: String, note: String?) throws {
        let trimmed = note?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if trimmed.isEmpty {
            try exec(
                "DELETE FROM local_notes WHERE entityKind = ? AND entityId = ?",
                bind: { stmt in
                    try self.bindText(stmt, 1, kind)
                    try self.bindText(stmt, 2, id)
                }
            )
            return
        }
        try exec(
            """
            INSERT INTO local_notes (entityKind, entityId, note)
            VALUES (?, ?, ?)
            ON CONFLICT(entityKind, entityId) DO UPDATE SET note=excluded.note
            """,
            bind: { stmt in
                try self.bindText(stmt, 1, kind)
                try self.bindText(stmt, 2, id)
                try self.bindText(stmt, 3, trimmed)
            }
        )
    }

    /// Replaces every slot for a plan. Positions are assigned after sorting by local time.
    func replaceSlots(planId: String, localTimes: [String]) throws {
        try exec("BEGIN IMMEDIATE")
        do {
            try exec("DELETE FROM scheduled_dose_slots WHERE planId = ?", bind: { try self.bindText($0, 1, planId) })
            let ordered = localTimes.compactMap { BackupTime.canonicalLocalTime($0) }.sorted()
            for (index, time) in ordered.enumerated() {
                try upsertSlot(
                    LocalScheduledDoseSlot(
                        id: UUID().uuidString.lowercased(),
                        planId: planId,
                        localTime: time,
                        position: index
                    )
                )
            }
            if var plan = try plans().first(where: { $0.id == planId }) {
                plan.timeOfDay = ordered
                try upsertPlan(plan)
            }
            try exec("COMMIT")
        } catch {
            try? exec("ROLLBACK")
            throw error
        }
    }

    func pruneOrphanNotes() throws {
        let eventIds = Set(try events().map(\.id))
        let labIds = Set(try labs().map(\.id))
        for (id, _) in try notes(kind: LocalNoteKind.event) where !eventIds.contains(id) {
            try setNote(kind: LocalNoteKind.event, id: id, note: nil)
        }
        for (id, _) in try notes(kind: LocalNoteKind.lab) where !labIds.contains(id) {
            try setNote(kind: LocalNoteKind.lab, id: id, note: nil)
        }
    }

    private func settingsRowMissing() throws -> Bool {
        let rows: [Int] = try query("SELECT id FROM settings WHERE id = 1") { _ in 1 }
        return rows.isEmpty
    }

    private func exec(_ sql: String, bind: ((OpaquePointer) throws -> Void)? = nil) throws {
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let stmt else {
            throw LocalStoreError.sqlite(lastError())
        }
        defer { sqlite3_finalize(stmt) }
        if let bind { try bind(stmt) }
        let step = sqlite3_step(stmt)
        if step != SQLITE_DONE && step != SQLITE_ROW {
            throw LocalStoreError.sqlite(lastError())
        }
    }

    /// Android `RoomMedicationPlanRepository.save` rewrites slots through
    /// `chronologicallyOrdered()`: sort by localTime then position, then assign 0..<n.
    private func renumberSlots(planId: String) throws {
        let remaining: [LocalScheduledDoseSlot] = try query(
            "SELECT id, planId, localTime, position FROM scheduled_dose_slots WHERE planId = ?",
            bind: { try self.bindText($0, 1, planId) }
        ) { stmt in
            LocalScheduledDoseSlot(
                id: try self.string(stmt, 0),
                planId: try self.string(stmt, 1),
                localTime: try self.string(stmt, 2),
                position: Int(sqlite3_column_int(stmt, 3))
            )
        }
        let ordered = remaining.sorted {
            if $0.localTime != $1.localTime { return $0.localTime < $1.localTime }
            return $0.position < $1.position
        }
        for (index, slot) in ordered.enumerated() {
            try exec(
                "UPDATE scheduled_dose_slots SET position = ? WHERE id = ?",
                bind: { stmt in
                    sqlite3_bind_int(stmt, 1, Int32(-(index + 1)))
                    try self.bindText(stmt, 2, slot.id)
                }
            )
        }
        for (index, slot) in ordered.enumerated() {
            try exec(
                "UPDATE scheduled_dose_slots SET position = ? WHERE id = ?",
                bind: { stmt in
                    sqlite3_bind_int(stmt, 1, Int32(index))
                    try self.bindText(stmt, 2, slot.id)
                }
            )
        }
        if var plan = try plans().first(where: { $0.id == planId }) {
            plan.timeOfDay = ordered.map(\.localTime)
            try upsertPlan(plan)
        }
    }

    private func query<T>(
        _ sql: String,
        bind: ((OpaquePointer) throws -> Void)? = nil,
        map: (OpaquePointer) throws -> T
    ) throws -> [T] {
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let stmt else {
            throw LocalStoreError.sqlite(lastError())
        }
        defer { sqlite3_finalize(stmt) }
        if let bind { try bind(stmt) }
        var rows: [T] = []
        while sqlite3_step(stmt) == SQLITE_ROW {
            rows.append(try map(stmt))
        }
        return rows
    }

    private func bindText(_ stmt: OpaquePointer, _ index: Int32, _ value: String) throws {
        let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        if sqlite3_bind_text(stmt, index, value, -1, transient) != SQLITE_OK {
            throw LocalStoreError.sqlite(lastError())
        }
    }

    private func bindOptionalText(_ stmt: OpaquePointer, _ index: Int32, _ value: String?) throws {
        if let value {
            try bindText(stmt, index, value)
        } else if sqlite3_bind_null(stmt, index) != SQLITE_OK {
            throw LocalStoreError.sqlite(lastError())
        }
    }

    private func string(_ stmt: OpaquePointer, _ index: Int32) throws -> String {
        guard let cString = sqlite3_column_text(stmt, index) else {
            throw LocalStoreError.invalidData("null column \(index)")
        }
        return String(cString: cString)
    }

    private func optionalString(_ stmt: OpaquePointer, _ index: Int32) -> String? {
        guard sqlite3_column_type(stmt, index) != SQLITE_NULL, let cString = sqlite3_column_text(stmt, index) else {
            return nil
        }
        return String(cString: cString)
    }

    private func encodeJson<T: Encodable>(_ value: T) throws -> String {
        let data = try JSONEncoder().encode(value)
        guard let text = String(data: data, encoding: .utf8) else {
            throw LocalStoreError.invalidData("json")
        }
        return text
    }

    private func decodeJson<T: Decodable>(_ text: String) throws -> T {
        guard let data = text.data(using: .utf8) else { throw LocalStoreError.invalidData("json") }
        return try JSONDecoder().decode(T.self, from: data)
    }

    private func lastError() -> String {
        String(cString: sqlite3_errmsg(db))
    }
}
