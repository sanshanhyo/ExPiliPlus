package com.example.piliplus

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class StartupWatchdogTest {
    @Test
    fun onlyFocusedForegroundTimeConsumesBudget() {
        val watchdog = StartupWatchdog(timeoutMillis = 30_000)
        watchdog.setActive(true, 1_000)
        watchdog.setActive(false, 6_000)
        assertEquals(25_000L, watchdog.remainingMillis(100_000))
        watchdog.setActive(true, 100_000)
        assertEquals(1_000L, watchdog.remainingMillis(124_000))
        assertEquals(0L, watchdog.remainingMillis(125_000))
    }

    @Test
    fun frameWithoutHealthyDartReadyStillTimesOut() {
        val watchdog = StartupWatchdog()
        watchdog.displayed(true)
        watchdog.setActive(true, 0)
        assertFalse(watchdog.complete)
        assertEquals(0L, watchdog.remainingMillis(30_000))
    }

    @Test
    fun dartReadyWithoutAnAttachedViewStillTimesOut() {
        val watchdog = StartupWatchdog()
        watchdog.ready()
        watchdog.setActive(true, 0)
        assertFalse(watchdog.complete)
        assertEquals(0L, watchdog.remainingMillis(30_000))
        watchdog.displayed(true)
        assertTrue(watchdog.complete)
    }

    @Test
    fun currentViewAndDartReadyFinishInEitherOrder() {
        for (displayFirst in listOf(true, false)) {
            val watchdog = StartupWatchdog()
            if (displayFirst) {
                watchdog.displayed(true)
                watchdog.ready()
            } else {
                watchdog.ready()
                watchdog.displayed(true)
            }
            assertTrue(watchdog.complete)
            // Detaching a completed view does not rearm startup on normal app
            // background/resume. A new Activity has a new watchdog/token.
            watchdog.displayed(false)
            watchdog.setActive(true, 100_000)
            assertTrue(watchdog.complete)
            assertEquals(30_000L, watchdog.remainingMillis(200_000))
        }
    }

    @Test
    fun continuedWaitingGetsAFreshBudgetWithoutDiscardingReadySignals() {
        val watchdog = StartupWatchdog()
        watchdog.setActive(true, 0)
        assertEquals(0L, watchdog.remainingMillis(30_000))
        watchdog.setActive(false, 30_000)
        watchdog.continueWaiting()
        watchdog.setActive(true, 50_000)
        assertEquals(20_000L, watchdog.remainingMillis(60_000))
        watchdog.displayed(true)
        watchdog.ready()
        assertTrue(watchdog.complete)
    }

    @Test
    fun recreatedActivityKeepsElapsedBudgetButRequiresFreshSignals() {
        val beforeRotation = StartupWatchdog()
        beforeRotation.displayed(true)
        beforeRotation.setActive(true, 1_000)
        val restored = StartupWatchdog(elapsedMillis = beforeRotation.elapsedMillis(26_000))
        restored.setActive(true, 100_000)
        assertEquals(0L, restored.remainingMillis(105_000))
        assertFalse(restored.complete)
    }
}
