package io.github.yingqiu0871.evolune.pk

/**
 * Platform UUID used by [DoseEvent.id].
 *
 * Named [PkUuid] so a star-import of this package cannot collide with
 * `java.util.UUID` on Android. The JVM/Android actual type is [java.util.UUID],
 * so existing Phone call sites keep passing domain UUIDs without conversion.
 */
expect class PkUuid

internal expect fun randomUuid(): PkUuid
