/*
 *
 *  *
 *  *  * Copyright (c) 2024 Mindful (https://github.com/akaMrNagar/Mindful)
 *  *  * Author : Pawan Nagar (https://github.com/akaMrNagar)
 *  *  *
 *  *  * This source code is licensed under the GPL-2.0 license license found in the
 *  *  * LICENSE file in the root directory of this source tree.
 *  *
 *
 */
package com.mindful.android.helpers.usages

import android.app.usage.UsageEvents
import android.app.usage.UsageStatsManager
import android.content.Context
import com.mindful.android.helpers.storage.SharedPrefsHelper
import java.util.Calendar

/**
 * ScreenUsageHelper provides utility methods for gathering and calculating screen usage statistics
 * for Android applications, merged with [LocalUsageStore] self-tracked Accessibility data (#203, #339, #89, #333).
 */
object ScreenUsageHelper {
    // Maximum plausible continuous single-session duration when an end event was missed by OEM OS
    private const val MAX_UNCLOSED_SESSION_MS = 2L * 60L * 60L * 1000L

    /**
     * Fetches screen usage statistics for a specified time interval using usage events.
     * Properly clamps resume timestamps to [start] and closes open sessions on screen-off /
     * keyguard / shutdown events so previous-day stats are never corrupted (#333).
     */
    fun fetchUsageForInterval(
        usageStatsManager: UsageStatsManager,
        start: Long,
        end: Long,
    ): Map<String, Long> {
        val effectiveEnd = minOf(end, System.currentTimeMillis())
        if (effectiveEnd <= start) return emptyMap()

        val usageMap = mutableMapOf<String, Long>()
        val lastResumedEvents = mutableMapOf<String, UsageEvents.Event>()

        fun closeAllOpenSessions(closeTimestamp: Long) {
            if (closeTimestamp <= start) {
                lastResumedEvents.clear()
                return
            }
            val latest = lastResumedEvents.values.maxByOrNull { it.timeStamp }
            if (latest != null && closeTimestamp > latest.timeStamp) {
                val resumeTs = maxOf(latest.timeStamp, start)
                val delta = minOf(closeTimestamp - resumeTs, MAX_UNCLOSED_SESSION_MS)
                if (delta > 0L) {
                    usageMap[latest.packageName] =
                        usageMap.getOrDefault(latest.packageName, 0L) + delta
                }
            }
            lastResumedEvents.clear()
        }

        runCatching {
            // Load 3 hours earlier events for granularity across midnight/custom reset boundaries
            val usageEvents = usageStatsManager.queryEvents(start - (3 * 60 * 60 * 1000L), effectiveEnd)

            while (usageEvents.hasNextEvent()) {
                val event = UsageEvents.Event()
                usageEvents.getNextEvent(event)

                val packageName = event.packageName
                val currentTimeStamp = event.timeStamp
                val eventKey = packageName + event.className

                when (event.eventType) {
                    UsageEvents.Event.ACTIVITY_RESUMED -> {
                        lastResumedEvents[eventKey] = event
                    }

                    UsageEvents.Event.ACTIVITY_PAUSED,
                    UsageEvents.Event.ACTIVITY_STOPPED -> {
                        lastResumedEvents.remove(eventKey)?.let { lastResumedEvent ->
                            if (currentTimeStamp > start) {
                                val resumeTimeStamp = maxOf(lastResumedEvent.timeStamp, start)
                                val delta = currentTimeStamp - resumeTimeStamp
                                if (delta > 0L) {
                                    usageMap[packageName] =
                                        usageMap.getOrDefault(packageName, 0L) + delta
                                }
                            }
                        }
                    }

                    UsageEvents.Event.SCREEN_NON_INTERACTIVE,
                    UsageEvents.Event.KEYGUARD_SHOWN,
                    UsageEvents.Event.DEVICE_SHUTDOWN -> {
                        closeAllOpenSessions(currentTimeStamp)
                    }

                    else -> {}
                }
            }
        }

        // Only extend an open session if the interval includes "now" (within 5s of current time)
        // and clamp its start to [start] so historical days aren't inflated by un-paused background activities (#333).
        val isLiveInterval = (System.currentTimeMillis() - effectiveEnd) <= 5_000L
        if (isLiveInterval) {
            lastResumedEvents.values
                .maxByOrNull { it.timeStamp }
                ?.let { event ->
                    val resumeTs = maxOf(event.timeStamp, start)
                    if (effectiveEnd > resumeTs) {
                        val delta = minOf(effectiveEnd - resumeTs, MAX_UNCLOSED_SESSION_MS)
                        val packageName = event.packageName
                        usageMap[packageName] = usageMap.getOrDefault(packageName, 0L) + delta
                    }
                }
        }

        return usageMap
            .mapValues { it.value / 1000L }
            .filterValues { it > 0L }
    }

    /**
     * Computes the start-of-logical-day epoch ms respecting optional custom day reset TOD minutes (#184, #331).
     */
    fun getLogicalDayStartMs(resetTodMinutes: Int = 0): Long {
        val cal = Calendar.getInstance()
        val nowTod = cal.get(Calendar.HOUR_OF_DAY) * 60 + cal.get(Calendar.MINUTE)
        cal[Calendar.HOUR_OF_DAY] = resetTodMinutes / 60
        cal[Calendar.MINUTE] = resetTodMinutes % 60
        cal[Calendar.SECOND] = 0
        cal[Calendar.MILLISECOND] = 0
        if (resetTodMinutes > 0 && nowTod < resetTodMinutes) {
            cal.add(Calendar.DAY_OF_YEAR, -1)
        }
        return cal.timeInMillis
    }

    /**
     * Fetches the screen usage time of all applications for the current logical day until now.
     * Merges locally persisted Accessibility tracking with Android UsageStats so uninstalled/reinstalled
     * apps never lose their screen time (#203, #249, #339, #89).
     */
    fun fetchAppUsageTodayTillNow(
        usageStatsManager: UsageStatsManager,
        context: Context? = null,
    ): Map<String, Long> {
        val resetTod = context?.let { SharedPrefsHelper.getSetDayResetTodMinutes(it, null) } ?: 0
        val start = getLogicalDayStartMs(resetTod)
        val end = System.currentTimeMillis()
        val statsUsage = fetchUsageForInterval(usageStatsManager, start, end)
        if (context == null) return statsUsage

        val localUsage = LocalUsageStore.getTodayUsageSeconds(context, resetTod)
        return LocalUsageStore.mergeWithUsageStats(context, localUsage, statsUsage)
    }
}
