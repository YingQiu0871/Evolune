import Foundation

final class EvoluneBackupCodec {
    private let randomSource: BackupRandomSource

    init(randomSource: BackupRandomSource = SecureBackupRandomSource()) {
        self.randomSource = randomSource
    }

    func validate(_ payload: EvoluneBackupPayload) -> BackupValidationResult {
        var planIds = Set<String>()
        for (index, plan) in payload.medicationPlans.enumerated() {
            if let error = validateUuid(plan.id, field: "medicationPlans[\(index)].id") {
                return .invalid(error)
            }
            if !planIds.insert(plan.id).inserted {
                return invalid("medicationPlans[\(index)].id")
            }
            if !EvoluneBackupFormat.supportedRoutes.contains(plan.route) {
                return invalid("medicationPlans[\(index)].route")
            }
            if !EvoluneBackupFormat.supportedEsters.contains(plan.ester) {
                return invalid("medicationPlans[\(index)].ester")
            }
            if !plan.doseMG.isFinite || plan.doseMG <= 0 {
                return invalid("medicationPlans[\(index)].doseMG")
            }
            if !EvoluneBackupFormat.supportedScheduleTypes.contains(plan.scheduleType) {
                return invalid("medicationPlans[\(index)].scheduleType")
            }
            if !isCanonicalDaysOfWeek(plan.daysOfWeek) {
                return invalid("medicationPlans[\(index)].daysOfWeek")
            }
            if plan.scheduleType == "WEEKLY" && plan.daysOfWeek.isEmpty {
                return invalid("medicationPlans[\(index)].daysOfWeek")
            }
            if plan.intervalDays < 1 {
                return invalid("medicationPlans[\(index)].intervalDays")
            }
            if !validateFiniteExtras(plan.extras) {
                return invalid("medicationPlans[\(index)].extras")
            }
            if !BackupTime.isPersistableInstant(plan.createdAt) {
                return invalid("medicationPlans[\(index)].createdAt")
            }
        }

        var slotIds = Set<String>()
        var positionsByPlan: [String: [Int]] = [:]
        for (index, slot) in payload.scheduledDoseSlots.enumerated() {
            if let error = validateUuid(slot.id, field: "scheduledDoseSlots[\(index)].id") {
                return .invalid(error)
            }
            if !slotIds.insert(slot.id).inserted {
                return invalid("scheduledDoseSlots[\(index)].id")
            }
            if let error = validateUuid(slot.planId, field: "scheduledDoseSlots[\(index)].planId") {
                return .invalid(error)
            }
            if !planIds.contains(slot.planId) {
                return invalid("scheduledDoseSlots[\(index)].planId")
            }
            if !BackupTime.isCanonicalLocalTime(slot.localTime) {
                return invalid("scheduledDoseSlots[\(index)].localTime")
            }
            if slot.position < 0 {
                return invalid("scheduledDoseSlots[\(index)].position")
            }
            positionsByPlan[slot.planId, default: []].append(slot.position)
        }
        for positions in positionsByPlan.values {
            if positions.sorted() != Array(0..<positions.count) {
                return invalid("scheduledDoseSlots.position")
            }
        }

        var eventIds = Set<String>()
        for (index, event) in payload.doseEvents.enumerated() {
            if let error = validateUuid(event.id, field: "doseEvents[\(index)].id") {
                return .invalid(error)
            }
            if !eventIds.insert(event.id).inserted {
                return invalid("doseEvents[\(index)].id")
            }
            if !EvoluneBackupFormat.supportedRoutes.contains(event.route) {
                return invalid("doseEvents[\(index)].route")
            }
            if !BackupTime.isPersistableInstant(event.occurredAt) {
                return invalid("doseEvents[\(index)].occurredAt")
            }
            if let zoneId = event.zoneId, !BackupTime.isValidZoneId(zoneId) {
                return invalid("doseEvents[\(index)].zoneId")
            }
            if let localDate = event.localDate, !BackupTime.isValidLocalDate(localDate) {
                return invalid("doseEvents[\(index)].localDate")
            }
            if !event.doseMG.isFinite || event.doseMG < 0 {
                return invalid("doseEvents[\(index)].doseMG")
            }
            if !EvoluneBackupFormat.supportedEsters.contains(event.ester) {
                return invalid("doseEvents[\(index)].ester")
            }
            if !validateFiniteExtras(event.extras) {
                return invalid("doseEvents[\(index)].extras")
            }
            if let slotId = event.slotId, let error = validateUuid(slotId, field: "doseEvents[\(index)].slotId") {
                return .invalid(error)
            }
            if !EvoluneBackupFormat.supportedEventSources.contains(event.source) {
                return invalid("doseEvents[\(index)].source")
            }
            if !EvoluneBackupFormat.supportedEventStatuses.contains(event.status) {
                return invalid("doseEvents[\(index)].status")
            }
            if event.revision < 1 {
                return invalid("doseEvents[\(index)].revision")
            }
        }

        for (index, lab) in (payload.labResults ?? []).enumerated() {
            if let error = validateUuid(lab.id, field: "labResults[\(index)].id") {
                return .invalid(error)
            }
            if !BackupTime.isPersistableInstant(lab.measuredAt) {
                return invalid("labResults[\(index)].measuredAt")
            }
            if !lab.value.isFinite || lab.value <= 0 {
                return invalid("labResults[\(index)].value")
            }
            if !EvoluneBackupFormat.supportedLabUnits.contains(lab.unit) {
                return invalid("labResults[\(index)].unit")
            }
            if lab.revision < 1 {
                return invalid("labResults[\(index)].revision")
            }
        }
        var labIds = Set<String>()
        for (index, lab) in (payload.labResults ?? []).enumerated() {
            if !labIds.insert(lab.id).inserted {
                return invalid("labResults[\(index)].id")
            }
        }

        let settings = payload.settings
        if !settings.bodyWeightKg.isFinite ||
            settings.bodyWeightKg <= 0 ||
            settings.bodyWeightKg > EvoluneBackupFormat.maxBodyWeightKg {
            return invalid("settings.bodyWeightKg")
        }
        if !EvoluneBackupFormat.supportedThemeModes.contains(settings.themeMode) {
            return invalid("settings.themeMode")
        }
        if !EvoluneBackupFormat.supportedColorThemes.contains(settings.colorTheme) {
            return invalid("settings.colorTheme")
        }
        if !EvoluneBackupFormat.supportedTimeFormats.contains(settings.timeFormat) {
            return invalid("settings.timeFormat")
        }
        switch settings.themeColorSource {
        case nil:
            if settings.themePresetId != nil { return invalid("settings.themePresetId") }
        case "DYNAMIC":
            if settings.themePresetId != nil { return invalid("settings.themePresetId") }
        case "PRESET":
            if settings.themePresetId == nil ||
                !EvoluneBackupFormat.supportedThemePresetIds.contains(settings.themePresetId!) {
                return invalid("settings.themePresetId")
            }
        default:
            return invalid("settings.themeColorSource")
        }

        return .valid(payload)
    }

    func encode(
        payload: EvoluneBackupPayload,
        passphrase: String,
        metadata: BackupProducerMetadata,
        kdfIterations: Int = EvoluneBackupFormat.defaultKdfIterations
    ) -> BackupEncodeResult {
        var canonicalPayload = payload
        canonicalPayload.settings = payload.settings.withCanonicalThemeState()
        let validated: EvoluneBackupPayload
        switch validate(canonicalPayload) {
        case .valid(let value): validated = value
        case .invalid(let error): return .failure(error)
        }
        if let error = validateSecret(passphrase) { return .failure(error) }
        if let error = validateMetadata(metadata) { return .failure(error) }
        if let error = validateKdfParameters(kdfIterations, EvoluneBackupFormat.derivedKeyLengthBits) {
            return .failure(error)
        }

        let salt: Data
        let nonce: Data
        do {
            salt = try randomSource.nextBytes(EvoluneBackupFormat.saltBytes)
            nonce = try randomSource.nextBytes(EvoluneBackupFormat.nonceBytes)
        } catch {
            return .failure(BackupCodecError(.cryptoFailure))
        }
        if salt.count != EvoluneBackupFormat.saltBytes || nonce.count != EvoluneBackupFormat.nonceBytes {
            return .failure(BackupCodecError(.cryptoFailure))
        }

        var header = EvoluneBackupEnvelope(
            magic: EvoluneBackupFormat.magic,
            envelopeFormatVersion: EvoluneBackupFormat.envelopeFormatVersion,
            payloadSchemaVersion: EvoluneBackupFormat.payloadSchemaVersion(for: validated),
            createdAt: metadata.createdAt,
            producerAppVersionName: metadata.producerAppVersionName,
            producerAppVersionCode: metadata.producerAppVersionCode,
            encryptionAlgorithm: EvoluneBackupFormat.encryptionAlgorithm,
            kdfAlgorithm: EvoluneBackupFormat.kdfAlgorithm,
            kdfIterations: kdfIterations,
            derivedKeyLengthBits: EvoluneBackupFormat.derivedKeyLengthBits,
            saltBase64: salt.base64EncodedString(),
            nonceBase64: nonce.base64EncodedString(),
            ciphertextBase64: ""
        )
        let plaintext = canonicalPayloadBytes(validated)
        do {
            let key = try EvoluneBackupCrypto.deriveKey(
                passphrase: passphrase,
                salt: salt,
                iterations: kdfIterations
            )
            let ciphertext = try EvoluneBackupCrypto.seal(
                plaintext: plaintext,
                key: key,
                nonce: nonce,
                aad: canonicalAuthenticatedHeaderBytes(header)
            )
            header.ciphertextBase64 = ciphertext.base64EncodedString()
            return .success(canonicalEnvelopeBytes(header))
        } catch {
            return .failure(BackupCodecError(.cryptoFailure))
        }
    }

    func decodeAndValidate(bytes: Data, passphrase: String) -> BackupDecodeResult {
        if bytes.isEmpty {
            return .failure(BackupCodecError(.malformedEnvelope))
        }
        guard let jsonText = String(data: bytes, encoding: .utf8) else {
            return .failure(BackupCodecError(.malformedEnvelope))
        }
        if JsonObjectKeyScanner.hasDuplicateKeys(jsonText) {
            return .failure(BackupCodecError(.malformedEnvelope))
        }
        guard let rootObject = parseJsonObject(jsonText) else {
            return .failure(BackupCodecError(.malformedEnvelope))
        }
        if rootObject.string("magic") != EvoluneBackupFormat.magic {
            return .failure(BackupCodecError(.notEvoluneBackup))
        }
        let envelope: EvoluneBackupEnvelope
        do {
            envelope = try parseEnvelope(rootObject)
        } catch let error as EnvelopeFormatError {
            return .failure(BackupCodecError(.malformedEnvelope, field: error.field))
        } catch {
            return .failure(BackupCodecError(.malformedEnvelope))
        }
        if envelope.envelopeFormatVersion != EvoluneBackupFormat.envelopeFormatVersion {
            return .failure(BackupCodecError(.unsupportedEnvelopeVersion))
        }
        if !EvoluneBackupFormat.supportedPayloadSchemaVersions.contains(envelope.payloadSchemaVersion) {
            return .failure(BackupCodecError(.unsupportedPayloadVersion))
        }
        if envelope.encryptionAlgorithm != EvoluneBackupFormat.encryptionAlgorithm ||
            envelope.kdfAlgorithm != EvoluneBackupFormat.kdfAlgorithm {
            return .failure(BackupCodecError(.unsupportedCrypto))
        }
        if let error = validateKdfParameters(envelope.kdfIterations, envelope.derivedKeyLengthBits) {
            return .failure(error)
        }
        if envelope.ciphertextBase64.isEmpty {
            return .failure(BackupCodecError(.malformedEnvelope, field: "ciphertext"))
        }
        if let error = validateSecret(passphrase) { return .failure(error) }

        guard let salt = decodeBase64(envelope.saltBase64) else {
            return .failure(BackupCodecError(.malformedEnvelope, field: "salt"))
        }
        if salt.count != EvoluneBackupFormat.saltBytes {
            return .failure(BackupCodecError(.invalidKdfParameters, field: "salt"))
        }
        guard let nonce = decodeBase64(envelope.nonceBase64) else {
            return .failure(BackupCodecError(.malformedEnvelope, field: "nonce"))
        }
        if nonce.count != EvoluneBackupFormat.nonceBytes {
            return .failure(BackupCodecError(.malformedEnvelope, field: "nonce"))
        }
        guard let ciphertext = decodeBase64(envelope.ciphertextBase64) else {
            return .failure(BackupCodecError(.malformedEnvelope, field: "ciphertext"))
        }
        if ciphertext.count <= EvoluneBackupFormat.gcmTagBytes {
            return .failure(BackupCodecError(.malformedEnvelope, field: "ciphertext"))
        }

        let plaintext: Data
        do {
            let key = try EvoluneBackupCrypto.deriveKey(
                passphrase: passphrase,
                salt: salt,
                iterations: envelope.kdfIterations
            )
            plaintext = try EvoluneBackupCrypto.open(
                ciphertextAndTag: ciphertext,
                key: key,
                nonce: nonce,
                aad: canonicalAuthenticatedHeaderBytes(envelope)
            )
        } catch let error as BackupCodecError {
            return .failure(error)
        } catch {
            return .failure(BackupCodecError(.cryptoFailure))
        }

        guard let payloadText = String(data: plaintext, encoding: .utf8) else {
            return .failure(BackupCodecError(.malformedPayload))
        }
        if JsonObjectKeyScanner.hasDuplicateKeys(payloadText) {
            return .failure(BackupCodecError(.malformedPayload))
        }
        let payload: EvoluneBackupPayload
        do {
            payload = try parsePayload(payloadText, envelopeSchemaVersion: envelope.payloadSchemaVersion)
        } catch is UnsupportedPayloadVersionError {
            return .failure(BackupCodecError(.unsupportedPayloadVersion))
        } catch is InvalidSettingsPayloadError {
            return .failure(BackupCodecError(.invalidPayload, field: "settings"))
        } catch let error as PayloadFormatError {
            return .failure(BackupCodecError(.malformedPayload, field: error.field))
        } catch {
            return .failure(BackupCodecError(.malformedPayload))
        }
        switch validate(payload) {
        case .valid(let validated):
            return .success(
                EvoluneBackupDecodeSuccess(
                    payload: validated,
                    metadata: BackupProducerMetadata(
                        createdAt: envelope.createdAt,
                        producerAppVersionName: envelope.producerAppVersionName,
                        producerAppVersionCode: envelope.producerAppVersionCode
                    )
                )
            )
        case .invalid(let error):
            return .failure(BackupCodecError(.invalidPayload, field: error.field))
        }
    }

    /// Typed Slice 3 entry point.
    func decrypt(bytes: Data, passphrase: String) throws -> EvoluneBackupDecodeSuccess {
        switch decodeAndValidate(bytes: bytes, passphrase: passphrase) {
        case .success(let value): return value
        case .failure(let error): throw EvoluneBackupError.from(error)
        }
    }

    func encrypt(
        payload: EvoluneBackupPayload,
        passphrase: String,
        metadata: BackupProducerMetadata,
        kdfIterations: Int = EvoluneBackupFormat.defaultKdfIterations
    ) throws -> Data {
        switch encode(payload: payload, passphrase: passphrase, metadata: metadata, kdfIterations: kdfIterations) {
        case .success(let data): return data
        case .failure(let error): throw EvoluneBackupError.from(error)
        }
    }

    private func parseEnvelope(_ root: JsonObject) throws -> EvoluneBackupEnvelope {
        if Set(root.keys) != EvoluneBackupFormat.envelopeFields {
            throw EnvelopeFormatError(field: nil)
        }
        return EvoluneBackupEnvelope(
            magic: try root.requiredString("magic"),
            envelopeFormatVersion: try root.requiredInt("envelopeFormatVersion"),
            payloadSchemaVersion: try root.requiredInt("payloadSchemaVersion"),
            createdAt: try root.requiredString("createdAt"),
            producerAppVersionName: try root.requiredString("producerAppVersionName"),
            producerAppVersionCode: try root.requiredInt("producerAppVersionCode"),
            encryptionAlgorithm: try root.requiredString("encryptionAlgorithm"),
            kdfAlgorithm: try root.requiredString("kdfAlgorithm"),
            kdfIterations: try root.requiredInt("kdfIterations"),
            derivedKeyLengthBits: try root.requiredInt("derivedKeyLengthBits"),
            saltBase64: try root.requiredString("salt"),
            nonceBase64: try root.requiredString("nonce"),
            ciphertextBase64: try root.requiredString("ciphertext")
        )
    }

    private func parsePayload(_ text: String, envelopeSchemaVersion: Int) throws -> EvoluneBackupPayload {
        guard let root = parseJsonObject(text) else { throw PayloadFormatError(field: nil) }
        let keys = Set(root.keys)
        if keys != EvoluneBackupFormat.payloadFieldsV2 && keys != EvoluneBackupFormat.payloadFieldsV3 {
            throw PayloadFormatError(field: nil)
        }
        let payloadVersion = try root.requiredPayloadInt("payloadSchemaVersion")
        if !EvoluneBackupFormat.supportedPayloadSchemaVersions.contains(payloadVersion) ||
            payloadVersion != envelopeSchemaVersion {
            throw UnsupportedPayloadVersionError()
        }
        let hasLabResults = payloadVersion == EvoluneBackupFormat.payloadSchemaVersionLabResults
        if hasLabResults != (keys == EvoluneBackupFormat.payloadFieldsV3) {
            throw PayloadFormatError(field: nil)
        }
        let plans = try root.requiredArray("medicationPlans").enumerated().map { try parsePlan($0.element, index: $0.offset) }
        let slots = try root.requiredArray("scheduledDoseSlots").enumerated().map { try parseSlot($0.element, index: $0.offset) }
        let events = try root.requiredArray("doseEvents").enumerated().map { try parseEvent($0.element, index: $0.offset) }
        let settings = try parseSettings(root.requiredObject("settings"), schemaVersion: payloadVersion)
        let labResults: [BackupLabResult]?
        if hasLabResults {
            labResults = try root.requiredArray("labResults").enumerated().map { try parseLabResult($0.element, index: $0.offset) }
        } else {
            labResults = nil
        }
        return EvoluneBackupPayload(
            medicationPlans: plans,
            scheduledDoseSlots: slots,
            doseEvents: events,
            settings: settings,
            labResults: labResults
        )
    }

    private func parseLabResult(_ element: Any, index: Int) throws -> BackupLabResult {
        guard let object = JsonObject(element) else { throw PayloadFormatError(field: "labResults[\(index)]") }
        try requireExactPayloadFields(object, field: "labResults[\(index)]")
        return BackupLabResult(
            id: try object.requiredPayloadString("id"),
            measuredAt: try object.requiredPayloadString("measuredAt"),
            value: try object.requiredPayloadDouble("value"),
            unit: try object.requiredPayloadString("unit"),
            revision: try object.requiredPayloadLong("revision")
        )
    }

    private func parsePlan(_ element: Any, index: Int) throws -> BackupMedicationPlan {
        guard let object = JsonObject(element) else { throw PayloadFormatError(field: "medicationPlans[\(index)]") }
        try requireExactPayloadFields(object, field: "medicationPlans[\(index)]")
        let days = try object.requiredPayloadArray("daysOfWeek").enumerated().map { dayIndex, day -> Int in
            guard let number = jsonInt(day) else {
                throw PayloadFormatError(field: "medicationPlans[\(index)].daysOfWeek[\(dayIndex)]")
            }
            return number
        }
        return BackupMedicationPlan(
            id: try object.requiredPayloadString("id"),
            name: try object.requiredPayloadString("name"),
            route: try object.requiredPayloadString("route"),
            ester: try object.requiredPayloadString("ester"),
            doseMG: try object.requiredPayloadDouble("doseMG"),
            scheduleType: try object.requiredPayloadString("scheduleType"),
            daysOfWeek: days,
            intervalDays: try object.requiredPayloadInt("intervalDays"),
            isEnabled: try object.requiredPayloadBoolean("isEnabled"),
            extras: try parseExtras(object.requiredPayloadObject("extras"), field: "medicationPlans[\(index)].extras"),
            createdAt: try object.requiredPayloadString("createdAt")
        )
    }

    private func parseSlot(_ element: Any, index: Int) throws -> BackupScheduledDoseSlot {
        guard let object = JsonObject(element) else { throw PayloadFormatError(field: "scheduledDoseSlots[\(index)]") }
        try requireExactPayloadFields(object, field: "scheduledDoseSlots[\(index)]")
        return BackupScheduledDoseSlot(
            id: try object.requiredPayloadString("id"),
            planId: try object.requiredPayloadString("planId"),
            localTime: try object.requiredPayloadString("localTime"),
            position: try object.requiredPayloadInt("position")
        )
    }

    private func parseEvent(_ element: Any, index: Int) throws -> BackupDoseEvent {
        guard let object = JsonObject(element) else { throw PayloadFormatError(field: "doseEvents[\(index)]") }
        try requireExactPayloadFields(object, field: "doseEvents[\(index)]")
        return BackupDoseEvent(
            id: try object.requiredPayloadString("id"),
            route: try object.requiredPayloadString("route"),
            occurredAt: try object.requiredPayloadString("occurredAt"),
            zoneId: try object.requiredPayloadNullableString("zoneId"),
            localDate: try object.requiredPayloadNullableString("localDate"),
            doseMG: try object.requiredPayloadDouble("doseMG"),
            ester: try object.requiredPayloadString("ester"),
            extras: try parseExtras(object.requiredPayloadObject("extras"), field: "doseEvents[\(index)].extras"),
            slotId: try object.requiredPayloadNullableString("slotId"),
            source: try object.requiredPayloadString("source"),
            status: try object.requiredPayloadString("status"),
            revision: try object.requiredPayloadLong("revision")
        )
    }

    private func parseSettings(_ object: JsonObject, schemaVersion: Int) throws -> BackupSettings {
        if schemaVersion == EvoluneBackupFormat.payloadSchemaVersionLegacy {
            try requireExactPayloadFields(object, field: "settings")
            return BackupSettings(
                bodyWeightKg: try object.requiredPayloadDouble("bodyWeightKg"),
                themeMode: try object.requiredPayloadString("themeMode"),
                colorTheme: try object.requiredPayloadString("colorTheme"),
                autoCheckUpdates: try object.requiredPayloadBoolean("autoCheckUpdates"),
                timeFormat: try object.requiredPayloadString("timeFormat"),
                themeColorSource: nil,
                themePresetId: nil
            )
        }
        if Set(object.keys) != EvoluneBackupFormat.settingsFieldsV2 {
            throw InvalidSettingsPayloadError()
        }
        return BackupSettings(
            bodyWeightKg: try object.requiredPayloadDouble("bodyWeightKg"),
            themeMode: try object.requiredPayloadString("themeMode"),
            colorTheme: try object.requiredPayloadString("colorTheme"),
            autoCheckUpdates: try object.requiredPayloadBoolean("autoCheckUpdates"),
            timeFormat: try object.requiredPayloadString("timeFormat"),
            themeColorSource: try object.requiredPayloadString("themeColorSource"),
            themePresetId: try object.requiredPayloadNullableString("themePresetId")
        )
    }

    private func parseExtras(_ object: JsonObject, field: String) throws -> [String: Double] {
        var extras: [String: Double] = [:]
        for key in object.keys {
            guard let value = jsonDouble(object.raw[key] as Any) else {
                throw PayloadFormatError(field: "\(field).\(key)")
            }
            extras[key] = value
        }
        return extras
    }

    private func canonicalPayloadBytes(_ payload: EvoluneBackupPayload) -> Data {
        var fields: [(String, JsonValue)] = [
            ("payloadSchemaVersion", .int(EvoluneBackupFormat.payloadSchemaVersion(for: payload))),
            ("medicationPlans", .array(payload.medicationPlans.sorted { $0.id < $1.id }.map(planJson))),
            ("scheduledDoseSlots", .array(
                payload.scheduledDoseSlots.sorted {
                    if $0.planId != $1.planId { return $0.planId < $1.planId }
                    if $0.position != $1.position { return $0.position < $1.position }
                    return $0.id < $1.id
                }.map(slotJson)
            )),
            ("doseEvents", .array(
                payload.doseEvents.sorted {
                    let left = BackupTime.canonicalInstant($0.occurredAt) ?? $0.occurredAt
                    let right = BackupTime.canonicalInstant($1.occurredAt) ?? $1.occurredAt
                    if left != right { return left < right }
                    return $0.id < $1.id
                }.map(eventJson)
            )),
            ("settings", settingsJson(payload.settings))
        ]
        if let labResults = payload.labResults {
            fields.append(("labResults", .array(
                labResults.sorted {
                    let left = BackupTime.canonicalInstant($0.measuredAt) ?? $0.measuredAt
                    let right = BackupTime.canonicalInstant($1.measuredAt) ?? $1.measuredAt
                    if left != right { return left < right }
                    return $0.id < $1.id
                }.map(labJson)
            )))
        }
        return CanonicalJson.encode(.object(fields))
    }

    private func planJson(_ plan: BackupMedicationPlan) -> JsonValue {
        .object([
            ("id", .string(plan.id)),
            ("name", .string(plan.name)),
            ("route", .string(plan.route)),
            ("ester", .string(plan.ester)),
            ("doseMG", .double(plan.doseMG)),
            ("scheduleType", .string(plan.scheduleType)),
            ("daysOfWeek", .array(plan.daysOfWeek.sorted().map { .int($0) })),
            ("intervalDays", .int(plan.intervalDays)),
            ("isEnabled", .bool(plan.isEnabled)),
            ("extras", extrasJson(plan.extras)),
            ("createdAt", .string(BackupTime.canonicalInstant(plan.createdAt) ?? plan.createdAt))
        ])
    }

    private func slotJson(_ slot: BackupScheduledDoseSlot) -> JsonValue {
        .object([
            ("id", .string(slot.id)),
            ("planId", .string(slot.planId)),
            ("localTime", .string(BackupTime.canonicalLocalTime(slot.localTime) ?? slot.localTime)),
            ("position", .int(slot.position))
        ])
    }

    private func eventJson(_ event: BackupDoseEvent) -> JsonValue {
        .object([
            ("id", .string(event.id)),
            ("route", .string(event.route)),
            ("occurredAt", .string(BackupTime.canonicalInstant(event.occurredAt) ?? event.occurredAt)),
            ("zoneId", event.zoneId.map(JsonValue.string) ?? .null),
            ("localDate", event.localDate.map(JsonValue.string) ?? .null),
            ("doseMG", .double(event.doseMG)),
            ("ester", .string(event.ester)),
            ("extras", extrasJson(event.extras)),
            ("slotId", event.slotId.map(JsonValue.string) ?? .null),
            ("source", .string(event.source)),
            ("status", .string(event.status)),
            ("revision", .int64(event.revision))
        ])
    }

    private func labJson(_ lab: BackupLabResult) -> JsonValue {
        .object([
            ("id", .string(lab.id)),
            ("measuredAt", .string(BackupTime.canonicalInstant(lab.measuredAt) ?? lab.measuredAt)),
            ("value", .double(lab.value)),
            ("unit", .string(lab.unit)),
            ("revision", .int64(lab.revision))
        ])
    }

    private func settingsJson(_ settings: BackupSettings) -> JsonValue {
        .object([
            ("bodyWeightKg", .double(settings.bodyWeightKg)),
            ("themeMode", .string(settings.themeMode)),
            ("colorTheme", .string(settings.colorTheme)),
            ("autoCheckUpdates", .bool(settings.autoCheckUpdates)),
            ("timeFormat", .string(settings.timeFormat)),
            ("themeColorSource", settings.themeColorSource.map(JsonValue.string) ?? .null),
            ("themePresetId", settings.themePresetId.map(JsonValue.string) ?? .null)
        ])
    }

    private func extrasJson(_ extras: [String: Double]) -> JsonValue {
        .object(extras.keys.sorted().map { ($0, .double(extras[$0]!)) })
    }

    private func canonicalEnvelopeBytes(_ envelope: EvoluneBackupEnvelope) -> Data {
        CanonicalJson.encode(envelopeJson(envelope, includeCiphertext: true))
    }

    private func canonicalAuthenticatedHeaderBytes(_ envelope: EvoluneBackupEnvelope) -> Data {
        CanonicalJson.encode(envelopeJson(envelope, includeCiphertext: false))
    }

    private func envelopeJson(_ envelope: EvoluneBackupEnvelope, includeCiphertext: Bool) -> JsonValue {
        var fields: [(String, JsonValue)] = [
            ("magic", .string(envelope.magic)),
            ("envelopeFormatVersion", .int(envelope.envelopeFormatVersion)),
            ("payloadSchemaVersion", .int(envelope.payloadSchemaVersion)),
            ("createdAt", .string(envelope.createdAt)),
            ("producerAppVersionName", .string(envelope.producerAppVersionName)),
            ("producerAppVersionCode", .int(envelope.producerAppVersionCode)),
            ("encryptionAlgorithm", .string(envelope.encryptionAlgorithm)),
            ("kdfAlgorithm", .string(envelope.kdfAlgorithm)),
            ("kdfIterations", .int(envelope.kdfIterations)),
            ("derivedKeyLengthBits", .int(envelope.derivedKeyLengthBits)),
            ("salt", .string(envelope.saltBase64)),
            ("nonce", .string(envelope.nonceBase64))
        ]
        if includeCiphertext {
            fields.append(("ciphertext", .string(envelope.ciphertextBase64)))
        }
        return .object(fields)
    }

    private func validateSecret(_ passphrase: String) -> BackupCodecError? {
        passphrase.isEmpty ? BackupCodecError(.invalidSecret) : nil
    }

    private func validateMetadata(_ metadata: BackupProducerMetadata) -> BackupCodecError? {
        if !BackupTime.isPersistableInstant(metadata.createdAt) {
            return BackupCodecError(.malformedEnvelope, field: "createdAt")
        }
        if metadata.producerAppVersionName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
            metadata.producerAppVersionCode < 0 {
            return BackupCodecError(.malformedEnvelope, field: "producerAppVersion")
        }
        return nil
    }

    private func validateKdfParameters(_ iterations: Int, _ keyLengthBits: Int) -> BackupCodecError? {
        if iterations < EvoluneBackupFormat.minKdfIterations || iterations > EvoluneBackupFormat.maxKdfIterations {
            return BackupCodecError(.invalidKdfParameters, field: "kdfIterations")
        }
        if keyLengthBits != EvoluneBackupFormat.derivedKeyLengthBits {
            return BackupCodecError(.invalidKdfParameters, field: "derivedKeyLengthBits")
        }
        return nil
    }

    private func validateUuid(_ value: String, field: String) -> BackupCodecError? {
        BackupTime.isCanonicalUuid(value) ? nil : BackupCodecError(.invalidPayload, field: field)
    }

    private func validateFiniteExtras(_ values: [String: Double]) -> Bool {
        values.keys.allSatisfy { EvoluneBackupFormat.supportedExtraKeys.contains($0) } &&
            values.values.allSatisfy(\.isFinite)
    }

    private func isCanonicalDaysOfWeek(_ days: [Int]) -> Bool {
        days == Array(Set(days)).sorted() && days.allSatisfy { (1...7).contains($0) }
    }

    private func invalid(_ field: String) -> BackupValidationResult {
        .invalid(BackupCodecError(.invalidPayload, field: field))
    }

    private func decodeBase64(_ value: String) -> Data? {
        Data(base64Encoded: value)
    }

    private func parseJsonObject(_ text: String) -> JsonObject? {
        guard let data = text.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data, options: []),
              let dictionary = object as? [String: Any]
        else { return nil }
        return JsonObject(dictionary)
    }

    private func requireExactPayloadFields(_ object: JsonObject, field: String) throws {
        let expected: Set<String>
        if field == "settings" {
            expected = EvoluneBackupFormat.settingsFieldsV1
        } else if field.hasPrefix("medicationPlans[") {
            expected = EvoluneBackupFormat.planFields
        } else if field.hasPrefix("scheduledDoseSlots[") {
            expected = EvoluneBackupFormat.slotFields
        } else if field.hasPrefix("doseEvents[") {
            expected = EvoluneBackupFormat.eventFields
        } else if field.hasPrefix("labResults[") {
            expected = EvoluneBackupFormat.labResultFields
        } else {
            expected = EvoluneBackupFormat.payloadFieldsV2
        }
        if Set(object.keys) != expected {
            throw PayloadFormatError(field: field)
        }
    }
}

private struct EnvelopeFormatError: Error { var field: String? }
private struct PayloadFormatError: Error { var field: String? }
private struct InvalidSettingsPayloadError: Error {}
private struct UnsupportedPayloadVersionError: Error {}

private struct JsonObject {
    let raw: [String: Any]
    var keys: [String] { Array(raw.keys) }

    init(_ raw: [String: Any]) { self.raw = raw }
    init?(_ value: Any) {
        guard let dictionary = value as? [String: Any] else { return nil }
        raw = dictionary
    }

    func string(_ field: String) -> String? { raw[field] as? String }

    func requiredString(_ field: String) throws -> String {
        guard let value = raw[field] as? String else { throw EnvelopeFormatError(field: field) }
        return value
    }

    func requiredInt(_ field: String) throws -> Int {
        guard let value = jsonInt(raw[field] as Any) else { throw EnvelopeFormatError(field: field) }
        return value
    }

    func requiredPayloadString(_ field: String) throws -> String {
        guard let value = raw[field] as? String else { throw PayloadFormatError(field: field) }
        return value
    }

    func requiredPayloadNullableString(_ field: String) throws -> String? {
        guard raw.keys.contains(field) else { throw PayloadFormatError(field: field) }
        if raw[field] is NSNull { return nil }
        guard let value = raw[field] as? String else { throw PayloadFormatError(field: field) }
        return value
    }

    func requiredPayloadInt(_ field: String) throws -> Int {
        guard let value = jsonInt(raw[field] as Any) else { throw PayloadFormatError(field: field) }
        return value
    }

    func requiredPayloadLong(_ field: String) throws -> Int64 {
        guard let value = jsonInt64(raw[field] as Any) else { throw PayloadFormatError(field: field) }
        return value
    }

    func requiredPayloadDouble(_ field: String) throws -> Double {
        guard let value = jsonDouble(raw[field] as Any) else { throw PayloadFormatError(field: field) }
        return value
    }

    func requiredPayloadBoolean(_ field: String) throws -> Bool {
        if let value = raw[field] as? Bool { return value }
        if let number = raw[field] as? NSNumber, CFGetTypeID(number) == CFBooleanGetTypeID() {
            return number.boolValue
        }
        throw PayloadFormatError(field: field)
    }

    func requiredArray(_ field: String) throws -> [Any] {
        guard let value = raw[field] as? [Any] else { throw PayloadFormatError(field: field) }
        return value
    }

    func requiredPayloadArray(_ field: String) throws -> [Any] {
        try requiredArray(field)
    }

    func requiredObject(_ field: String) throws -> JsonObject {
        guard let object = JsonObject(raw[field] as Any) else { throw PayloadFormatError(field: field) }
        return object
    }

    func requiredPayloadObject(_ field: String) throws -> JsonObject {
        try requiredObject(field)
    }
}

private func jsonInt(_ value: Any) -> Int? {
    if let number = value as? Int { return number }
    if let number = value as? Int64 { return Int(number) }
    if let number = value as? NSNumber {
        if CFGetTypeID(number) == CFBooleanGetTypeID() { return nil }
        let double = number.doubleValue
        if double.rounded() == double && double >= Double(Int.min) && double <= Double(Int.max) {
            return number.intValue
        }
    }
    return nil
}

private func jsonInt64(_ value: Any) -> Int64? {
    if let number = value as? Int64 { return number }
    if let number = value as? Int { return Int64(number) }
    if let number = value as? NSNumber {
        if CFGetTypeID(number) == CFBooleanGetTypeID() { return nil }
        let double = number.doubleValue
        if double.rounded() == double {
            return number.int64Value
        }
    }
    return nil
}

private func jsonDouble(_ value: Any) -> Double? {
    if let number = value as? Double { return number }
    if let number = value as? Int { return Double(number) }
    if let number = value as? NSNumber {
        if CFGetTypeID(number) == CFBooleanGetTypeID() { return nil }
        return number.doubleValue
    }
    return nil
}
