package com.mindful.android.receivers

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.util.Log
import androidx.annotation.WorkerThread
import com.mindful.android.helpers.storage.SharedPrefsHelper
import com.mindful.android.utils.Utils

/**
 * BroadcastReceiver to listen for app install/uninstall events.
 */
class DeviceAppsChangedReceiver(
    /**
     * Invoked during installation and uninstallation of any app on device on a background thread.
     * @param packageName Package name of the changed app.
     * @param isAdded True if ACTION_PACKAGE_ADDED, false if ACTION_PACKAGE_REMOVED.
     * @param isReplacing True if this event is part of an in-place app update (EXTRA_REPLACING).
     */
    @WorkerThread
    private val onAppsChanged: (packageName: String, isAdded: Boolean, isReplacing: Boolean) -> Unit,
) : BroadcastReceiver() {

    companion object {
        private const val TAG = "Mindful.DeviceAppsChangedReceiver"
    }

    fun register(context: Context) {
        try {
            Utils.safelyRegisterReceiver(
                context = context,
                receiver = this,
                exported = true,
                intentFilter = IntentFilter().apply {
                    addAction(Intent.ACTION_PACKAGE_ADDED)
                    addAction(Intent.ACTION_PACKAGE_REMOVED)
                    addDataScheme("package")
                },
            )
        } catch (e: Exception) {
            Log.e(TAG, "register: Failed to register receiver", e)
            SharedPrefsHelper.insertCrashLogToPrefs(context, e)
        }
    }

    fun unRegister(context: Context) {
        try {
            context.unregisterReceiver(this)
        } catch (e: Exception) {
            Log.e(TAG, "unRegister: Failed to un-register receiver", e)
            SharedPrefsHelper.insertCrashLogToPrefs(context, e)
        }
    }

    override fun onReceive(context: Context, intent: Intent) {
        when (val action = intent.action) {
            Intent.ACTION_PACKAGE_ADDED, Intent.ACTION_PACKAGE_REMOVED -> {
                val packageName = getPackageName(intent)
                val isAdded = action == Intent.ACTION_PACKAGE_ADDED
                val isReplacing = intent.getBooleanExtra(Intent.EXTRA_REPLACING, false)
                Log.d(
                    TAG,
                    "onReceive: App install/uninstall event action=$action package=$packageName replacing=$isReplacing"
                )

                if (packageName.isNotBlank()) {
                    Thread { onAppsChanged.invoke(packageName, isAdded, isReplacing) }.start()
                }
            }
        }
    }

    private fun getPackageName(intent: Intent): String {
        return intent.data?.schemeSpecificPart ?: ""
    }
}
