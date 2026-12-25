package com.mindful.android.utils.executors

import android.os.Handler
import android.os.HandlerThread
import android.os.SystemClock
import java.util.concurrent.TimeUnit

/**
 * Monotonic countdown executor backed by [SystemClock.elapsedRealtime] so changing the
 * device wall clock forward/backward cannot prematurely finish or extend timers.
 * Also supports pause/resume while keeping elapsed tracking accurate.
 */
class PreciseCountDownExecutor(
    private val duration: Long,
    private val interval: Long,
    private val timeUnit: TimeUnit,
    private val onTick: ((Long) -> Unit)? = null,
    private val onFinish: (() -> Unit)? = null,
) {
    private var handlerThread: HandlerThread? = null
    private var handler: Handler? = null

    // Monotonic elapsedRealtime tracking
    private var segmentStartElapsedMs: Long = 0L
    private var accumulatedElapsedMs: Long = 0L

    @Volatile
    var isPaused: Boolean = false
        private set

    fun start() {
        cancel()

        handlerThread = HandlerThread("PreciseCountDownThread")
        handlerThread?.start()
        handler = Handler(handlerThread!!.looper)
        accumulatedElapsedMs = 0L
        isPaused = false
        segmentStartElapsedMs = SystemClock.elapsedRealtime()

        scheduleNextTick()
    }

    fun pause() {
        if (isPaused || handler == null) return
        isPaused = true
        accumulatedElapsedMs += maxOf(0L, SystemClock.elapsedRealtime() - segmentStartElapsedMs)
        handler?.removeCallbacksAndMessages(null)
    }

    fun resume() {
        if (!isPaused || handler == null) return
        isPaused = false
        segmentStartElapsedMs = SystemClock.elapsedRealtime()
        scheduleNextTick()
    }

    fun currentElapsed(): Long {
        val liveMs = if (isPaused || segmentStartElapsedMs == 0L) {
            accumulatedElapsedMs
        } else {
            accumulatedElapsedMs + maxOf(0L, SystemClock.elapsedRealtime() - segmentStartElapsedMs)
        }
        return timeUnit.convert(liveMs, TimeUnit.MILLISECONDS)
    }

    private fun scheduleNextTick() {
        if (isPaused) return
        val delay = timeUnit.toMillis(interval)

        handler?.postAtTime({
            if (isPaused) return@postAtTime
            val elapsedTimeMs =
                accumulatedElapsedMs + maxOf(0L, SystemClock.elapsedRealtime() - segmentStartElapsedMs)
            val elapsedTime = timeUnit.convert(elapsedTimeMs, TimeUnit.MILLISECONDS)

            if (elapsedTime < duration) {
                onTick?.invoke(elapsedTime)
                scheduleNextTick()
            } else {
                onFinish?.invoke()
                cancel()
            }
        }, SystemClock.uptimeMillis() + delay)
    }

    fun cancel() {
        isPaused = false
        handler?.removeCallbacksAndMessages(null)
        handlerThread?.quitSafely()
        handlerThread = null
        handler = null
    }
}
