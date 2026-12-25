package com.mindful.android.services.accessibility

import android.content.Context
import android.content.Intent
import android.util.Log
import androidx.annotation.WorkerThread
import com.mindful.android.AppConstants.SYSTEM_UI_PACKAGE
import com.mindful.android.helpers.storage.SharedPrefsHelper
import com.mindful.android.helpers.usages.LocalUsageStore

/**
 * Primary Accessibility-only app launch & foreground screen-time tracker (#203, #249, #339).
 */
class TrackingManager(
    private val context: Context,
) {

    companion object {
        const val ACTION_ACCESSIBILITY_ACTIVE = "com.mindful.android.action.accessibilityActive"
        const val ACTION_ACCESSIBILITY_INACTIVE = "com.mindful.android.action.accessibilityInactive"
        const val ACTION_NEW_APP_LAUNCHED = "com.mindful.android.action.newAppLaunched"
        const val EXTRA_PACKAGE_NAME: String = "com.mindful.android.extra.packageName"
        const val EXTRA_IS_MULTI_WINDOW: String = "com.mindful.android.extra.isMultiWindow"
    }

    @Volatile
    private var lastActiveApp: String = ""

    @WorkerThread
    fun onNewEvent(packageName: String, isMultiWindow: Boolean = false) {
        if (packageName.isBlank() || packageName == "null" || packageName == SYSTEM_UI_PACKAGE) return

        val resetTod = SharedPrefsHelper.getSetDayResetTodMinutes(context, null)
        // Always record/flush monotonic foreground usage locally
        LocalUsageStore.onAppForegrounded(context, packageName, resetTod)

        // In multi-window/floating mode (#251, #336), always re-evaluate every visible app
        if (lastActiveApp != packageName || isMultiWindow) {
            lastActiveApp = packageName
            broadcastEvent(ACTION_NEW_APP_LAUNCHED, packageName, isMultiWindow)
        }
    }

    @WorkerThread
    fun onScreenOff() {
        val resetTod = SharedPrefsHelper.getSetDayResetTodMinutes(context, null)
        LocalUsageStore.onScreenOff(context, resetTod)
        lastActiveApp = ""
    }

    @WorkerThread
    fun onScreenUnlocked() {
        if (lastActiveApp.isNotBlank()) {
            broadcastEvent(ACTION_NEW_APP_LAUNCHED, lastActiveApp)
        }
    }

    // Called when accessibility service is stopped
    fun startManualTracking() {
        onScreenOff()
        broadcastEvent(ACTION_ACCESSIBILITY_INACTIVE)
    }

    // Called when accessibility service is started
    fun stopManualTracking() = broadcastEvent(ACTION_ACCESSIBILITY_ACTIVE)

    private fun broadcastEvent(
        action: String,
        extraPackage: String? = null,
        isMultiWindow: Boolean = false,
    ) {
        try {
            val intent = Intent(action).apply {
                setPackage(context.packageName)
                extraPackage?.let { putExtra(EXTRA_PACKAGE_NAME, it) }
                if (isMultiWindow) putExtra(EXTRA_IS_MULTI_WINDOW, true)
            }
            context.sendBroadcast(intent)
        } catch (e: Exception) {
            Log.e(
                "Mindful.Accessibility.TrackingManager",
                "broadcastEvent: Failed to send broadcast for action:$action",
                e
            )
            SharedPrefsHelper.insertCrashLogToPrefs(context, e)
        }
    }
}
