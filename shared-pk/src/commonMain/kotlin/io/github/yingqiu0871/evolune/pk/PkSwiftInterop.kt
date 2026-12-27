package io.github.yingqiu0871.evolune.pk

/**
 * Swift/Objective-C cannot omit Kotlin default arguments, and native [PkUuid]
 * is not constructible from Swift. This factory fills those defaults so iOS
 * callers can build a [DoseEvent] and pass it to [SimulationEngine].
 */
fun createPkDoseEvent(
    route: Route,
    timeH: Double,
    doseMG: Double,
    ester: Ester
): DoseEvent = DoseEvent(
    route = route,
    timeH = timeH,
    doseMG = doseMG,
    ester = ester
)
