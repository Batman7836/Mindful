package com.mindful.android.helpers

import android.content.Context
import android.content.Intent
import android.util.Log
import com.mindful.android.helpers.storage.SharedPrefsHelper
import com.mindful.android.models.AppRestriction
import org.json.JSONObject

/**
 * Pure, testable policy engine for automatically restricting newly installed apps (#249).
 */
class NewAppPolicyEngine {
    companion object {
        const val POLICY_OFF = 0
        const val POLICY_BLOCK_IMMEDIATELY = 1
        const val POLICY_APPLY_DEFAULT_TIMER = 2
    }

    /**
     * Builds an [AppRestriction] for a newly installed package based on the configured policy,
     * or returns null if the package should not be auto-restricted (e.g. updates, self, policy off).
     */
    fun buildRestrictionForNewPackage(
        packageName: String,
        selfPackageName: String,
        isReplacingUpdate: Boolean,
        policyMode: Int,
        defaultTimerSec: Int,
    ): AppRestriction? {
        if (packageName.isBlank() || packageName == selfPackageName || isReplacingUpdate) {
            return null
        }

        return when (policyMode) {
            POLICY_BLOCK_IMMEDIATELY -> AppRestriction(
                appPackage = packageName,
                timerSec = 1, // 1s floor + immediate launchLimit=0 / activePeriod block
                launchLimit = 0,
                activePeriodStart = 0,
                activePeriodEnd = 1, // 00:00..00:01 effectively blocks immediately unless configured
            )

            POLICY_APPLY_DEFAULT_TIMER -> {
                val safeTimer = if (defaultTimerSec > 0) defaultTimerSec else 15 * 60
                AppRestriction(
                    appPackage = packageName,
                    timerSec = safeTimer,
                )
            }

            else -> null
        }
    }
}

/**
 * Android helper that intercepts newly installed launchable apps and persists/applies
 * automatic default restrictions so installing a new browser/app cannot bypass Mindful (#249).
 */
object NewAppPolicyHelper {
    private const val TAG = "Mindful.NewAppPolicyHelper"
    private val engine = NewAppPolicyEngine()

    fun handlePackageInstalled(
        context: Context,
        packageName: String,
        isReplacingUpdate: Boolean,
    ): AppRestriction? {
        if (isReplacingUpdate || packageName == context.packageName) return null

        val policyMode = SharedPrefsHelper.getSetNewAppPolicyMode(context, null)
        if (policyMode == NewAppPolicyEngine.POLICY_OFF) return null

        // Only auto-restrict launchable user apps (skip system libraries/providers)
        val launchIntent = context.packageManager.getLaunchIntentForPackage(packageName)
        if (launchIntent == null) return null

        val defaultTimerSec = SharedPrefsHelper.getSetNewAppDefaultTimerSec(context, null)
        val restriction = engine.buildRestrictionForNewPackage(
            packageName = packageName,
            selfPackageName = context.packageName,
            isReplacingUpdate = false,
            policyMode = policyMode,
            defaultTimerSec = defaultTimerSec,
        ) ?: return null

        // Persist in SharedPrefs so RestrictionManager enforces immediately and across reboots
        val existing = getAutoRestrictedApps(context).toMutableMap()
        existing[packageName] = restriction
        saveAutoRestrictedApps(context, existing)
        Log.d(TAG, "handlePackageInstalled: Auto-restricted newly installed app $packageName (mode=$policyMode)")
        return restriction
    }

    fun getAutoRestrictedApps(context: Context): Map<String, AppRestriction> {
        val raw = SharedPrefsHelper.getSetAutoRestrictedNewAppsJson(context, null)
        if (raw.isBlank() || raw == "{}") return emptyMap()
        val result = HashMap<String, AppRestriction>()
        runCatching {
            val obj = JSONObject(raw)
            val keys = obj.keys()
            while (keys.hasNext()) {
                val pkg = keys.next()
                val item = obj.optJSONObject(pkg) ?: continue
                result[pkg] = AppRestriction.fromJson(item.toString())
            }
        }
        return result
    }

    fun removeAutoRestrictedApp(context: Context, packageName: String) {
        val existing = getAutoRestrictedApps(context).toMutableMap()
        if (existing.remove(packageName) != null) {
            saveAutoRestrictedApps(context, existing)
        }
    }

    private fun saveAutoRestrictedApps(context: Context, map: Map<String, AppRestriction>) {
        val obj = JSONObject()
        for ((pkg, r) in map) {
            obj.put(
                pkg,
                JSONObject().apply {
                    put("appPackage", r.appPackage)
                    put("timerSec", r.timerSec)
                    put("launchLimit", r.launchLimit)
                    put("activePeriodStart", r.activePeriodStart)
                    put("activePeriodEnd", r.activePeriodEnd)
                    put("reminderType", r.reminderType.name.lowercase())
                }
            )
        }
        SharedPrefsHelper.getSetAutoRestrictedNewAppsJson(context, obj.toString())
    }
}
