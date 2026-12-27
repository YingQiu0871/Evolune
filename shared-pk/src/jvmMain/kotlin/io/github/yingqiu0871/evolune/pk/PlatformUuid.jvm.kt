package io.github.yingqiu0871.evolune.pk

actual typealias UUID = java.util.UUID

internal actual fun randomUuid(): UUID = UUID.randomUUID()
