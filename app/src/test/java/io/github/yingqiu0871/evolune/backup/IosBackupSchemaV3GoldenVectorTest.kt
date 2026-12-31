package io.github.yingqiu0871.evolune.backup

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File
import java.nio.charset.StandardCharsets
import java.security.MessageDigest

/**
 * Cross-platform golden vector for iOS Slice 3. Uses the production codec without
 * changing envelope, KDF, or payload schema. Fixture data is synthetic only.
 */
class IosBackupSchemaV3GoldenVectorTest {
    private val passphrase = "synthetic-ios-slice3-passphrase".toCharArray()
    private val metadata = BackupProducerMetadataV1(
        createdAt = "2026-01-05T12:00:00Z",
        producerAppVersionName = "1.12.0",
        producerAppVersionCode = 101_120_000
    )

    @Test
    fun `android codec decrypts the committed synthetic schema v3 fixture`() {
        val decoded = EvoluneBackupCodec().decodeAndValidate(fixtureBytes(), passphrase)
        val success = decoded as? BackupDecodeResult.Success
            ?: throw AssertionError("expected Android decode success, got $decoded")
        assertEquals(syntheticPayload(), success.payload.payload)
        assertEquals(metadata, success.metadata)
    }

    @Test
    fun `fixed salt nonce and synthetic payload reproduce the committed fixture`() {
        val encoded = EvoluneBackupCodec(FixedRandomSource()).encode(
            syntheticPayload(),
            passphrase,
            metadata,
            kdfIterations = 100_000
        )
        val bytes = (encoded as? BackupEncodeResult.Success)?.bytes
            ?: throw AssertionError("encode failed: $encoded")
        assertEquals(sha256Hex(fixtureBytes()), sha256Hex(bytes))
        assertTrue(bytes.contentEquals(fixtureBytes()))
    }

    private fun fixtureBytes(): ByteArray {
        val candidates = listOf(
            File("../iosApp/EvoluneTests/Fixtures/schema-v3-synthetic.evolune.json"),
            File("iosApp/EvoluneTests/Fixtures/schema-v3-synthetic.evolune.json")
        )
        val file = candidates.firstOrNull { it.isFile }
            ?: throw AssertionError("missing synthetic golden fixture")
        return file.readBytes()
    }

    private fun syntheticPayload() = EvoluneBackupPayloadV1(
        medicationPlans = listOf(
            BackupMedicationPlanV1(
                id = "11111111-1111-4111-8111-111111111111",
                name = "Synthetic weekly plan",
                route = "INJECTION",
                ester = "EV",
                doseMG = 1.0,
                scheduleType = "WEEKLY",
                daysOfWeek = listOf(1, 3, 5),
                intervalDays = 1,
                isEnabled = true,
                extras = emptyMap(),
                createdAt = "2026-01-02T08:00:00Z"
            )
        ),
        scheduledDoseSlots = listOf(
            BackupScheduledDoseSlotV1(
                id = "22222222-2222-4222-8222-222222222222",
                planId = "11111111-1111-4111-8111-111111111111",
                localTime = "08:00",
                position = 0
            )
        ),
        doseEvents = listOf(
            BackupDoseEventV1(
                id = "33333333-3333-4333-8333-333333333333",
                route = "INJECTION",
                occurredAt = "2026-01-03T08:00:00Z",
                zoneId = "UTC",
                localDate = "2026-01-03",
                doseMG = 1.0,
                ester = "EV",
                extras = emptyMap(),
                slotId = "22222222-2222-4222-8222-222222222222",
                source = "MANUAL",
                status = "RECORDED",
                revision = 1L
            )
        ),
        settings = BackupSettingsV1(
            bodyWeightKg = 55.0,
            themeMode = "SYSTEM",
            colorTheme = "DYNAMIC",
            autoCheckUpdates = true,
            timeFormat = "SYSTEM",
            themeColorSource = "DYNAMIC",
            themePresetId = null
        ),
        labResults = listOf(
            BackupLabResultV1(
                id = "44444444-4444-4444-8444-444444444444",
                measuredAt = "2026-01-04T09:30:00.125Z",
                value = 100.0,
                unit = "PG_PER_ML",
                revision = 1L
            )
        )
    )

    private fun sha256Hex(bytes: ByteArray): String =
        MessageDigest.getInstance("SHA-256").digest(bytes).joinToString("") {
            "%02x".format(it)
        }

    private class FixedRandomSource : BackupRandomSource {
        override fun nextBytes(length: Int): ByteArray = when (length) {
            EvoluneBackupFormat.SALT_BYTES -> ByteArray(length) { (it + 1).toByte() }
            EvoluneBackupFormat.NONCE_BYTES -> ByteArray(length) { (it + 33).toByte() }
            else -> error("unexpected random length: $length")
        }
    }
}
