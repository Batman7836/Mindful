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
package com.mindful.android.generics

import android.app.Service
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.ServiceConnection
import android.os.IBinder
import android.util.Log
import androidx.core.content.ContextCompat
import com.mindful.android.helpers.storage.SharedPrefsHelper
import com.mindful.android.utils.Utils
import java.util.concurrent.CopyOnWriteArrayList
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit

/**
 * SafeServiceConnection is a generic class that facilitates the connection, binding, and management of an Android Service.
 * Queues pending callbacks so rapid calls never overwrite each other (#295), uses startForegroundService
 * for Android 8-16 / Samsung One UI reliability (#191, #245), and supports synchronous latch-backed
 * worker execution (#177, #286).
 */
class SafeServiceConnection<T : Service>(
    private val context: Context,
    private val serviceClass: Class<T>,
) : ServiceConnection {

    @Volatile
    var service: T? = null
    val isActive: Boolean get() = service != null

    @Volatile
    private var mIsBound = false
    private val mPendingCallbacks = CopyOnWriteArrayList<(service: T) -> Unit>()

    override fun onServiceConnected(name: ComponentName, binder: IBinder) {
        try {
            @Suppress("UNCHECKED_CAST")
            val binderService = (binder as ServiceBinder<T>?)?.service

            binderService?.let { connected ->
                service = connected
                mIsBound = true
                val toRun = ArrayList(mPendingCallbacks)
                mPendingCallbacks.clear()
                for (cb in toRun) {
                    runCatching { cb.invoke(connected) }
                        .onFailure { SharedPrefsHelper.insertCrashLogToPrefs(context, it) }
                }
            }
        } catch (ignored: Exception) {
        }
    }

    override fun onServiceDisconnected(name: ComponentName) {
        synchronized(this) {
            mIsBound = false
            service = null
        }
    }

    /**
     * Binds the service if it is currently running (or forces bind when [forceBind] is true).
     */
    fun bindService(forceBind: Boolean = false) {
        if (!mIsBound && (forceBind || Utils.isServiceRunning(context, serviceClass))) {
            try {
                val bindIntent = Intent(context, serviceClass)
                bindIntent.setAction(ServiceBinder.ACTION_BIND_TO_MINDFUL)
                val flags = if (forceBind) {
                    Context.BIND_AUTO_CREATE or Context.BIND_WAIVE_PRIORITY
                } else {
                    Context.BIND_WAIVE_PRIORITY
                }
                context.bindService(bindIntent, this, flags)
            } catch (e: Exception) {
                SharedPrefsHelper.insertCrashLogToPrefs(context, e)
                Log.e(
                    "Mindful.SafeServiceConnection",
                    "bindService: Failed to bind " + serviceClass.name,
                    e
                )
            }
        }
    }

    /**
     * Unbinds the service if it is currently bound.
     */
    fun unBindService() {
        synchronized(this) {
            if (mIsBound) {
                try {
                    context.unbindService(this)
                } catch (e: Exception) {
                    SharedPrefsHelper.insertCrashLogToPrefs(context, e)
                    Log.e(
                        "Mindful.SafeServiceConnection",
                        "unBindService: Failed to unbind " + serviceClass.name,
                        e
                    )
                } finally {
                    mIsBound = false
                    service = null
                }
            }
        }
    }

    /**
     * Starts (as foreground service for Android 8+ / Samsung One UI reliability) and binds the service.
     */
    fun startAndBind() {
        try {
            val startIntent = Intent(context, serviceClass)
                .setAction(ServiceBinder.ACTION_START_MINDFUL_SERVICE)
            ContextCompat.startForegroundService(context, startIntent)
        } catch (e: Exception) {
            // Fallback to normal startService if foreground start is disallowed
            runCatching {
                context.startService(
                    Intent(context, serviceClass).setAction(ServiceBinder.ACTION_START_MINDFUL_SERVICE)
                )
            }.onFailure {
                SharedPrefsHelper.insertCrashLogToPrefs(context, e)
                Log.e("Mindful.SafeServiceConnection", "startAndBind: Failed to start ${serviceClass.name}", e)
            }
        }
        bindService(forceBind = true)
    }

    /**
     * Enqueues a callback to be invoked when the service connects (or immediately if already active).
     * Never overwrites previously queued callbacks (#295).
     */
    fun setOnConnectedCallback(callback: ((service: T) -> Unit)) {
        val active = service
        if (active != null) {
            runCatching { callback.invoke(active) }
                .onFailure { SharedPrefsHelper.insertCrashLogToPrefs(context, it) }
        } else {
            mPendingCallbacks.add(callback)
        }
    }

    /**
     * Connects to the service from a background worker thread, waits up to [timeoutMs] for the
     * callback to complete, and cleanly unbinds afterward. Fixes async worker unbind races (#177, #286).
     */
    fun executeSyncAndUnbind(
        startIfNotRunning: Boolean,
        timeoutMs: Long = 5_000L,
        action: (service: T) -> Unit,
    ): Boolean {
        val latch = CountDownLatch(1)
        var executed = false
        setOnConnectedCallback { svc ->
            try {
                action(svc)
                executed = true
            } finally {
                latch.countDown()
            }
        }
        if (startIfNotRunning) {
            startAndBind()
        } else {
            if (!Utils.isServiceRunning(context, serviceClass)) {
                mPendingCallbacks.clear()
                return false
            }
            bindService(forceBind = true)
        }
        runCatching { latch.await(timeoutMs, TimeUnit.MILLISECONDS) }
        unBindService()
        return executed
    }
}
