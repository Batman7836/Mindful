package com.mindful.android.helpers.usages

import com.mindful.android.helpers.NewAppPolicyEngine
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Test

class LocalUsageTrackerTest {

    @Test
    fun accumulatesScreenTimeAcrossAppSwitchesAndPersistsAcrossUninstall() {
        val storage = mutableMapOf<String, String>()
        val tracker = LocalUsageTracker(
            loadDayJson = { storage[it] },
            saveDayJson = { k, v -> storage[k] = v },
        )

        val day = "2026-12-25"
        // User opens Instagram for 10 minutes (600s)
        tracker.onAppForegrounded("com.instagram.android", elapsedMs = 1_000L, dayKey = day)
        tracker.onAppForegrounded("com.whatsapp", elapsedMs = 601_000L, dayKey = day)
        // User uses WhatsApp for 2 minutes (120s), then locks screen
        tracker.onScreenOff(elapsedMs = 721_000L, dayKey = day)

        // User uninstalls Instagram (trying to reset screen time / deduct usage #339, #89)
        tracker.onAppUninstalled("com.instagram.android", "Instagram", elapsedMs = 730_000L, dayKey = day)

        // Screen time MUST remain 600s for Instagram and 120s for WhatsApp
        val usage = tracker.getUsageSecondsForDay(day, currentElapsedMs = 740_000L)
        assertEquals(600L, usage["com.instagram.android"])
        assertEquals(120L, usage["com.whatsapp"])

        // Merging with UsageStats where Android wiped uninstalled Instagram still keeps 600s!
        val merged = tracker.mergeWithUsageStats(
            localSec = usage,
            usageStatsSec = mapOf("com.whatsapp" to 125L), // Instagram missing from UsageStats!
            excludedApps = setOf("com.excluded.app"),
        )
        assertEquals(600L, merged["com.instagram.android"])
        assertEquals(125L, merged["com.whatsapp"])
    }

    @Test
    fun excludedAppsAreFilteredOutFromMergedUsage() {
        val tracker = LocalUsageTracker(loadDayJson = { null }, saveDayJson = { _, _ -> })
        val merged = tracker.mergeWithUsageStats(
            localSec = mapOf("com.a" to 300L, "com.excluded" to 900L),
            usageStatsSec = mapOf("com.b" to 120L, "com.excluded" to 950L),
            excludedApps = setOf("com.excluded"),
        )
        assertEquals(300L, merged["com.a"])
        assertEquals(120L, merged["com.b"])
        assertNull(merged["com.excluded"])
    }

    @Test
    fun newAppPolicyBlocksFreshInstallsAndIgnoresUpdates() {
        val engine = NewAppPolicyEngine()

        // App update (EXTRA_REPLACING = true) must NOT trigger auto-restriction
        assertNull(
            engine.buildRestrictionForNewPackage(
                packageName = "org.torproject.torbrowser",
                selfPackageName = "com.mindful.android",
                isReplacingUpdate = true,
                policyMode = NewAppPolicyEngine.POLICY_BLOCK_IMMEDIATELY,
                defaultTimerSec = 900,
            )
        )

        // Fresh install with POLICY_BLOCK_IMMEDIATELY
        val blocked = engine.buildRestrictionForNewPackage(
            packageName = "org.torproject.torbrowser",
            selfPackageName = "com.mindful.android",
            isReplacingUpdate = false,
            policyMode = NewAppPolicyEngine.POLICY_BLOCK_IMMEDIATELY,
            defaultTimerSec = 900,
        )
        assertNotNull(blocked)
        assertEquals("org.torproject.torbrowser", blocked!!.appPackage)

        // Fresh install with POLICY_APPLY_DEFAULT_TIMER
        val timed = engine.buildRestrictionForNewPackage(
            packageName = "com.new.social",
            selfPackageName = "com.mindful.android",
            isReplacingUpdate = false,
            policyMode = NewAppPolicyEngine.POLICY_APPLY_DEFAULT_TIMER,
            defaultTimerSec = 600,
        )
        assertNotNull(timed)
        assertEquals(600, timed!!.timerSec)
    }
}
