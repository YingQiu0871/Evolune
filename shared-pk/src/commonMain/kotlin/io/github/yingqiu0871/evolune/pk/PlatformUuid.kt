package io.github.yingqiu0871.evolune.pk

/**
 * Platform UUID used by [DoseEvent.id].
 *
 * The JVM/Android actual type is [java.util.UUID], so existing Phone call sites keep
 * passing domain UUIDs without conversion.
 */
expect class UUID

internal expect fun randomUuid(): UUID
