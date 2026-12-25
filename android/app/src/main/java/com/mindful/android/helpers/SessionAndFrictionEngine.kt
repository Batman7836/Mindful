package com.mindful.android.helpers

import com.mindful.android.utils.ScheduleEvaluator
import java.util.TimeZone
import java.util.concurrent.ConcurrentHashMap

/**
 * Pure, testable native engine for Phase 5 session, consecutive usage, mindful delay,
 * per-website limits, keyword/intent filtering, and Wi-Fi SSID location-based blocking
 * (#345, #344, #338, #264, #341, #347, #334, #302, #242, #317, #323, #310, #50, #234, #45, #214).
 */
class SessionAndFrictionEngine {

    data class SessionRule(
        val sessionLimitSec: Int = 0,
        val cooldownSec: Int = 0,
        val consecutiveLimitSec: Int = 0,
        val consecutiveBreakSec: Int = 0,
        val delayToOpenSec: Int = 0,
        val delayCooldownSec: Int = 60,
        val requireStartupConfirm: Boolean = false,
    )

    sealed class LaunchDecision {
        object Allow : LaunchDecision()
        data class RequireDelayOrConfirm(val delaySec: Int, val requireConfirm: Boolean) : LaunchDecision()
        data class BlockOnBreak(val remainingBreakMs: Long, val reason: String) : LaunchDecision()
        data class AllowWithSessionCap(val remainingSessionMs: Long) : LaunchDecision()
    }

    data class WebsiteRule(
        val host: String,
        val dailyLimitSec: Int = 0,
        val activeWindows: List<ScheduleEvaluator.TimeWindow> = emptyList(),
        val scheduleDays: List<Boolean>? = null,
    )

    private data class ConsecutiveState(
        var accumulatedMs: Long = 0L,
        var activeStartElapsedMs: Long = 0L,
        var breakUntilElapsedMs: Long = 0L,
    )

    private val consecutiveStates = ConcurrentHashMap<String, ConsecutiveState>()
    private val sessionCooldownUntil = ConcurrentHashMap<String, Long>()
    private val lastDelayAcceptedElapsed = ConcurrentHashMap<String, Long>()
    private val websiteUsageMs = ConcurrentHashMap<String, Long>()
    private val websiteLastSeenElapsed = ConcurrentHashMap<String, Long>()

    fun resetDailyCounters() {
        websiteUsageMs.clear()
        websiteLastSeenElapsed.clear()
        consecutiveStates.clear()
        sessionCooldownUntil.clear()
    }

    /**
     * Evaluates consecutive usage limit + mandatory break (#341) for a bucket key
     * (either an app package or a shared group ID key like `"group:3"` so switching
     * between apps inside the same group does NOT reset the consecutive timer!).
     */
    @Synchronized
    fun recordAndCheckConsecutiveUsage(
        bucketKey: String,
        limitSec: Int,
        breakSec: Int,
        elapsedNowMs: Long,
        isSameBucketActive: Boolean,
    ): LaunchDecision {
        if (limitSec <= 0 || breakSec <= 0) return LaunchDecision.Allow

        val state = consecutiveStates.getOrPut(bucketKey) { ConsecutiveState() }

        // If currently inside a mandatory break
        if (state.breakUntilElapsedMs > elapsedNowMs) {
            return LaunchDecision.BlockOnBreak(
                remainingBreakMs = state.breakUntilElapsedMs - elapsedNowMs,
                reason = "consecutive_break",
            )
        } else if (state.breakUntilElapsedMs > 0L) {
            // Break finished -> reset consecutive counter
            state.accumulatedMs = 0L
            state.breakUntilElapsedMs = 0L
            state.activeStartElapsedMs = 0L
        }

        if (isSameBucketActive && state.activeStartElapsedMs > 0L) {
            state.accumulatedMs += maxOf(0L, elapsedNowMs - state.activeStartElapsedMs)
        }
        state.activeStartElapsedMs = elapsedNowMs

        val limitMs = limitSec * 1000L
        return if (state.accumulatedMs >= limitMs) {
            state.breakUntilElapsedMs = elapsedNowMs + (breakSec * 1000L)
            LaunchDecision.BlockOnBreak(
                remainingBreakMs = breakSec * 1000L,
                reason = "consecutive_break",
            )
        } else {
            LaunchDecision.AllowWithSessionCap(limitMs - state.accumulatedMs)
        }
    }

    /**
     * Evaluates per-session cooldown and Delay-to-Open / Startup Confirmation (#334, #347, #345).
     */
    fun evaluateLaunchFriction(
        packageName: String,
        rule: SessionRule,
        elapsedNowMs: Long,
    ): LaunchDecision {
        val cooldownEnd = sessionCooldownUntil[packageName] ?: 0L
        if (cooldownEnd > elapsedNowMs) {
            return LaunchDecision.BlockOnBreak(
                remainingBreakMs = cooldownEnd - elapsedNowMs,
                reason = "session_cooldown",
            )
        }

        if (rule.delayToOpenSec > 0 || rule.requireStartupConfirm) {
            val lastAccepted = lastDelayAcceptedElapsed[packageName] ?: 0L
            val cooldownMs = maxOf(5, rule.delayCooldownSec) * 1000L
            if (lastAccepted == 0L || (elapsedNowMs - lastAccepted) >= cooldownMs) {
                return LaunchDecision.RequireDelayOrConfirm(
                    delaySec = rule.delayToOpenSec,
                    requireConfirm = rule.requireStartupConfirm,
                )
            }
        }

        if (rule.sessionLimitSec > 0) {
            return LaunchDecision.AllowWithSessionCap(rule.sessionLimitSec * 1000L)
        }

        return LaunchDecision.Allow
    }

    fun markDelayAccepted(packageName: String, elapsedNowMs: Long) {
        lastDelayAcceptedElapsed[packageName] = elapsedNowMs
    }

    fun startSessionCooldown(packageName: String, cooldownSec: Int, elapsedNowMs: Long) {
        if (cooldownSec > 0) {
            sessionCooldownUntil[packageName] = elapsedNowMs + (cooldownSec * 1000L)
        }
    }

    /**
     * Evaluates per-website time limits and active schedules (#323, #310, #50).
     * Returns true if the website should be blocked now.
     */
    @Synchronized
    fun recordAndShouldBlockWebsite(
        host: String,
        rule: WebsiteRule,
        nowWallMs: Long,
        elapsedNowMs: Long,
        timeZone: TimeZone = TimeZone.getDefault(),
    ): Boolean {
        // 1. Check website active windows & weekday schedule
        if (rule.activeWindows.isNotEmpty()) {
            val remaining = ScheduleEvaluator.evaluateActiveWindowsRemainingMs(
                windows = rule.activeWindows,
                scheduleDaysMonToSun = rule.scheduleDays,
                nowMs = nowWallMs,
                timeZone = timeZone,
            )
            if (remaining == null) return true
        }

        // 2. Check website daily time limit
        if (rule.dailyLimitSec > 0) {
            val key = host.lowercase()
            val lastSeen = websiteLastSeenElapsed[key] ?: 0L
            if (lastSeen > 0L) {
                val delta = elapsedNowMs - lastSeen
                // Count continuous browsing deltas up to 60s between events
                if (delta in 1..60_000L) {
                    websiteUsageMs[key] = (websiteUsageMs[key] ?: 0L) + delta
                }
            }
            websiteLastSeenElapsed[key] = elapsedNowMs

            val usedSec = (websiteUsageMs[key] ?: 0L) / 1000L
            if (usedSec >= rule.dailyLimitSec) return true
        }

        return false
    }

    /**
     * Evaluates offline Wi-Fi SSID location-based blocking (#45):
     * Blocks when connected to any configured block-SSID (or when Wi-Fi is off and failClosed is true).
     */
    fun shouldBlockForWifiLocation(
        currentSsid: String?,
        isWifiEnabled: Boolean,
        blockedSsids: Set<String>,
        blockWhenWifiOff: Boolean = false,
    ): Boolean {
        if (blockedSsids.isEmpty()) return false
        if (!isWifiEnabled) return blockWhenWifiOff
        val clean = currentSsid?.trim()?.trim('"')?.lowercase() ?: return false
        return blockedSsids.any { it.trim().lowercase() == clean }
    }

    /**
     * Local privacy-first intent filter (#214, #326):
     * Checks whether observed text/URL matches the user's declared focus goal keywords.
     * Returns true if text looks relevant to the goal (allowed), false if off-topic when strict filter is active.
     */
    fun isContentRelevantToFocusGoal(
        focusGoal: String,
        observedText: String,
    ): Boolean {
        val goalTokens = focusGoal.lowercase()
            .split(Regex("""[^a-z0-9]+"""))
            .filter { it.length >= 3 && it !in STOP_WORDS }
        if (goalTokens.isEmpty()) return true
        val lowerText = observedText.lowercase()
        return goalTokens.any { token -> lowerText.contains(token) }
    }

    companion object {
        private val STOP_WORDS = setOf(
            "the", "and", "for", "with", "need", "want", "study", "focus", "only", "avoid", "block", "from", "this", "that"
        )
    }
}
