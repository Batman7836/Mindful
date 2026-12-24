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
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import android.util.Log
import androidx.core.app.NotificationCompat
import com.mindful.android.AppConstants
import com.mindful.android.R
import com.mindful.android.generics.SafeServiceConnection
import com.mindful.android.helpers.device.NotificationHelper
import com.mindful.android.helpers.storage.DriftDbHelper
import com.mindful.android.helpers.storage.SharedPrefsHelper
import com.mindful.android.receivers.alarm.ProductivityReminderReceiver
import com.mindful.android.services.tracking.MindfulTrackerService
import com.mindful.android.utils.AppUtils
import com.mindful.android.utils.Utils
import org.json.JSONArray
import org.json.JSONObject
import java.util.Calendar

/**
 * Coordinates exact-alarm scheduling, persistent/nag notifications, and
 * Complete-to-Unlock app blocking for Productivity Habits and Tasks.
 */
object ProductivityEnforcementHelper {
    private const val TAG = "Mindful.ProductivityEnforcementHelper"

    const val KIND_HABIT = "habit"
    const val KIND_TASK = "task"

    private const val REQ_HABIT_BASE = 50000
    private const val REQ_HABIT_NAG_BASE = 60000
    private const val REQ_TASK_BASE = 70000
    private const val REQ_TASK_NAG_BASE = 80000
    private const val REQ_ACTION_DONE_OFFSET = 100000
    private const val REQ_ACTION_SNOOZE_OFFSET = 200000

    data class HabitScheduleItem(
        val id: Int,
        val title: String,
        val reminderMinutes: Int?,
        val reminderDays: List<Boolean>,
        val nagEnabled: Boolean,
        val nagIntervalMins: Int,
        val enforceBlocking: Boolean,
        val blockedApps: List<String>,
        val completedToday: Boolean,
    )

    data class TaskScheduleItem(
        val id: Int,
        val title: String,
        val dueDateMs: Long?,
        val reminderMinutes: Int?,
        val nagEnabled: Boolean,
        val nagIntervalMins: Int,
        val enforceBlocking: Boolean,
        val blockedApps: List<String>,
        val isCompleted: Boolean,
    )

    fun notificationIdFor(kind: String, id: Int): Int =
        if (kind == KIND_HABIT) AppConstants.PRODUCTIVITY_HABIT_NOTIFICATION_ID_BASE + id
        else AppConstants.PRODUCTIVITY_TASK_NOTIFICATION_ID_BASE + id

    private fun mainRequestCodeFor(kind: String, id: Int): Int =
        if (kind == KIND_HABIT) REQ_HABIT_BASE + id else REQ_TASK_BASE + id

    private fun nagRequestCodeFor(kind: String, id: Int): Int =
        if (kind == KIND_HABIT) REQ_HABIT_NAG_BASE + id else REQ_TASK_NAG_BASE + id

    /**
     * Persists the latest schedule snapshot from Flutter, cancels removed/completed alarms,
     * schedules upcoming exact alarms, and reconciles active app locks.
     */
    fun syncFromFlutter(context: Context, schedulesJson: String) {
        try {
            val previousJson = SharedPrefsHelper.getSetProductivitySchedulesJson(context, null)
            val (prevHabits, prevTasks) = parseSchedules(previousJson)
            SharedPrefsHelper.getSetProductivitySchedulesJson(context, schedulesJson)
            val (newHabits, newTasks) = parseSchedules(schedulesJson)

            // Cancel alarms & notifications for removed items
            val newHabitIds = newHabits.map { it.id }.toSet()
            prevHabits.filter { it.id !in newHabitIds }.forEach {
                cancelAllForItem(context, KIND_HABIT, it.id)
            }
            val newTaskIds = newTasks.map { it.id }.toSet()
            prevTasks.filter { it.id !in newTaskIds }.forEach {
                cancelAllForItem(context, KIND_TASK, it.id)
            }

            reconcileItems(context, newHabits, newTasks, checkDbCompletion = false)
        } catch (e: Exception) {
            Log.e(TAG, "syncFromFlutter: Failed to sync productivity schedules", e)
            SharedPrefsHelper.insertCrashLogToPrefs(context, e)
        }
    }

    /**
     * Re-evaluates saved schedules against live SQLite completion state.
     * Used on device boot, midnight reset, and after notification actions.
     */
    fun reconcileFromDisk(context: Context) {
        try {
            val json = SharedPrefsHelper.getSetProductivitySchedulesJson(context, null)
            val (habits, tasks) = parseSchedules(json)
            reconcileItems(context, habits, tasks, checkDbCompletion = true)
        } catch (e: Exception) {
            Log.e(TAG, "reconcileFromDisk: Failed to reconcile productivity schedules", e)
            SharedPrefsHelper.insertCrashLogToPrefs(context, e)
        }
    }

    /**
     * Called by [ProductivityReminderReceiver] when a scheduled reminder or nag fires.
     */
    fun handleReminderFire(context: Context, kind: String, id: Int, isNag: Boolean) {
        try {
            NotificationHelper.registerNotificationChannels(context.applicationContext)
            val json = SharedPrefsHelper.getSetProductivitySchedulesJson(context, null)
            val (habits, tasks) = parseSchedules(json)

            if (kind == KIND_HABIT) {
                val habit = habits.firstOrNull { it.id == id }
                if (habit == null || DriftDbHelper.isHabitCompletedToday(context, id)) {
                    cancelAllForItem(context, KIND_HABIT, id)
                    reconcileItems(context, habits, tasks, checkDbCompletion = true)
                    return
                }

                postReminderNotification(
                    context = context,
                    kind = KIND_HABIT,
                    id = habit.id,
                    title = habit.title,
                    isOngoing = habit.nagEnabled,
                    isBlocking = habit.enforceBlocking && habit.blockedApps.isNotEmpty(),
                )

                if (habit.nagEnabled) {
                    val intervalMs = habit.nagIntervalMins.coerceAtLeast(5) * 60_000L
                    scheduleAlarm(
                        context = context,
                        kind = KIND_HABIT,
                        id = habit.id,
                        requestCode = nagRequestCodeFor(KIND_HABIT, habit.id),
                        triggerAtMs = System.currentTimeMillis() + intervalMs,
                        isNag = true,
                    )
                }

                // Reconcile so app blocking activates immediately & next day's alarm is scheduled
                reconcileItems(context, habits, tasks, checkDbCompletion = true)
            } else {
                val task = tasks.firstOrNull { it.id == id }
                if (task == null || DriftDbHelper.isTaskCompleted(context, id)) {
                    cancelAllForItem(context, KIND_TASK, id)
                    reconcileItems(context, habits, tasks, checkDbCompletion = true)
                    return
                }

                postReminderNotification(
                    context = context,
                    kind = KIND_TASK,
                    id = task.id,
                    title = task.title,
                    isOngoing = task.nagEnabled,
                    isBlocking = task.enforceBlocking && task.blockedApps.isNotEmpty(),
                )

                if (task.nagEnabled) {
                    val intervalMs = task.nagIntervalMins.coerceAtLeast(5) * 60_000L
                    scheduleAlarm(
                        context = context,
                        kind = KIND_TASK,
                        id = task.id,
                        requestCode = nagRequestCodeFor(KIND_TASK, task.id),
                        triggerAtMs = System.currentTimeMillis() + intervalMs,
                        isNag = true,
                    )
                }

                reconcileItems(context, habits, tasks, checkDbCompletion = true)
            }
        } catch (e: Exception) {
            Log.e(TAG, "handleReminderFire: Error for $kind#$id (isNag=$isNag)", e)
            SharedPrefsHelper.insertCrashLogToPrefs(context, e)
        }
    }

    /**
     * Marks a habit or task completed directly in SQLite, cancels its notification/alarms,
     * and unlocks any blocked apps immediately.
     */
    fun handleMarkDone(context: Context, kind: String, id: Int) {
        try {
            if (kind == KIND_HABIT) {
                DriftDbHelper.markHabitDoneToday(context, id)
            } else {
                DriftDbHelper.markTaskCompleted(context, id)
            }
            cancelNotification(context, kind, id)
            cancelAlarm(context, nagRequestCodeFor(kind, id))
            reconcileFromDisk(context)
        } catch (e: Exception) {
            Log.e(TAG, "handleMarkDone: Error for $kind#$id", e)
            SharedPrefsHelper.insertCrashLogToPrefs(context, e)
        }
    }

    /**
     * Dismisses the notification and schedules a 15-minute snooze reminder
     * while preserving any active app blocking.
     */
    fun handleSnooze(context: Context, kind: String, id: Int, snoozeMinutes: Int = 15) {
        try {
            cancelNotification(context, kind, id)
            val triggerAt = System.currentTimeMillis() + snoozeMinutes * 60_000L
            scheduleAlarm(
                context = context,
                kind = kind,
                id = id,
                requestCode = nagRequestCodeFor(kind, id),
                triggerAtMs = triggerAt,
                isNag = true,
            )
            Log.d(TAG, "handleSnooze: Snoozed $kind#$id for ${snoozeMinutes}m")
        } catch (e: Exception) {
            Log.e(TAG, "handleSnooze: Error for $kind#$id", e)
            SharedPrefsHelper.insertCrashLogToPrefs(context, e)
        }
    }

    private fun reconcileItems(
        context: Context,
        habits: List<HabitScheduleItem>,
        tasks: List<TaskScheduleItem>,
        checkDbCompletion: Boolean,
    ) {
        val nowMs = System.currentTimeMillis()
        val nowCal = Calendar.getInstance()
        val todayIndex = calendarDayToMondayIndex(nowCal.get(Calendar.DAY_OF_WEEK))
        val activeBlockedApps = LinkedHashMap<String, Pair<String, String>>()

        // 1. Habits
        for (habit in habits) {
            val completedToday = if (checkDbCompletion) {
                DriftDbHelper.isHabitCompletedToday(context, habit.id)
            } else {
                habit.completedToday
            }

            if (completedToday) {
                cancelNotification(context, KIND_HABIT, habit.id)
                cancelAlarm(context, nagRequestCodeFor(KIND_HABIT, habit.id))
            }

            val days = if (habit.reminderDays.size == 7) habit.reminderDays
            else List(7) { true }
            val isScheduledToday = days[todayIndex]

            if (habit.reminderMinutes != null) {
                val todayTriggerMs = todayAtMinutesMs(habit.reminderMinutes)
                val isDueNow = isScheduledToday && !completedToday && nowMs >= todayTriggerMs

                if (isDueNow && habit.enforceBlocking && habit.blockedApps.isNotEmpty()) {
                    for (pkg in habit.blockedApps) {
                        activeBlockedApps.putIfAbsent(pkg, habit.title to "/habits")
                    }
                }

                // Schedule next upcoming main reminder alarm
                val nextTriggerMs = findNextHabitTriggerMs(
                    reminderMinutes = habit.reminderMinutes,
                    days = days,
                    nowMs = nowMs,
                    skipToday = completedToday || nowMs >= todayTriggerMs,
                )
                if (nextTriggerMs != null) {
                    scheduleAlarm(
                        context = context,
                        kind = KIND_HABIT,
                        id = habit.id,
                        requestCode = mainRequestCodeFor(KIND_HABIT, habit.id),
                        triggerAtMs = nextTriggerMs,
                        isNag = false,
                    )
                } else {
                    cancelAlarm(context, mainRequestCodeFor(KIND_HABIT, habit.id))
                }
            } else {
                // No specific reminder time, but if enforceBlocking is enabled, lock until done today
                cancelAlarm(context, mainRequestCodeFor(KIND_HABIT, habit.id))
                cancelAlarm(context, nagRequestCodeFor(KIND_HABIT, habit.id))
                if (isScheduledToday && !completedToday && habit.enforceBlocking && habit.blockedApps.isNotEmpty()) {
                    for (pkg in habit.blockedApps) {
                        activeBlockedApps.putIfAbsent(pkg, habit.title to "/habits")
                    }
                }
            }
        }

        // 2. Tasks
        for (task in tasks) {
            val completed = if (checkDbCompletion) {
                DriftDbHelper.isTaskCompleted(context, task.id)
            } else {
                task.isCompleted
            }

            if (completed) {
                cancelAllForItem(context, KIND_TASK, task.id)
                continue
            }

            val triggerMs = computeTaskTriggerMs(task.dueDateMs, task.reminderMinutes)
            if (triggerMs != null) {
                if (nowMs >= triggerMs) {
                    // Task is currently due
                    cancelAlarm(context, mainRequestCodeFor(KIND_TASK, task.id))
                    if (task.enforceBlocking && task.blockedApps.isNotEmpty()) {
                        for (pkg in task.blockedApps) {
                            activeBlockedApps.putIfAbsent(pkg, task.title to "/tasks")
                        }
                    }
                } else {
                    scheduleAlarm(
                        context = context,
                        kind = KIND_TASK,
                        id = task.id,
                        requestCode = mainRequestCodeFor(KIND_TASK, task.id),
                        triggerAtMs = triggerMs,
                        isNag = false,
                    )
                }
            } else {
                cancelAlarm(context, mainRequestCodeFor(KIND_TASK, task.id))
                cancelAlarm(context, nagRequestCodeFor(KIND_TASK, task.id))
                if (task.enforceBlocking && task.blockedApps.isNotEmpty()) {
                    for (pkg in task.blockedApps) {
                        activeBlockedApps.putIfAbsent(pkg, task.title to "/tasks")
                    }
                }
            }
        }

        // 3. Push active app locks to MindfulTrackerService
        pushBlockedAppsToTracker(context, activeBlockedApps)
    }

    private fun pushBlockedAppsToTracker(
        context: Context,
        blockedApps: Map<String, Pair<String, String>>,
    ) {
        val isTrackerRunning = Utils.isServiceRunning(context, MindfulTrackerService::class.java)
        if (!isTrackerRunning && blockedApps.isEmpty()) return

        val conn = SafeServiceConnection(
            context = context.applicationContext,
            serviceClass = MindfulTrackerService::class.java,
        )
        conn.setOnConnectedCallback { service ->
            service.getRestrictionManager.updateProductivityApps(blockedApps)
            conn.unBindService()
        }
        if (blockedApps.isNotEmpty()) {
            conn.startAndBind()
        } else {
            conn.bindService()
        }
    }

    private fun postReminderNotification(
        context: Context,
        kind: String,
        id: Int,
        title: String,
        isOngoing: Boolean,
        isBlocking: Boolean,
    ) {
        val notifId = notificationIdFor(kind, id)
        val route = if (kind == KIND_HABIT) "/habits" else "/tasks"
        val bodyRes = when {
            kind == KIND_HABIT && isBlocking -> R.string.productivity_reminder_habit_blocking_body
            kind == KIND_HABIT -> R.string.productivity_reminder_habit_body
            isBlocking -> R.string.productivity_reminder_task_blocking_body
            else -> R.string.productivity_reminder_task_body
        }

        val openPendingIntent = AppUtils.getPendingIntentForMindfulUri(
            context,
            "com.mindful.android://open$route",
        )

        val markDoneIntent = Intent(context, ProductivityReminderReceiver::class.java).apply {
            action = ProductivityReminderReceiver.ACTION_MARK_DONE
            putExtra(ProductivityReminderReceiver.EXTRA_KIND, kind)
            putExtra(ProductivityReminderReceiver.EXTRA_ITEM_ID, id)
        }
        val markDonePendingIntent = PendingIntent.getBroadcast(
            context,
            REQ_ACTION_DONE_OFFSET + notifId,
            markDoneIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        val snoozeIntent = Intent(context, ProductivityReminderReceiver::class.java).apply {
            action = ProductivityReminderReceiver.ACTION_SNOOZE
            putExtra(ProductivityReminderReceiver.EXTRA_KIND, kind)
            putExtra(ProductivityReminderReceiver.EXTRA_ITEM_ID, id)
        }
        val snoozePendingIntent = PendingIntent.getBroadcast(
            context,
            REQ_ACTION_SNOOZE_OFFSET + notifId,
            snoozeIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        val notification = NotificationCompat.Builder(context, NotificationHelper.PRODUCTIVITY_CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_mindful_notification)
            .setContentTitle(title)
            .setContentText(context.getString(bodyRes))
            .setStyle(NotificationCompat.BigTextStyle().bigText(context.getString(bodyRes)))
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .setCategory(NotificationCompat.CATEGORY_REMINDER)
            .setOngoing(isOngoing)
            .setAutoCancel(!isOngoing)
            .setContentIntent(openPendingIntent)
            .addAction(
                0,
                context.getString(R.string.productivity_action_mark_done),
                markDonePendingIntent,
            )
            .addAction(
                0,
                context.getString(R.string.productivity_action_snooze),
                snoozePendingIntent,
            )
            .build()

        val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        nm.notify(notifId, notification)
    }

    private fun scheduleAlarm(
        context: Context,
        kind: String,
        id: Int,
        requestCode: Int,
        triggerAtMs: Long,
        isNag: Boolean,
    ) {
        val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val intent = Intent(context.applicationContext, ProductivityReminderReceiver::class.java).apply {
            action = ProductivityReminderReceiver.ACTION_REMINDER_FIRE
            putExtra(ProductivityReminderReceiver.EXTRA_KIND, kind)
            putExtra(ProductivityReminderReceiver.EXTRA_ITEM_ID, id)
            putExtra(ProductivityReminderReceiver.EXTRA_IS_NAG, isNag)
        }
        val pendingIntent = PendingIntent.getBroadcast(
            context.applicationContext,
            requestCode,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        val canUseExact = Build.VERSION.SDK_INT < Build.VERSION_CODES.S ||
                alarmManager.canScheduleExactAlarms()
        if (canUseExact) {
            alarmManager.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerAtMs, pendingIntent)
        } else {
            alarmManager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerAtMs, pendingIntent)
        }
    }

    private fun cancelAlarm(context: Context, requestCode: Int) {
        val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val intent = Intent(context.applicationContext, ProductivityReminderReceiver::class.java).apply {
            action = ProductivityReminderReceiver.ACTION_REMINDER_FIRE
        }
        val pendingIntent = PendingIntent.getBroadcast(
            context.applicationContext,
            requestCode,
            intent,
            PendingIntent.FLAG_NO_CREATE or PendingIntent.FLAG_IMMUTABLE,
        )
        if (pendingIntent != null) {
            alarmManager.cancel(pendingIntent)
            pendingIntent.cancel()
        }
    }

    private fun cancelNotification(context: Context, kind: String, id: Int) {
        val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        nm.cancel(notificationIdFor(kind, id))
    }

    private fun cancelAllForItem(context: Context, kind: String, id: Int) {
        cancelAlarm(context, mainRequestCodeFor(kind, id))
        cancelAlarm(context, nagRequestCodeFor(kind, id))
        cancelNotification(context, kind, id)
    }

    private fun todayAtMinutesMs(minutesFromMidnight: Int): Long {
        val cal = Calendar.getInstance().apply {
            set(Calendar.HOUR_OF_DAY, minutesFromMidnight / 60)
            set(Calendar.MINUTE, minutesFromMidnight % 60)
            set(Calendar.SECOND, 0)
            set(Calendar.MILLISECOND, 0)
        }
        return cal.timeInMillis
    }

    private fun findNextHabitTriggerMs(
        reminderMinutes: Int,
        days: List<Boolean>,
        nowMs: Long,
        skipToday: Boolean,
    ): Long? {
        if (days.none { it }) return null
        val startOffset = if (skipToday) 1 else 0
        for (offset in startOffset..7) {
            val cal = Calendar.getInstance().apply {
                add(Calendar.DATE, offset)
                set(Calendar.HOUR_OF_DAY, reminderMinutes / 60)
                set(Calendar.MINUTE, reminderMinutes % 60)
                set(Calendar.SECOND, 0)
                set(Calendar.MILLISECOND, 0)
            }
            val dayIdx = calendarDayToMondayIndex(cal.get(Calendar.DAY_OF_WEEK))
            if (days[dayIdx] && cal.timeInMillis > nowMs) {
                return cal.timeInMillis
            }
        }
        return null
    }

    private fun computeTaskTriggerMs(dueDateMs: Long?, reminderMinutes: Int?): Long? {
        if (dueDateMs == null && reminderMinutes == null) return null
        val cal = Calendar.getInstance().apply {
            if (dueDateMs != null) {
                timeInMillis = dueDateMs
            }
            val mins = reminderMinutes ?: 0
            set(Calendar.HOUR_OF_DAY, mins / 60)
            set(Calendar.MINUTE, mins % 60)
            set(Calendar.SECOND, 0)
            set(Calendar.MILLISECOND, 0)
        }
        return cal.timeInMillis
    }

    private fun calendarDayToMondayIndex(calDayOfWeek: Int): Int = when (calDayOfWeek) {
        Calendar.MONDAY -> 0
        Calendar.TUESDAY -> 1
        Calendar.WEDNESDAY -> 2
        Calendar.THURSDAY -> 3
        Calendar.FRIDAY -> 4
        Calendar.SATURDAY -> 5
        Calendar.SUNDAY -> 6
        else -> 0
    }

    private fun parseSchedules(json: String): Pair<List<HabitScheduleItem>, List<TaskScheduleItem>> {
        if (json.isBlank() || json == "{}") return emptyList<HabitScheduleItem>() to emptyList()
        val root = JSONObject(json)
        val habitsList = mutableListOf<HabitScheduleItem>()
        val tasksList = mutableListOf<TaskScheduleItem>()

        val habitsArr = root.optJSONArray("habits") ?: JSONArray()
        for (i in 0 until habitsArr.length()) {
            val obj = habitsArr.optJSONObject(i) ?: continue
            val daysArr = obj.optJSONArray("reminderDays")
            val days = if (daysArr != null && daysArr.length() == 7) {
                List(7) { idx -> daysArr.optBoolean(idx, true) }
            } else {
                List(7) { true }
            }
            val appsArr = obj.optJSONArray("blockedApps") ?: JSONArray()
            val apps = List(appsArr.length()) { idx -> appsArr.optString(idx) }.filter { it.isNotBlank() }

            habitsList.add(
                HabitScheduleItem(
                    id = obj.optInt("id"),
                    title = obj.optString("title"),
                    reminderMinutes = if (obj.isNull("reminderMinutes")) null else obj.optInt("reminderMinutes"),
                    reminderDays = days,
                    nagEnabled = obj.optBoolean("nagEnabled", false),
                    nagIntervalMins = obj.optInt("nagIntervalMins", 15),
                    enforceBlocking = obj.optBoolean("enforceBlocking", false),
                    blockedApps = apps,
                    completedToday = obj.optBoolean("completedToday", false),
                )
            )
        }

        val tasksArr = root.optJSONArray("tasks") ?: JSONArray()
        for (i in 0 until tasksArr.length()) {
            val obj = tasksArr.optJSONObject(i) ?: continue
            val appsArr = obj.optJSONArray("blockedApps") ?: JSONArray()
            val apps = List(appsArr.length()) { idx -> appsArr.optString(idx) }.filter { it.isNotBlank() }

            tasksList.add(
                TaskScheduleItem(
                    id = obj.optInt("id"),
                    title = obj.optString("title"),
                    dueDateMs = if (obj.isNull("dueDateMs")) null else obj.optLong("dueDateMs"),
                    reminderMinutes = if (obj.isNull("reminderMinutes")) null else obj.optInt("reminderMinutes"),
                    nagEnabled = obj.optBoolean("nagEnabled", false),
                    nagIntervalMins = obj.optInt("nagIntervalMins", 15),
                    enforceBlocking = obj.optBoolean("enforceBlocking", false),
                    blockedApps = apps,
                    isCompleted = obj.optBoolean("isCompleted", false),
                )
            )
        }

        return habitsList to tasksList
    }
}
