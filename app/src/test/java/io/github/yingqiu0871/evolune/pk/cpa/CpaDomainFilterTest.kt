package io.github.yingqiu0871.evolune.pk.cpa

import io.github.yingqiu0871.evolune.core.model.DoseEvent as DomainDoseEvent
import io.github.yingqiu0871.evolune.core.model.DoseEventSource
import io.github.yingqiu0871.evolune.core.model.DoseEventStatus
import io.github.yingqiu0871.evolune.core.model.ExtraKey as DomainExtraKey
import io.github.yingqiu0871.evolune.core.model.MedicationPlan as DomainMedicationPlan
import io.github.yingqiu0871.evolune.core.model.ScheduleType
import io.github.yingqiu0871.evolune.pk.Ester
import io.github.yingqiu0871.evolune.pk.Route
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.Instant
import java.util.UUID

class CpaDomainFilterTest {

    @Test
    fun `isCpaEvent selects recorded finite dose CPA anti-androgen events only`() {
        assertTrue(isCpaEvent(domainCpaEvent()))
        assertEquals(false, isCpaEvent(domainCpaEvent(route = Route.ORAL)))
        assertEquals(
            false,
            isCpaEvent(domainCpaEvent(extras = mapOf(DomainExtraKey.ANTI_ANDROGEN_TYPE to 1.0)))
        )
        assertEquals(false, isCpaEvent(domainCpaEvent(extras = emptyMap())))
        assertEquals(false, isCpaEvent(domainCpaEvent(doseMG = 0.0)))
        assertEquals(false, isCpaEvent(domainCpaEvent(doseMG = Double.NaN)))
    }

    @Test
    fun `isCpaPlan selects enabled CPA anti-androgen plans only`() {
        assertTrue(isCpaPlan(domainCpaPlan()))
        assertEquals(false, isCpaPlan(domainCpaPlan(isEnabled = false)))
        assertEquals(false, isCpaPlan(domainCpaPlan(route = Route.ORAL)))
        assertEquals(
            false,
            isCpaPlan(domainCpaPlan(extras = mapOf(DomainExtraKey.ANTI_ANDROGEN_TYPE to 2.0)))
        )
    }

    private fun domainCpaEvent(
        status: DoseEventStatus = DoseEventStatus.RECORDED,
        route: Route = Route.ANTIANDROGEN,
        doseMG: Double = 50.0,
        extras: Map<DomainExtraKey, Double> = mapOf(DomainExtraKey.ANTI_ANDROGEN_TYPE to 0.0)
    ): DomainDoseEvent = DomainDoseEvent(
        id = UUID.randomUUID(),
        route = route,
        occurredAt = Instant.EPOCH,
        doseMG = doseMG,
        ester = Ester.E2,
        extras = extras,
        source = DoseEventSource.MANUAL,
        status = status
    )

    private fun domainCpaPlan(
        isEnabled: Boolean = true,
        route: Route = Route.ANTIANDROGEN,
        extras: Map<DomainExtraKey, Double> = mapOf(DomainExtraKey.ANTI_ANDROGEN_TYPE to 0.0)
    ): DomainMedicationPlan {
        val planId = UUID.randomUUID()
        return DomainMedicationPlan(
            id = planId,
            name = "CPA plan",
            route = route,
            ester = Ester.E2,
            doseMG = 50.0,
            scheduleType = ScheduleType.DAILY,
            slots = emptyList(),
            daysOfWeek = emptySet(),
            intervalDays = 1,
            isEnabled = isEnabled,
            extras = extras,
            createdAt = Instant.EPOCH
        )
    }
}
