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

import android.content.Context
import android.os.SystemClock
import android.provider.Settings
import java.util.Calendar
import java.util.Locale
import java.util.TimeZone
import kotlin.math.abs

/**
 * Pure, testable monotonic clock anchor engine that resists manual device clock manipulation
 * (e.g. rolling the system clock forward to finish Focus Mode or setting it to 12:00 AM
 * to bypass Invincible Mode / Tamper Protection).
 */
class MonotonicClockEngine(
    private val wallClockMs: () -> Long,
    private val elapsedRealtimeMs: () -> Long,
    private val bootCountProvider: () -> Int,
    private val isAutoTimeEnabled: () -> Boolean,
    private val loadAnchor: () -> AnchorState?,
    private val saveAnchor: (AnchorState) -> Unit,
) {
    data class AnchorState(
        val anchorWallMs: Long,
        val anchorElapsedMs: Long,
        val bootCount: Int,
        val lastTrustedWallMs: Long,
        val tampered: Boolean = false,
    )

    data class TimeSnapshot(
        val trustedWallMs: Long,
        val systemWallMs: Long,
        val elapsedRealtimeMs: Long,
        val isClockTampered: Boolean,
        val driftMs: Long,
    )

    companion object {
        // Tolerance for normal NTP drift or minor adjustments (5 minutes)
        const val DRIFT_TOLERANCE_MS: Long = 5 * 60 * 1000L
        // Maximum backward jump allowed even across reboots when auto-time is off
        const val MAX_BACKWARD_BOOT_DRIFT_MS: Long = 2 * 60 * 1000L
    }

    @Synchronized
    fun snapshot(): TimeSnapshot {
        val nowWall = wallClockMs()
        val nowElapsed = elapsedRealtimeMs()
        val bootCount = bootCountProvider()
        val autoTime = isAutoTimeEnabled()
        val existing = loadAnchor()

        if (existing == null) {
            val initial = AnchorState(
                anchorWallMs = nowWall,
                anchorElapsedMs = nowElapsed,
                bootCount = bootCount,
                lastTrustedWallMs = nowWall,
                tampered = false,
            )
            saveAnchor(initial)
            return TimeSnapshot(
                trustedWallMs = nowWall,
                systemWallMs = nowWall,
                elapsedRealtimeMs = nowElapsed,
                isClockTampered = false,
                driftMs = 0L,
            )
        }

        // Same boot session: monotonic elapsedRealtime is authoritative
        if (bootCount == existing.bootCount && nowElapsed >= existing.anchorElapsedMs) {
            val deltaElapsed = nowElapsed - existing.anchorElapsedMs
            val trustedWall = existing.anchorWallMs + deltaElapsed
            val drift = nowWall - trustedWall
            val absDrift = abs(drift)

            // If user turned off automatic time or jumped clock by more than tolerance, flag tamper
            val tampered = absDrift > DRIFT_TOLERANCE_MS && !autoTime

            // If auto-time is enabled and NTP corrected the clock cleanly, re-anchor
            val effectiveTrusted = if (autoTime && absDrift > DRIFT_TOLERANCE_MS) {
                val reAnchored = AnchorState(
                    anchorWallMs = nowWall,
                    anchorElapsedMs = nowElapsed,
                    bootCount = bootCount,
                    lastTrustedWallMs = maxOf(nowWall, existing.lastTrustedWallMs),
                    tampered = false,
                )
                saveAnchor(reAnchored)
                nowWall
            } else {
                if (existing.tampered != tampered || trustedWall - existing.lastTrustedWallMs >= 60_000L) {
                    saveAnchor(
                        existing.copy(
                            lastTrustedWallMs = maxOf(trustedWall, existing.lastTrustedWallMs),
                            tampered = tampered,
                        )
                    )
                }
                trustedWall
            }

            return TimeSnapshot(
                trustedWallMs = effectiveTrusted,
                systemWallMs = nowWall,
                elapsedRealtimeMs = nowElapsed,
                isClockTampered = tampered,
                driftMs = drift,
            )
        }

        // Device rebooted (or elapsedRealtime reset): prevent rolling wall-clock backwards
        val minAllowedWall = existing.lastTrustedWallMs - MAX_BACKWARD_BOOT_DRIFT_MS
        val tamperedOnBoot = !autoTime && nowWall < minAllowedWall
        val effectiveWall = if (tamperedOnBoot) {
            existing.lastTrustedWallMs + nowElapsed
        } else {
            nowWall
        }

        val rebootAnchor = AnchorState(
            anchorWallMs = effectiveWall - nowElapsed,
            anchorElapsedMs = 0L,
            bootCount = bootCount,
            lastTrustedWallMs = maxOf(effectiveWall, existing.lastTrustedWallMs),
            tampered = tamperedOnBoot,
        )
        saveAnchor(rebootAnchor)

        return TimeSnapshot(
            trustedWallMs = effectiveWall,
            systemWallMs = nowWall,
            elapsedRealtimeMs = nowElapsed,
            isClockTampered = tamperedOnBoot,
            driftMs = nowWall - effectiveWall,
        )
    }

    /**
     * Returns trusted Time-of-Day in minutes from midnight (0..1439) in the given time zone.
     */
    fun trustedTodMinutes(timeZone: TimeZone = TimeZone.getDefault()): Int {
        val cal = Calendar.getInstance(timeZone).apply {
            timeInMillis = snapshot().trustedWallMs
        }
        return cal.get(Calendar.HOUR_OF_DAY) * 60 + cal.get(Calendar.MINUTE)
    }

    /**
     * Returns a logical day key (YYYY-MM-DD) accounting for an optional custom day reset
     * time-of-day in minutes (e.g., 180 for 03:00 AM).
     */
    fun trustedLogicalDayKey(
        resetTodMinutes: Int = 0,
        timeZone: TimeZone = TimeZone.getDefault(),
    ): String {
        val snap = snapshot()
        return logicalDayKeyForEpoch(snap.trustedWallMs, resetTodMinutes, timeZone)
    }

    fun logicalDayKeyForEpoch(
        epochMs: Long,
        resetTodMinutes: Int = 0,
        timeZone: TimeZone = TimeZone.getDefault(),
    ): String {
        val cal = Calendar.getInstance(timeZone).apply {
            timeInMillis = epochMs
        }
        val currentTod = cal.get(Calendar.HOUR_OF_DAY) * 60 + cal.get(Calendar.MINUTE)
        if (resetTodMinutes > 0 && currentTod < resetTodMinutes) {
            cal.add(Calendar.DAY_OF_YEAR, -1)
        }
        return String.format(
            Locale.ENGLISH,
            "%04d-%02d-%02d",
            cal.get(Calendar.YEAR),
            cal.get(Calendar.MONTH) + 1,
            cal.get(Calendar.DAY_OF_MONTH),
        )
    }
}

/**
 * Android singleton wrapper around [MonotonicClockEngine] backed by SharedPreferences
 * and [SystemClock.elapsedRealtime].
 */
object MonotonicClockHelper {
    private const val PREFS_NAME = "MonotonicClockPrefs"
    private const val KEY_ANCHOR_WALL = "anchorWallMs"
    private const val KEY_ANCHOR_ELAPSED = "anchorElapsedMs"
    private const val KEY_BOOT_COUNT = "bootCount"
    private const val KEY_LAST_TRUSTED = "lastTrustedWallMs"
    private const val KEY_TAMPERED = "tampered"

    @Volatile
    private var engine: MonotonicClockEngine? = null

    private fun getEngine(context: Context): MonotonicClockEngine {
        return engine ?: synchronized(this) {
            engine ?: createEngine(context.applicationContext).also { engine = it }
        }
    }

    private fun createEngine(appContext: Context): MonotonicClockEngine {
        val prefs = appContext.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        return MonotonicClockEngine(
            wallClockMs = { System.currentTimeMillis() },
            elapsedRealtimeMs = { SystemClock.elapsedRealtime() },
            bootCountProvider = {
                runCatching {
                    Settings.Global.getInt(appContext.contentResolver, Settings.Global.BOOT_COUNT, 0)
                }.getOrDefault(0)
            },
            isAutoTimeEnabled = {
                runCatching {
                    Settings.Global.getInt(appContext.contentResolver, Settings.Global.AUTO_TIME, 1) == 1
                }.getOrDefault(true)
            },
            loadAnchor = {
                if (!prefs.contains(KEY_ANCHOR_WALL)) null
                else MonotonicClockEngine.AnchorState(
                    anchorWallMs = prefs.getLong(KEY_ANCHOR_WALL, 0L),
                    anchorElapsedMs = prefs.getLong(KEY_ANCHOR_ELAPSED, 0L),
                    bootCount = prefs.getInt(KEY_BOOT_COUNT, 0),
                    lastTrustedWallMs = prefs.getLong(KEY_LAST_TRUSTED, 0L),
                    tampered = prefs.getBoolean(KEY_TAMPERED, false),
                )
            },
            saveAnchor = { state ->
                prefs.edit()
                    .putLong(KEY_ANCHOR_WALL, state.anchorWallMs)
                    .putLong(KEY_ANCHOR_ELAPSED, state.anchorElapsedMs)
                    .putInt(KEY_BOOT_COUNT, state.bootCount)
                    .putLong(KEY_LAST_TRUSTED, state.lastTrustedWallMs)
                    .putBoolean(KEY_TAMPERED, state.tampered)
                    .apply()
            },
        )
    }

    fun snapshot(context: Context): MonotonicClockEngine.TimeSnapshot =
        getEngine(context).snapshot()

    fun trustedNowMs(context: Context): Long = snapshot(context).trustedWallMs

    fun isClockTampered(context: Context): Boolean = snapshot(context).isClockTampered

    fun trustedTodMinutes(context: Context): Int = getEngine(context).trustedTodMinutes()

    fun trustedLogicalDayKey(context: Context, resetTodMinutes: Int = 0): String =
        getEngine(context).trustedLogicalDayKey(resetTodMinutes)

    fun logicalDayKeyForEpoch(
        context: Context,
        epochMs: Long,
        resetTodMinutes: Int = 0,
    ): String = getEngine(context).logicalDayKeyForEpoch(epochMs, resetTodMinutes)

    fun elapsedRealtimeMs(): Long = SystemClock.elapsedRealtime()

    fun getTrustedTimeInfoMap(context: Context): Map<String, Any> {
        val snap = snapshot(context)
        return mapOf(
            "trustedWallMs" to snap.trustedWallMs,
            "systemWallMs" to snap.systemWallMs,
            "elapsedRealtimeMs" to snap.elapsedRealtimeMs,
            "isClockTampered" to snap.isClockTampered,
            "driftMs" to snap.driftMs,
        )
    }
}
