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
package com.mindful.android.helpers

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import android.util.Log
import com.mindful.android.generics.SafeServiceConnection
import com.mindful.android.helpers.storage.SharedPrefsHelper
import com.mindful.android.models.BedtimeSchedule
import com.mindful.android.models.NotificationSettings
import com.mindful.android.receivers.alarm.BedtimeRoutineReceiver
import com.mindful.android.receivers.alarm.BedtimeRoutineReceiver.Companion.EXTRA_BEDTIME_SETTINGS_JSON
import com.mindful.android.receivers.alarm.MidnightResetReceiver
import com.mindful.android.receivers.alarm.NotificationBatchReceiver
import com.mindful.android.receivers.alarm.NotificationBatchReceiver.Companion.EXTRA_NOTIFICATION_SETTINGS_JSON
import com.mindful.android.services.tracking.MindfulTrackerService
import com.mindful.android.utils.ScheduleEvaluator
import java.util.Date

/**
 * Helper class for scheduling alarm tasks related to bedtime routines, notification batches,
 * and daily/midnight resets using DST-safe calendar arithmetic (#236, #177, #286, #184, #331).
 */
object AlarmTasksSchedulingHelper {
    private const val TAG = "Mindful.AlarmTasksSchedulingHelper"
    private const val MIDNIGHT_RESET_ALARM_ID = 101
    private const val BEDTIME_ALERT_ALARM_ID = 1021
    private const val BEDTIME_START_ALARM_ID = 1022
    private const val BEDTIME_STOP_ALARM_ID = 1023
    private const val NOTIFICATION_BATCH_ALARM_ID = 103

    /**
     * Schedules the daily reset task (midnight by default, or custom [dayResetTodMinutes] #184/#331)
     * using DST-safe local Calendar arithmetic (#236).
     */
    fun scheduleMidnightResetTask(context: Context, checkBeforeScheduling: Boolean) {
        if (checkBeforeScheduling) {
            val intent =
                Intent(context.applicationContext, MidnightResetReceiver::class.java).setAction(
                    MidnightResetReceiver.ACTION_START_MIDNIGHT_RESET
                )
            val pendingIntent = PendingIntent.getBroadcast(
                context,
                MIDNIGHT_RESET_ALARM_ID,
                intent,
                PendingIntent.FLAG_NO_CREATE or PendingIntent.FLAG_IMMUTABLE
            )

            if (pendingIntent != null) {
                Log.d(TAG, "scheduleMidnightTask: Daily reset task is already scheduled")
                return
            }
        }

        val resetTod = SharedPrefsHelper.getSetDayResetTodMinutes(context, null)
        val nextResetMs = ScheduleEvaluator.nextOccurrenceEpochMs(
            todMinutes = resetTod,
            nowMs = System.currentTimeMillis(),
            extraSeconds = 3,
        )

        scheduleOrUpdateExactAlarmTask(
            context = context,
            receiverClass = MidnightResetReceiver::class.java,
            intentAction = MidnightResetReceiver.ACTION_START_MIDNIGHT_RESET,
            requestCode = MIDNIGHT_RESET_ALARM_ID,
            epochTimeMs = nextResetMs,
        )
        Log.d(
            TAG,
            "scheduleMidnightTask: Daily reset task scheduled for ${Date(nextResetMs)} (resetTod=$resetTod)"
        )
    }

    /**
     * Schedules the bedtime alert, start, and stop tasks using DST-safe calendar calculations (#236, #177).
     * Immediately reconciles active bedtime apps if we are currently inside or outside the schedule.
     */
    fun scheduleBedtimeRoutineTasks(context: Context, jsonBedtimeSettings: String) {
        val bedtimeSchedule = BedtimeSchedule.fromJson(jsonBedtimeSettings)
        val extraMap = mapOf(
            EXTRA_BEDTIME_SETTINGS_JSON to jsonBedtimeSettings
        )

        val nowInMs = System.currentTimeMillis()
        val times = ScheduleEvaluator.computeBedtimeAlarmTimes(
            startTodMin = bedtimeSchedule.scheduleStartTime,
            durationMins = bedtimeSchedule.scheduleDurationInMins,
            nowMs = nowInMs,
        )

        // If alert time is in future
        if (times.alertMs > nowInMs) {
            scheduleOrUpdateExactAlarmTask(
                context = context,
                receiverClass = BedtimeRoutineReceiver::class.java,
                intentAction = BedtimeRoutineReceiver.ACTION_ALERT_BEDTIME,
                epochTimeMs = times.alertMs,
                requestCode = BEDTIME_ALERT_ALARM_ID,
                extraMap = extraMap,
            )
        }

        // Bedtime start task (only schedule in future; if already inside active window, start immediately!)
        val isActiveNow = ScheduleEvaluator.isBedtimeCurrentlyActive(
            startTodMin = bedtimeSchedule.scheduleStartTime,
            durationMins = bedtimeSchedule.scheduleDurationInMins,
            scheduleDaysMonToSun = bedtimeSchedule.scheduleDays,
            nowMs = nowInMs,
        )
        if (times.startMs > nowInMs) {
            scheduleOrUpdateExactAlarmTask(
                context = context,
                receiverClass = BedtimeRoutineReceiver::class.java,
                intentAction = BedtimeRoutineReceiver.ACTION_START_BEDTIME,
                epochTimeMs = times.startMs,
                requestCode = BEDTIME_START_ALARM_ID,
                extraMap = extraMap,
            )
        }

        // Bedtime stop task ALWAYS scheduled at exact calendar end time (#177)
        scheduleOrUpdateExactAlarmTask(
            context = context,
            receiverClass = BedtimeRoutineReceiver::class.java,
            intentAction = BedtimeRoutineReceiver.ACTION_STOP_BEDTIME,
            epochTimeMs = times.endMs,
            requestCode = BEDTIME_STOP_ALARM_ID,
            extraMap = extraMap,
        )

        // Reconcile tracker service immediately on schedule update/reboot (#177)
        Thread {
            val conn = SafeServiceConnection(context.applicationContext, MindfulTrackerService::class.java)
            if (isActiveNow) {
                conn.executeSyncAndUnbind(startIfNotRunning = true) { service ->
                    service.getRestrictionManager.updateBedtimeApps(bedtimeSchedule.distractingApps)
                }
            } else {
                conn.executeSyncAndUnbind(startIfNotRunning = false) { service ->
                    service.getRestrictionManager.updateBedtimeApps(null)
                }
            }
        }.start()

        Log.d(
            TAG, """
                 scheduleBedtimeRoutineTasks: Bedtime tasks scheduled -
                 activeNow: $isActiveNow
                 alert: ${if (times.alertMs > nowInMs) "" else "(skipping) "}${Date(times.alertMs)}
                 start: ${Date(times.startMs)}
                 end: ${Date(times.endMs)}
                 """.trimIndent()
        )
    }

    /**
     * Cancels all scheduled bedtime alarms and reliably clears active bedtime apps (#177).
     */
    fun cancelBedtimeRoutineTasks(context: Context) {
        cancelExactAlarmTask(
            context,
            BedtimeRoutineReceiver::class.java,
            BEDTIME_ALERT_ALARM_ID,
            BedtimeRoutineReceiver.ACTION_ALERT_BEDTIME,
        )
        cancelExactAlarmTask(
            context,
            BedtimeRoutineReceiver::class.java,
            BEDTIME_START_ALARM_ID,
            BedtimeRoutineReceiver.ACTION_START_BEDTIME,
        )
        cancelExactAlarmTask(
            context,
            BedtimeRoutineReceiver::class.java,
            BEDTIME_STOP_ALARM_ID,
            BedtimeRoutineReceiver.ACTION_STOP_BEDTIME,
        )

        // Reliably clear bedtime apps without async unbind race (#177)
        Thread {
            runCatching {
                val conn = SafeServiceConnection(context.applicationContext, MindfulTrackerService::class.java)
                conn.executeSyncAndUnbind(startIfNotRunning = false) { service ->
                    service.getRestrictionManager.updateBedtimeApps(null)
                }
            }
        }.start()
        Log.d(TAG, "cancelBedtimeRoutineTasks: Bedtime routine tasks cancelled successfully")
    }

    /**
     * Schedules next future notification batch using DST-safe calendar arithmetic (#236).
     */
    fun scheduleNotificationBatchTask(context: Context, jsonNotificationSettings: String) {
        val settings = NotificationSettings.fromJson(jsonNotificationSettings)
        if (settings.schedules.isEmpty()) return

        val now = System.currentTimeMillis()
        val nextAlarmTimeMs = settings.schedules
            .map { ScheduleEvaluator.nextOccurrenceEpochMs(it.todMinutes, now) }
            .minOrNull() ?: return

        scheduleOrUpdateExactAlarmTask(
            context = context,
            receiverClass = NotificationBatchReceiver::class.java,
            intentAction = NotificationBatchReceiver.ACTION_PUSH_BATCH,
            requestCode = NOTIFICATION_BATCH_ALARM_ID,
            epochTimeMs = nextAlarmTimeMs,
            extraMap = mapOf(
                EXTRA_NOTIFICATION_SETTINGS_JSON to jsonNotificationSettings
            ),
        )
        Log.d(
            TAG,
            "scheduleNotificationBatchTask: Notification batch scheduled for ${Date(nextAlarmTimeMs)}"
        )
    }

    /**
     * Cancels notification batch schedule task (fixed receiver class bug!).
     */
    fun cancelNotificationBatchTask(context: Context) {
        cancelExactAlarmTask(
            context = context,
            receiverClass = NotificationBatchReceiver::class.java,
            requestCode = NOTIFICATION_BATCH_ALARM_ID,
            action = NotificationBatchReceiver.ACTION_PUSH_BATCH,
        )
        Log.d(TAG, "cancelNotificationBatchTask: Notification batch tasks cancelled successfully")
    }

    private fun scheduleOrUpdateExactAlarmTask(
        context: Context,
        receiverClass: Class<*>,
        intentAction: String,
        requestCode: Int,
        epochTimeMs: Long,
        extraMap: Map<String, String>? = null,
    ) {
        val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val intent = Intent(context.applicationContext, receiverClass).setAction(intentAction)
        extraMap?.forEach { (k, v) -> intent.putExtra(k, v) }

        val pendingIntent = PendingIntent.getBroadcast(
            context,
            requestCode,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            if (alarmManager.canScheduleExactAlarms()) {
                alarmManager.setExactAndAllowWhileIdle(
                    AlarmManager.RTC_WAKEUP,
                    epochTimeMs,
                    pendingIntent
                )
            } else {
                // Graceful fallback to inexact alarm if exact alarm permission is temporarily revoked
                alarmManager.setAndAllowWhileIdle(
                    AlarmManager.RTC_WAKEUP,
                    epochTimeMs,
                    pendingIntent
                )
            }
        } else {
            alarmManager.setExactAndAllowWhileIdle(
                AlarmManager.RTC_WAKEUP,
                epochTimeMs,
                pendingIntent
            )
        }
    }

    private fun cancelExactAlarmTask(
        context: Context,
        receiverClass: Class<*>,
        requestCode: Int,
        action: String,
    ) {
        val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val intent = Intent(context.applicationContext, receiverClass).setAction(action)
        val pendingIntent = PendingIntent.getBroadcast(
            context,
            requestCode,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        alarmManager.cancel(pendingIntent)
    }
}
