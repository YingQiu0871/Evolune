package io.github.yingqiu0871.evolune.pk

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

class PkSwiftInteropTest {

    @Test
    fun factoryBuildsImEvDoseUsableBySimulationEngine() {
        val event = createPkDoseEvent(
            route = Route.INJECTION,
            timeH = 100.0,
            doseMG = 5.0,
            ester = Ester.EV
        )

        assertEquals(Route.INJECTION, event.route)
        assertEquals(100.0, event.timeH)
        assertEquals(5.0, event.doseMG)
        assertEquals(Ester.EV, event.ester)
        assertTrue(event.extras.isEmpty())

        val result = SimulationEngine.runSimulation(
            events = listOf(event),
            bodyWeightKG = 60.0,
            numberOfSteps = 200
        )

        assertEquals(200, result.timeH.size)
        assertEquals(200, result.concPGmL.size)
        assertTrue(result.auc > 0.0)
        assertTrue((result.concPGmL.maxOrNull() ?: 0.0) > 0.0)
    }
}
