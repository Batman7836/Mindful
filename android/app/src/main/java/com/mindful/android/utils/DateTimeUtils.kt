package com.mindful.android.utils

import org.jetbrains.annotations.Contract
import java.util.Calendar
import java.util.Locale
import java.util.TimeZone
import kotlin.math.abs

/**
 * Pure, testable DST-safe schedule and active-period evaluator (#177, #236, #295, #340, #316, #312).
 */
object ScheduleEvaluator {
    data class TimeWindow(val startTodMin: Int, val endTodMin: Int)

    /**
     * Computes the next occurrence epoch milliseconds for [todMinutes] strictly after [nowMs],
     * using local [Calendar] arithmetic so DST spring-forward/fall-back transitions preserve
     * the wall-clock hour/minute (#236).
     */
    fun nextOccurrenceEpochMs(
        todMinutes: Int,
        nowMs: Long,
        timeZone: TimeZone = TimeZone.getDefault(),
        extraSeconds: Int = 0,
    ): Long {
        val normalizedTod = ((todMinutes % 1440) + 1440) % 1440
        val cal = Calendar.getInstance(timeZone).apply {
            timeInMillis = nowMs
            set(Calendar.HOUR_OF_DAY, normalizedTod / 60)
            set(Calendar.MINUTE, normalizedTod % 60)
            set(Calendar.SECOND, extraSeconds)
            set(Calendar.MILLISECOND, 0)
        }
        if (cal.timeInMillis <= nowMs) {
            cal.add(Calendar.DAY_OF_YEAR, 1)
        }
        return cal.timeInMillis
    }

    /**
     * Computes DST-safe Bedtime alert, start, and end epoch milliseconds for the current or next cycle.
     * Never adds raw 86,400,000 ms across DST boundaries (#236, #177).
     */
    data class BedtimeAlarmTimes(
        val alertMs: Long,
        val startMs: Long,
        val endMs: Long,
    )

    fun computeBedtimeAlarmTimes(
        startTodMin: Int,
        durationMins: Int,
        nowMs: Long,
        timeZone: TimeZone = TimeZone.getDefault(),
    ): BedtimeAlarmTimes {
        val startCal = Calendar.getInstance(timeZone).apply {
            timeInMillis = nowMs
            set(Calendar.HOUR_OF_DAY, 0)
            set(Calendar.MINUTE, 0)
            set(Calendar.SECOND, 0)
            set(Calendar.MILLISECOND, 0)
            add(Calendar.MINUTE, startTodMin)
        }
        val endCal = (startCal.clone() as Calendar).apply {
            add(Calendar.MINUTE, durationMins)
        }

        // If today's bedtime window already ended, advance by 1 calendar day (DST-safe!)
        if (endCal.timeInMillis <= nowMs) {
            startCal.add(Calendar.DAY_OF_YEAR, 1)
            endCal.timeInMillis = startCal.timeInMillis
            endCal.add(Calendar.MINUTE, durationMins)
        }

        val alertCal = (startCal.clone() as Calendar).apply {
            add(Calendar.MINUTE, -30)
        }
        return BedtimeAlarmTimes(
            alertMs = alertCal.timeInMillis,
            startMs = startCal.timeInMillis,
            endMs = endCal.timeInMillis,
        )
    }

    /**
     * Evaluates whether Bedtime should currently be active at [nowMs], properly checking
     * YESTERDAY's weekday flag when an overnight Bedtime (e.g. 23:00 -> 07:30) is in its
     * post-midnight half (#177: Saturday 23:00 -> Sunday 07:30 with Sunday disabled ends cleanly at 07:30!).
     */
    fun isBedtimeCurrentlyActive(
        startTodMin: Int,
        durationMins: Int,
        scheduleDaysMonToSun: List<Boolean>,
        nowMs: Long,
        timeZone: TimeZone = TimeZone.getDefault(),
    ): Boolean {
        if (durationMins <= 0 || scheduleDaysMonToSun.size != 7) return false
        val cal = Calendar.getInstance(timeZone).apply { timeInMillis = nowMs }
        val nowTod = cal.get(Calendar.HOUR_OF_DAY) * 60 + cal.get(Calendar.MINUTE)
        val todayIndex = (cal.get(Calendar.DAY_OF_WEEK) + 5) % 7
        val yesterdayIndex = (todayIndex + 6) % 7
        val endTodMin = (startTodMin + durationMins) % 1440
        val wrapsOvernight = (startTodMin + durationMins) >= 1440

        return if (!wrapsOvernight) {
            scheduleDaysMonToSun[todayIndex] && nowTod in startTodMin until endTodMin
        } else {
            (scheduleDaysMonToSun[todayIndex] && nowTod >= startTodMin) ||
                (scheduleDaysMonToSun[yesterdayIndex] && nowTod < endTodMin)
        }
    }

    /**
     * Checks if [nowTod] falls inside ANY of the configured active windows (supporting multiple
     * active periods #340, #255, #217 and day-of-week enablement #316, #312, #76).
     * Returns null if outside all active windows (meaning app is blocked), or remaining ms
     * inside the currently active window.
     */
    fun evaluateActiveWindowsRemainingMs(
        windows: List<TimeWindow>,
        scheduleDaysMonToSun: List<Boolean>?,
        nowMs: Long,
        timeZone: TimeZone = TimeZone.getDefault(),
    ): Long? {
        val validWindows = windows.filter { it.startTodMin != it.endTodMin }
        if (validWindows.isEmpty()) return Long.MAX_VALUE // No active-period restriction

        val cal = Calendar.getInstance(timeZone).apply { timeInMillis = nowMs }
        val todayIndex = (cal.get(Calendar.DAY_OF_WEEK) + 5) % 7
        if (scheduleDaysMonToSun != null && scheduleDaysMonToSun.size == 7 && !scheduleDaysMonToSun[todayIndex]) {
            return null // Blocked all day on disabled weekday (#316, #312)
        }

        val nowTod = cal.get(Calendar.HOUR_OF_DAY) * 60 + cal.get(Calendar.MINUTE)
        var maxRemainingMs: Long? = null

        for (w in validWindows) {
            val isInside = if (w.endTodMin < w.startTodMin) {
                nowTod >= w.startTodMin || nowTod < w.endTodMin
            } else {
                nowTod in w.startTodMin until w.endTodMin
            }
            if (isInside) {
                val endEpoch = nextOccurrenceEpochMs(w.endTodMin, nowMs, timeZone)
                val remaining = maxOf(0L, endEpoch - nowMs)
                if (maxRemainingMs == null || remaining > maxRemainingMs) {
                    maxRemainingMs = remaining
                }
            }
        }
        return maxRemainingMs
    }
}

object DateTimeUtils {

    @Contract(pure = true)
    fun secondsToTimeStr(totalSeconds: Int): String {
        val safeSeconds = maxOf(0, totalSeconds)
        val leftHours = (safeSeconds / 3600)
        val leftMinutes = ((safeSeconds % 3600) / 60)
        val leftSeconds = (safeSeconds % 60)

        val timeStr = StringBuilder()

        if (leftHours > 0) {
            timeStr.append(String.format(Locale.ENGLISH, "%02d", leftHours)).append("h ")
        }

        timeStr.append(String.format(Locale.ENGLISH, "%02d", leftMinutes)).append("m ")
        timeStr.append(String.format(Locale.ENGLISH, "%02d", leftSeconds)).append("s")

        return timeStr.toString()
    }

    @Contract(pure = true)
    fun zeroIndexedDayOfWeek(): Int {
        val javaDayOfWeek = Calendar.getInstance()[Calendar.DAY_OF_WEEK]
        return (javaDayOfWeek + 5) % 7
    }

    @Contract(pure = true)
    fun todToTodayCal(totalMinutes: Int): Calendar {
        val cal = Calendar.getInstance()
        cal[Calendar.HOUR_OF_DAY] = 0
        cal[Calendar.MINUTE] = 0
        cal[Calendar.SECOND] = 0
        cal[Calendar.MILLISECOND] = 0
        cal.add(Calendar.MINUTE, totalMinutes)
        return cal
    }

    fun todayCalToTod(): Int {
        val calendar = Calendar.getInstance()
        return (calendar.get(Calendar.HOUR_OF_DAY) * 60) + calendar.get(Calendar.MINUTE)
    }

    /**
     * DST-safe difference between now and the next occurrence of [futureTod].
     */
    fun todDifferenceFromNow(futureTod: Int): Long {
        val now = System.currentTimeMillis()
        val futureMs = ScheduleEvaluator.nextOccurrenceEpochMs(futureTod, now)
        val diff = futureMs - now
        return if (diff > 0L) diff else 0L
    }

    fun isTimeOutsideTODs(startTod: Int, endTod: Int): Boolean {
        val nowTod = todayCalToTod()

        return if (endTod < startTod) {
            nowTod in endTod until startTod
        } else {
            nowTod !in startTod until endTod
        }
    }

    @Contract(pure = true)
    fun minutesToTimeStr(totalMinutes: Int): String {
        val totalMinutesAbs = abs(totalMinutes)

        return if (totalMinutesAbs > 60) {
            if (totalMinutesAbs % 60 == 0) (totalMinutesAbs / 60).toString() + "h"
            else (totalMinutesAbs / 60).toString() + "h " + totalMinutesAbs % 60 + "m"
        } else {
            totalMinutesAbs.toString() + "m"
        }
    }
}
