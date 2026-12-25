package com.mindful.android.helpers.usages

import android.content.Context
import android.content.SharedPreferences
import android.os.SystemClock
import android.util.Log
import com.mindful.android.helpers.MonotonicClockHelper
import org.json.JSONObject
import java.util.concurrent.ConcurrentHashMap

/**
 * Pure, testable local screen-time tracker driven by Accessibility foreground events
 * and monotonic elapsedRealtime deltas (#203, #249, #339, #89).
 *
 * Screen time is persisted locally per logical day key so:
 * - Uninstalling/reinstalling an app NEVER deducts or resets its daily screen time (#339, #89)
 * - Manual device clock manipulation cannot zero out today's tracked time (#201, #276)
 */
class LocalUsageTracker(
    private val loadDayJson: (dayKey: String) -> String?,
    private val saveDayJson: (dayKey: String, json: String) -> Unit,
    private val pruneOldDays: (keepDayKeys: Set<String>) -> Unit = {},
) {
    companion object {
        private const val MAX_SINGLE_DELTA_MS = 4L * 60L * 60L * 1000L // 4h sanity cap per flush
        private const val FLUSH_INTERVAL_MS = 15_000L
    }

    private val dailyCache = ConcurrentHashMap<String, ConcurrentHashMap<String, Long>>()
    private val uninstalledLabels = ConcurrentHashMap<String, String>()

    @Volatile
    private var activePackage: String? = null

    @Volatile
    private var activeDayKey: String? = null

    @Volatile
    private var activeStartElapsedMs: Long = 0L

    @Volatile
    private var lastDiskFlushElapsedMs: Long = 0L

    private fun getOrLoadDayMap(dayKey: String): ConcurrentHashMap<String, Long> {
        return dailyCache.getOrPut(dayKey) {
            val map = ConcurrentHashMap<String, Long>()
            val raw = loadDayJson(dayKey)
            if (!raw.isNullOrBlank()) {
                runCatching {
                    val obj = JSONObject(raw)
                    val keys = obj.keys()
                    while (keys.hasNext()) {
                        val pkg = keys.next()
                        val ms = obj.optLong(pkg, 0L)
                        if (ms > 0L) map[pkg] = ms
                    }
                }
            }
            map
        }
    }

    @Synchronized
    fun onAppForegrounded(packageName: String, elapsedMs: Long, dayKey: String) {
        if (packageName.isBlank()) return

        flushActiveLocked(elapsedMs, dayKey, forceDiskSave = activePackage != packageName)

        activePackage = packageName
        activeDayKey = dayKey
        activeStartElapsedMs = elapsedMs
    }

    @Synchronized
    fun onScreenOff(elapsedMs: Long, dayKey: String) {
        flushActiveLocked(elapsedMs, dayKey, forceDiskSave = true)
        activePackage = null
        activeDayKey = null
        activeStartElapsedMs = 0L
    }

    @Synchronized
    fun onAppUninstalled(packageName: String, label: String?, elapsedMs: Long, dayKey: String) {
        if (activePackage == packageName) {
            flushActiveLocked(elapsedMs, dayKey, forceDiskSave = true)
            activePackage = null
            activeDayKey = null
            activeStartElapsedMs = 0L
        }
        if (!label.isNullOrBlank()) {
            uninstalledLabels[packageName] = label
        }
        // Intentionally preserve dailyCache[dayKey][packageName] so uninstalling does NOT deduct usage (#339, #89)
    }

    @Synchronized
    fun flushIfDue(elapsedMs: Long, dayKey: String) {
        if (activePackage == null) return
        if (elapsedMs - lastDiskFlushElapsedMs >= FLUSH_INTERVAL_MS) {
            flushActiveLocked(elapsedMs, dayKey, forceDiskSave = true)
            activeStartElapsedMs = elapsedMs
            activeDayKey = dayKey
        }
    }

    @Synchronized
    fun getUsageSecondsForDay(dayKey: String, currentElapsedMs: Long): Map<String, Long> {
        val map = getOrLoadDayMap(dayKey)
        val result = HashMap<String, Long>(map.size + 1)
        for ((pkg, ms) in map) {
            val sec = ms / 1000L
            if (sec > 0L) result[pkg] = sec
        }

        val currentPkg = activePackage
        if (currentPkg != null && activeDayKey == dayKey && currentElapsedMs > activeStartElapsedMs) {
            val deltaMs = minOf(currentElapsedMs - activeStartElapsedMs, MAX_SINGLE_DELTA_MS)
            val totalSec = ((map[currentPkg] ?: 0L) + deltaMs) / 1000L
            if (totalSec > 0L) {
                result[currentPkg] = totalSec
            }
        }
        return result
    }

    fun getUninstalledLabel(packageName: String): String? = uninstalledLabels[packageName]

    private fun flushActiveLocked(elapsedMs: Long, currentDayKey: String, forceDiskSave: Boolean) {
        val prevPkg = activePackage ?: return
        val targetDay = activeDayKey ?: currentDayKey
        if (elapsedMs <= activeStartElapsedMs) return

        val deltaMs = minOf(elapsedMs - activeStartElapsedMs, MAX_SINGLE_DELTA_MS)
        if (deltaMs <= 0L) return

        val dayMap = getOrLoadDayMap(targetDay)
        val updated = (dayMap[prevPkg] ?: 0L) + deltaMs
        dayMap[prevPkg] = updated

        if (forceDiskSave || elapsedMs - lastDiskFlushElapsedMs >= FLUSH_INTERVAL_MS) {
            persistDay(targetDay, dayMap)
            lastDiskFlushElapsedMs = elapsedMs
        }
    }

    private fun persistDay(dayKey: String, dayMap: Map<String, Long>) {
        val obj = JSONObject()
        for ((pkg, ms) in dayMap) {
            if (ms > 0L) obj.put(pkg, ms)
        }
        saveDayJson(dayKey, obj.toString())
    }

    /**
     * Merges locally tracked Accessibility screen time with Android UsageStats screen time,
     * taking the maximum per package so uninstalling/reinstalling never deducts time (#339, #89).
     */
    fun mergeWithUsageStats(
        localSec: Map<String, Long>,
        usageStatsSec: Map<String, Long>,
        excludedApps: Set<String> = emptySet(),
    ): Map<String, Long> {
        val merged = HashMap<String, Long>(localSec.size + usageStatsSec.size)
        val allPackages = HashSet<String>(localSec.keys.size + usageStatsSec.keys.size).apply {
            addAll(localSec.keys)
            addAll(usageStatsSec.keys)
        }
        for (pkg in allPackages) {
            if (pkg in excludedApps) continue
            val value = maxOf(localSec[pkg] ?: 0L, usageStatsSec[pkg] ?: 0L)
            if (value > 0L) merged[pkg] = value
        }
        return merged
    }
}

/**
 * Android SharedPreferences-backed singleton for [LocalUsageTracker].
 */
object LocalUsageStore {
    private const val TAG = "Mindful.LocalUsageStore"
    private const val PREFS_NAME = "LocalScreenTimePrefs"
    private const val KEY_DAY_PREFIX = "day_"
    private const val KEY_LABELS = "app_labels"
    private const val MAX_STORED_DAYS = 45

    @Volatile
    private var tracker: LocalUsageTracker? = null

    @Volatile
    private var prefsRef: SharedPreferences? = null

    private fun getPrefs(context: Context): SharedPreferences {
        return prefsRef ?: synchronized(this) {
            prefsRef ?: context.applicationContext
                .getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                .also { prefsRef = it }
        }
    }

    private fun getTracker(context: Context): LocalUsageTracker {
        return tracker ?: synchronized(this) {
            tracker ?: createTracker(getPrefs(context)).also { tracker = it }
        }
    }

    private fun createTracker(prefs: SharedPreferences): LocalUsageTracker {
        return LocalUsageTracker(
            loadDayJson = { dayKey -> prefs.getString("$KEY_DAY_PREFIX$dayKey", null) },
            saveDayJson = { dayKey, json ->
                prefs.edit().putString("$KEY_DAY_PREFIX$dayKey", json).apply()
                pruneOldKeys(prefs)
            },
        )
    }

    private fun pruneOldKeys(prefs: SharedPreferences) {
        val dayKeys = prefs.all.keys
            .filter { it.startsWith(KEY_DAY_PREFIX) }
            .sorted()
        if (dayKeys.size > MAX_STORED_DAYS) {
            val editor = prefs.edit()
            dayKeys.take(dayKeys.size - MAX_STORED_DAYS).forEach { editor.remove(it) }
            editor.apply()
        }
    }

    fun onAppForegrounded(context: Context, packageName: String, resetTodMinutes: Int = 0) {
        runCatching {
            val dayKey = MonotonicClockHelper.trustedLogicalDayKey(context, resetTodMinutes)
            getTracker(context).onAppForegrounded(packageName, SystemClock.elapsedRealtime(), dayKey)
        }.onFailure { Log.w(TAG, "onAppForegrounded failed", it) }
    }

    fun onScreenOff(context: Context, resetTodMinutes: Int = 0) {
        runCatching {
            val dayKey = MonotonicClockHelper.trustedLogicalDayKey(context, resetTodMinutes)
            getTracker(context).onScreenOff(SystemClock.elapsedRealtime(), dayKey)
        }.onFailure { Log.w(TAG, "onScreenOff failed", it) }
    }

    fun onAppUninstalled(context: Context, packageName: String, resetTodMinutes: Int = 0) {
        runCatching {
            val label = runCatching {
                val pm = context.packageManager
                val appInfo = pm.getApplicationInfo(packageName, 0)
                pm.getApplicationLabel(appInfo).toString()
            }.getOrNull()
            val dayKey = MonotonicClockHelper.trustedLogicalDayKey(context, resetTodMinutes)
            getTracker(context).onAppUninstalled(
                packageName = packageName,
                label = label,
                elapsedMs = SystemClock.elapsedRealtime(),
                dayKey = dayKey,
            )
            if (!label.isNullOrBlank()) {
                val prefs = getPrefs(context)
                val labelsObj = runCatching { JSONObject(prefs.getString(KEY_LABELS, "{}") ?: "{}") }
                    .getOrDefault(JSONObject())
                labelsObj.put(packageName, label)
                prefs.edit().putString(KEY_LABELS, labelsObj.toString()).apply()
            }
        }.onFailure { Log.w(TAG, "onAppUninstalled failed", it) }
    }

    fun getTodayUsageSeconds(context: Context, resetTodMinutes: Int = 0): Map<String, Long> {
        val dayKey = MonotonicClockHelper.trustedLogicalDayKey(context, resetTodMinutes)
        return getTracker(context).getUsageSecondsForDay(dayKey, SystemClock.elapsedRealtime())
    }

    fun getUsageSecondsForEpochDay(
        context: Context,
        startEpochMs: Long,
        resetTodMinutes: Int = 0,
    ): Map<String, Long> {
        val dayKey = MonotonicClockHelper.logicalDayKeyForEpoch(context, startEpochMs, resetTodMinutes)
        return getTracker(context).getUsageSecondsForDay(dayKey, SystemClock.elapsedRealtime())
    }

    fun mergeWithUsageStats(
        context: Context,
        localSec: Map<String, Long>,
        usageStatsSec: Map<String, Long>,
        excludedApps: Set<String> = emptySet(),
    ): Map<String, Long> = getTracker(context).mergeWithUsageStats(localSec, usageStatsSec, excludedApps)
}
