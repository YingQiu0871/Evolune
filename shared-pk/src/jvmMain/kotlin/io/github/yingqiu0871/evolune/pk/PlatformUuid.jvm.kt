package io.github.yingqiu0871.evolune.pk

actual typealias PkUuid = java.util.UUID

internal actual fun randomUuid(): PkUuid = PkUuid.randomUUID()
