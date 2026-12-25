package com.mindful.android.utils

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.util.Calendar
import java.util.TimeZone

class ScheduleAndDstTest {

    @Test
    fun dstFallBackKeepsLocalBedtimeAt2230InEuropeBerlin() {
        // #236: Germany switches from CEST (+02:00) to CET (+01:00) on Sun Oct 25, 2026 at 03:00 -> 02:00
        val berlin = TimeZone.getTimeZone("Europe/Berlin")
        val beforeDst = Calendar.getInstance(berlin).apply {
            set(2026, Calendar.OCTOBER, 24, 23, 45, 0) // Sat Oct 24 23:45 CEST
            set(Calendar.MILLISECOND, 0)
        }
        // Bedtime 22:30 for 30 min (ended at 23:00 Sat) -> next start MUST be 22:30 Sun CET (NOT 21:30!)
        val times = ScheduleEvaluator.computeBedtimeAlarmTimes(
            startTodMin = 22 * 60 + 30,
            durationMins = 30,
            nowMs = beforeDst.timeInMillis,
            timeZone = berlin,
        )
        val scheduledStart = Calendar.getInstance(berlin).apply { timeInMillis = times.startMs }
        assertEquals(2026, scheduledStart.get(Calendar.YEAR))
        assertEquals(Calendar.OCTOBER, scheduledStart.get(Calendar.MONTH))
        assertEquals(25, scheduledStart.get(Calendar.DAY_OF_MONTH))
        assertEquals(22, scheduledStart.get(Calendar.HOUR_OF_DAY))
        assertEquals(30, scheduledStart.get(Calendar.MINUTE))
    }

    @Test
    fun bedtimeOvernightSaturdayToSundayEndsProperlyWhenSundayDisabled() {
        // #177: Bedtime 23:00 - 07:30 (510 mins), Mon(0)=false, Tue..Sat=true, Sun(6)=false
        val days = listOf(false, true, true, true, true, true, false)
        val utc = TimeZone.getTimeZone("UTC")

        // Sunday 06:00 AM -> still inside Saturday night's bedtime (active = true)
        val sun6am = Calendar.getInstance(utc).apply {
            set(2026, Calendar.JANUARY, 18, 6, 0, 0) // Sunday Jan 18, 2026
            set(Calendar.MILLISECOND, 0)
        }
        assertTrue(
            ScheduleEvaluator.isBedtimeCurrentlyActive(23 * 60, 510, days, sun6am.timeInMillis, utc)
        )

        // Sunday 09:00 AM -> past 07:30 AM end time AND Sunday is disabled -> MUST be false (#177)!
        val sun9am = Calendar.getInstance(utc).apply {
            set(2026, Calendar.JANUARY, 18, 9, 0, 0)
            set(Calendar.MILLISECOND, 0)
        }
        assertFalse(
            ScheduleEvaluator.isBedtimeCurrentlyActive(23 * 60, 510, days, sun9am.timeInMillis, utc)
        )
    }

    @Test
    fun multipleActivePeriodsAndWeekdayRulesEvaluateAccurately() {
        // #340, #255, #217, #316, #312: Allowed 07:00-09:00 and 17:00-22:00 on Mon-Fri only
        val windows = listOf(
            ScheduleEvaluator.TimeWindow(7 * 60, 9 * 60),
            ScheduleEvaluator.TimeWindow(17 * 60, 22 * 60),
        )
        val weekdaysOnly = listOf(true, true, true, true, true, false, false)
        val utc = TimeZone.getTimeZone("UTC")

        // Monday 08:00 -> inside morning window (60 min remaining)
        val mon8am = Calendar.getInstance(utc).apply {
            set(2026, Calendar.JANUARY, 19, 8, 0, 0) // Monday
            set(Calendar.MILLISECOND, 0)
        }
        val remMorning = ScheduleEvaluator.evaluateActiveWindowsRemainingMs(windows, weekdaysOnly, mon8am.timeInMillis, utc)
        assertNotNull(remMorning)
        assertEquals(60 * 60 * 1000L, remMorning)

        // Monday 12:00 -> outside both windows -> null (blocked)
        val monNoon = Calendar.getInstance(utc).apply {
            set(2026, Calendar.JANUARY, 19, 12, 0, 0)
            set(Calendar.MILLISECOND, 0)
        }
        assertNull(ScheduleEvaluator.evaluateActiveWindowsRemainingMs(windows, weekdaysOnly, monNoon.timeInMillis, utc))

        // Monday 19:00 -> inside evening window
        val mon7pm = Calendar.getInstance(utc).apply {
            set(2026, Calendar.JANUARY, 19, 19, 0, 0)
            set(Calendar.MILLISECOND, 0)
        }
        assertNotNull(ScheduleEvaluator.evaluateActiveWindowsRemainingMs(windows, weekdaysOnly, mon7pm.timeInMillis, utc))

        // Saturday 08:00 -> weekend disabled -> null (blocked all day)
        val sat8am = Calendar.getInstance(utc).apply {
            set(2026, Calendar.JANUARY, 24, 8, 0, 0) // Saturday
            set(Calendar.MILLISECOND, 0)
        }
        assertNull(ScheduleEvaluator.evaluateActiveWindowsRemainingMs(windows, weekdaysOnly, sat8am.timeInMillis, utc))
    }
}
