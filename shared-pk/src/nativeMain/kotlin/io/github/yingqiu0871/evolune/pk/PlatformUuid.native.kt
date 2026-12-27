package io.github.yingqiu0871.evolune.pk

import kotlin.uuid.ExperimentalUuidApi
import kotlin.uuid.Uuid

@OptIn(ExperimentalUuidApi::class)
actual class PkUuid internal constructor(
    private val value: Uuid
) {
    override fun toString(): String = value.toString()

    override fun equals(other: Any?): Boolean = other is PkUuid && value == other.value

    override fun hashCode(): Int = value.hashCode()
}

@OptIn(ExperimentalUuidApi::class)
internal actual fun randomUuid(): PkUuid = PkUuid(Uuid.random())
