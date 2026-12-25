package com.mindful.android.helpers

import com.mindful.android.utils.ScheduleEvaluator
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.util.Calendar
import java.util.TimeZone

class SessionAndFrictionEngineTest {

    @Test
    fun consecutiveUsageLimitEnforcesMandatoryBreakAcrossGroupSwitches() {
        // #341: 60 min consecutive usage -> 30 min mandatory break; switching apps in group does NOT reset timer
        val engine = SessionAndFrictionEngine()
        val groupKey = "group:1"

        // T=0: open App A in group 1
        val d1 = engine.recordAndCheckConsecutiveUsage(groupKey, limitSec = 3600, breakSec = 1800, elapsedNowMs = 10_000L, isSameBucketActive = false)
        assertTrue(d1 is SessionAndFrictionEngine.LaunchDecision.AllowWithSessionCap)

        // T=+30m: switch to App B in same group 1 (30m remaining)
        val d2 = engine.recordAndCheckConsecutiveUsage(groupKey, limitSec = 3600, breakSec = 1800, elapsedNowMs = 10_000L + 1_800_000L, isSameBucketActive = true)
        assertTrue(d2 is SessionAndFrictionEngine.LaunchDecision.AllowWithSessionCap)

        // T=+60m: hits 60 min limit -> mandatory 30 min break!
        val d3 = engine.recordAndCheckConsecutiveUsage(groupKey, limitSec = 3600, breakSec = 1800, elapsedNowMs = 10_000L + 3_600_000L, isSameBucketActive = true)
        assertTrue(d3 is SessionAndFrictionEngine.LaunchDecision.BlockOnBreak)

        // T=+75m: still inside 30 min break -> still blocked
        val d4 = engine.recordAndCheckConsecutiveUsage(groupKey, limitSec = 3600, breakSec = 1800, elapsedNowMs = 10_000L + 4_500_000L, isSameBucketActive = false)
        assertTrue(d4 is SessionAndFrictionEngine.LaunchDecision.BlockOnBreak)

        // T=+91m: break finished -> allowed again with fresh counter
        val d5 = engine.recordAndCheckConsecutiveUsage(groupKey, limitSec = 3600, breakSec = 1800, elapsedNowMs = 10_000L + 5_460_000L, isSameBucketActive = false)
        assertTrue(d5 is SessionAndFrictionEngine.LaunchDecision.AllowWithSessionCap)
    }

    @Test
    fun delayToOpenAndSessionCooldownWorkAsConfigured() {
        // #334, #347, #345
        val engine = SessionAndFrictionEngine()
        val rule = SessionAndFrictionEngine.SessionRule(
            sessionLimitSec = 600,
            cooldownSec = 300,
            delayToOpenSec = 15,
            delayCooldownSec = 60,
            requireStartupConfirm = true,
        )

        val first = engine.evaluateLaunchFriction("com.instagram.android", rule, elapsedNowMs = 1_000L)
        assertTrue(first is SessionAndFrictionEngine.LaunchDecision.RequireDelayOrConfirm)

        engine.markDelayAccepted("com.instagram.android", elapsedNowMs = 16_000L)
        val afterAccept = engine.evaluateLaunchFriction("com.instagram.android", rule, elapsedNowMs = 20_000L)
        assertTrue(afterAccept is SessionAndFrictionEngine.LaunchDecision.AllowWithSessionCap)

        // Session ends -> 5 min cooldown blocks reopen
        engine.startSessionCooldown("com.instagram.android", cooldownSec = 300, elapsedNowMs = 620_000L)
        val duringCooldown = engine.evaluateLaunchFriction("com.instagram.android", rule, elapsedNowMs = 700_000L)
        assertTrue(duringCooldown is SessionAndFrictionEngine.LaunchDecision.BlockOnBreak)
    }

    @Test
    fun perWebsiteDailyLimitAndScheduleBlockAccurately() {
        // #50, #310, #323
        val engine = SessionAndFrictionEngine()
        val utc = TimeZone.getTimeZone("UTC")
        val noon = Calendar.getInstance(utc).apply {
            set(2026, Calendar.JUNE, 10, 12, 0, 0)
            set(Calendar.MILLISECOND, 0)
        }.timeInMillis

        val rule = SessionAndFrictionEngine.WebsiteRule(
            host = "news.ycombinator.com",
            dailyLimitSec = 60,
            activeWindows = listOf(ScheduleEvaluator.TimeWindow(11 * 60, 13 * 60)),
        )

        // Inside allowed window: accumulates 30s + 35s = 65s >= 60s -> blocked
        assertFalse(engine.recordAndShouldBlockWebsite("news.ycombinator.com", rule, noon, 1_000L, utc))
        assertFalse(engine.recordAndShouldBlockWebsite("news.ycombinator.com", rule, noon, 31_000L, utc))
        assertTrue(engine.recordAndShouldBlockWebsite("news.ycombinator.com", rule, noon, 66_000L, utc))

        // Outside allowed window (15:00) -> immediately blocked even with 0 usage
        val afternoon = Calendar.getInstance(utc).apply {
            set(2026, Calendar.JUNE, 10, 15, 0, 0)
            set(Calendar.MILLISECOND, 0)
        }.timeInMillis
        val freshEngine = SessionAndFrictionEngine()
        assertTrue(freshEngine.recordAndShouldBlockWebsite("news.ycombinator.com", rule, afternoon, 1_000L, utc))
    }

    @Test
    fun wifiLocationAndFocusIntentFilteringWorkOffline() {
        // #45 & #214/#326
        val engine = SessionAndFrictionEngine()
        assertTrue(engine.shouldBlockForWifiLocation("\"Office-WiFi\"", true, setOf("Office-WiFi")))
        assertFalse(engine.shouldBlockForWifiLocation("\"Home-WiFi\"", true, setOf("Office-WiFi")))
        assertTrue(engine.shouldBlockForWifiLocation(null, false, setOf("Office-WiFi"), blockWhenWifiOff = true))

        assertTrue(engine.isContentRelevantToFocusGoal("Focus on Quantum Physics lectures", "MIT Quantum Mechanics Lecture 4"))
        assertFalse(engine.isContentRelevantToFocusGoal("Focus on Quantum Physics lectures", "Top 10 Funny Cat Compilations"))
    }
}
