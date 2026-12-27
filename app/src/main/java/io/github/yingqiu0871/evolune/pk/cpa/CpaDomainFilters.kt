package io.github.yingqiu0871.evolune.pk.cpa

import io.github.yingqiu0871.evolune.core.model.DoseEvent as DomainDoseEvent
import io.github.yingqiu0871.evolune.core.model.DoseEventStatus
import io.github.yingqiu0871.evolune.core.model.ExtraKey as DomainExtraKey
import io.github.yingqiu0871.evolune.core.model.MedicationPlan as DomainMedicationPlan
import io.github.yingqiu0871.evolune.pk.AntiAndrogen
import io.github.yingqiu0871.evolune.pk.Route

/**
 * Stable extra-key code for CPA (`AntiAndrogen.CPA.ordinal`, frozen per
 * `MedicationPlanEditor.toStableCode()` / the record sheet). Never renumbered — see
 * docs/evolune/v1.10/V110_CPA_CURVE_PLAN.md §1.1.
 */
private val ANTI_ANDROGEN_TYPE_CPA_CODE = AntiAndrogen.CPA.ordinal.toDouble()

/**
 * Returns true when [event] is a recorded CPA anti-androgen dose (S3): status RECORDED,
 * route ANTIANDROGEN, extras type code == CPA, and a finite positive dose. Missing or unknown
 * type codes are excluded — never guessed.
 */
fun isCpaEvent(event: DomainDoseEvent): Boolean =
    event.status == DoseEventStatus.RECORDED &&
        event.route == Route.ANTIANDROGEN &&
        event.extras[DomainExtraKey.ANTI_ANDROGEN_TYPE] == ANTI_ANDROGEN_TYPE_CPA_CODE &&
        event.doseMG > 0.0 &&
        event.doseMG.isFinite()

/**
 * Returns true when [plan] is an enabled CPA anti-androgen plan (S3): route ANTIANDROGEN and
 * extras type code == CPA. Used to select plans for [CpaSimulator] future-dose prediction via
 * the existing `MedicationPlanPredictor`.
 */
fun isCpaPlan(plan: DomainMedicationPlan): Boolean =
    plan.isEnabled &&
        plan.route == Route.ANTIANDROGEN &&
        plan.extras[DomainExtraKey.ANTI_ANDROGEN_TYPE] == ANTI_ANDROGEN_TYPE_CPA_CODE
