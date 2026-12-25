package com.mindful.android.helpers

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.util.TimeZone

class MonotonicClockEngineTest {

    @Test
    fun forwardClockJumpWithoutAutoTimeIsDetectedAndIgnored() {
        var wallMs = 1_700_000_000_000L
        var elapsedMs = 10_000L
        var bootCount = 1
        var autoTime = false
        var stored: MonotonicClockEngine.AnchorState? = null

        val engine = MonotonicClockEngine(
            wallClockMs = { wallMs },
            elapsedRealtimeMs = { elapsedMs },
            bootCountProvider = { bootCount },
            isAutoTimeEnabled = { autoTime },
            loadAnchor = { stored },
            saveAnchor = { stored = it },
        )

        val initial = engine.snapshot()
        assertFalse(initial.isClockTampered)
        assertEquals(wallMs, initial.trustedWallMs)

        // Advance real monotonic time by 1 minute, but user jumps system clock forward by 2 hours
        elapsedMs += 60_000L
        wallMs += 2 * 60 * 60 * 1000L

        val afterTamper = engine.snapshot()
        assertTrue(afterTamper.isClockTampered)
        assertEquals(1_700_000_060_000L, afterTamper.trustedWallMs)
    }

    @Test
    fun backwardClockJumpToMidnightIsDetectedAndIgnored() {
        var wallMs = 1_700_043_200_000L // e.g. midday
        var elapsedMs = 50_000L
        var autoTime = false
        var stored: MonotonicClockEngine.AnchorState? = null

        val engine = MonotonicClockEngine(
            wallClockMs = { wallMs },
            elapsedRealtimeMs = { elapsedMs },
            bootCountProvider = { 5 },
            isAutoTimeEnabled = { autoTime },
            loadAnchor = { stored },
            saveAnchor = { stored = it },
        )

        engine.snapshot()

        // User sets system clock back by 12 hours to hit 12:00 AM unlock window
        elapsedMs += 30_000L
        wallMs -= 12 * 60 * 60 * 1000L

        val snap = engine.snapshot()
        assertTrue(snap.isClockTampered)
        assertEquals(1_700_043_230_000L, snap.trustedWallMs)
    }

    @Test
    fun rebootWithRolledBackClockPreservesMonotonicFloor() {
        var wallMs = 1_700_050_000_000L
        var elapsedMs = 120_000L
        var bootCount = 10
        var autoTime = false
        var stored: MonotonicClockEngine.AnchorState? = null

        val engine = MonotonicClockEngine(
            wallClockMs = { wallMs },
            elapsedRealtimeMs = { elapsedMs },
            bootCountProvider = { bootCount },
            isAutoTimeEnabled = { autoTime },
            loadAnchor = { stored },
            saveAnchor = { stored = it },
        )

        engine.snapshot()

        // Reboot occurs, elapsedRealtime resets, user sets clock backwards by 1 hour
        bootCount = 11
        elapsedMs = 15_000L
        wallMs -= 60 * 60 * 1000L

        val snap = engine.snapshot()
        assertTrue(snap.isClockTampered)
        assertEquals(1_700_050_015_000L, snap.trustedWallMs)
    }

    @Test
    fun logicalDayKeyRespectsCustomDayResetTime() {
        // 2026-06-15 02:30 UTC
        val epoch230am = 1781490600000L
        val engine = MonotonicClockEngine(
            wallClockMs = { epoch230am },
            elapsedRealtimeMs = { 1000L },
            bootCountProvider = { 1 },
            isAutoTimeEnabled = { true },
            loadAnchor = { null },
            saveAnchor = {},
        )
        val utc = TimeZone.getTimeZone("UTC")
        // Midnight reset (0 min): 02:30 AM is 2026-06-15
        assertEquals("2026-06-15", engine.trustedLogicalDayKey(0, utc))
        // 04:00 AM reset (240 min): 02:30 AM still belongs to 2026-06-14
        assertEquals("2026-06-14", engine.trustedLogicalDayKey(240, utc))
    }
}
