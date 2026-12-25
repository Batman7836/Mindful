package com.mindful.android.helpers.usages

import android.app.usage.NetworkStats
import android.app.usage.NetworkStatsManager
import android.app.usage.UsageStatsManager
import android.content.Context
import android.content.Intent
import com.mindful.android.AppConstants.REMOVED_PACKAGE
import com.mindful.android.AppConstants.TETHERING_PACKAGE
import com.mindful.android.helpers.storage.SharedPrefsHelper

object AppsUsageHelper {
    /// Keys for the map
    const val KEY_PACKAGE_NAME = "packageName"
    const val KEY_SCREEN_TIME = "screenTime"
    const val KEY_MOBILE_DATA = "mobileData"
    const val KEY_WIFI_DATA = "wifiData"

    private fun getAppInfoMap(
        packageName: String,
        screenTime: Long,
        mobileData: Long,
        wifiData: Long,
    ): Map<String, Any> = mapOf(
        KEY_PACKAGE_NAME to packageName,
        KEY_SCREEN_TIME to screenTime,
        KEY_MOBILE_DATA to mobileData,
        KEY_WIFI_DATA to wifiData,
    )

    /**
     * Retrieves a Map of app packages along with their usage statistics,
     * merging persistent local Accessibility screen time with UsageStats so
     * uninstalling an app NEVER deducts its screen time (#339, #89, #203).
     */
    fun getAppsUsageForInterval(
        context: Context,
        startMsEpoch: Long?,
        endMsEpoch: Long?,
        onSuccess: (MutableList<Map<String, Any>>) -> Unit,
    ) {
        if (startMsEpoch == null || endMsEpoch == null) {
            throw IllegalArgumentException("Either start or end time is null")
        }
        Thread {
            val usageStatsManager =
                context.getSystemService(Context.USAGE_STATS_SERVICE) as UsageStatsManager

            val networkStatsManager =
                context.getSystemService(Context.NETWORK_STATS_SERVICE) as NetworkStatsManager

            val excludedApps = SharedPrefsHelper.getSetExcludedApps(context, null)
            val resetTod = SharedPrefsHelper.getSetDayResetTodMinutes(context, null)

            val statsScreenUsage = ScreenUsageHelper.fetchUsageForInterval(
                usageStatsManager = usageStatsManager,
                start = startMsEpoch,
                end = endMsEpoch,
            )

            // Merge locally persisted Accessibility screen time for the logical day (#203, #339, #89)
            val localScreenUsage = LocalUsageStore.getUsageSecondsForEpochDay(
                context = context,
                startEpochMs = startMsEpoch + 1000L,
                resetTodMinutes = resetTod,
            )
            val screenUsage = LocalUsageStore.mergeWithUsageStats(
                context = context,
                localSec = localScreenUsage,
                usageStatsSec = statsScreenUsage,
                excludedApps = excludedApps,
            )

            val mobileDataUsage = NetworkUsageHelper.fetchMobileUsageForInterval(
                networkStatsManager = networkStatsManager,
                start = startMsEpoch,
                end = endMsEpoch,
            )
            val wifiDataUsage = NetworkUsageHelper.fetchWifiUsageForInterval(
                networkStatsManager = networkStatsManager,
                start = startMsEpoch,
                end = endMsEpoch,
            )

            val packageManager = context.packageManager

            // Fetch set of all currently installed launchable apps
            val launchableApps = packageManager.queryIntentActivities(
                Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER),
                0
            )
            val launchablePackageSet = HashSet<String>(launchableApps.size)

            val appsUsageMapList: MutableList<Map<String, Any>> = launchableApps
                .mapNotNull { info ->
                    val packageName = info.activityInfo.packageName
                    if (!launchablePackageSet.add(packageName)) return@mapNotNull null
                    if (packageName in excludedApps) return@mapNotNull null

                    val uid = info.activityInfo.applicationInfo.uid
                    val screenTime = screenUsage.getOrDefault(packageName, 0L)
                    val mobileData = mobileDataUsage.getOrDefault(uid, 0L)
                    val wifiData = wifiDataUsage.getOrDefault(uid, 0L)

                    if (screenTime <= 0L && mobileData <= 0L && wifiData <= 0L) {
                        null
                    } else {
                        getAppInfoMap(
                            packageName = packageName,
                            screenTime = screenTime,
                            mobileData = mobileData,
                            wifiData = wifiData,
                        )
                    }
                }.toMutableList()

            // Preserve screen time of uninstalled/removed apps so uninstalling NEVER deducts
            // daily total screen time (#339, #89)
            var removedAppsScreenTime = 0L
            for ((pkg, sec) in screenUsage) {
                if (pkg !in launchablePackageSet && pkg !in excludedApps && sec > 0L) {
                    // Only count apps that are no longer installed (not non-launchable system daemons)
                    val isInstalled = runCatching {
                        packageManager.getPackageInfo(pkg, 0)
                        true
                    }.getOrDefault(false)
                    if (!isInstalled) {
                        removedAppsScreenTime += sec
                    }
                }
            }

            // Tethering and Hotspot
            appsUsageMapList.add(
                getAppInfoMap(
                    packageName = TETHERING_PACKAGE,
                    screenTime = 0L,
                    mobileData = mobileDataUsage.getOrDefault(
                        NetworkStats.Bucket.UID_TETHERING,
                        0L
                    ),
                    wifiData = wifiDataUsage.getOrDefault(
                        NetworkStats.Bucket.UID_TETHERING,
                        0L
                    ),
                )
            )

            // Removed / uninstalled apps (preserves both screen time & fixed UID_REMOVED wifi bug!)
            appsUsageMapList.add(
                getAppInfoMap(
                    packageName = REMOVED_PACKAGE,
                    screenTime = removedAppsScreenTime,
                    mobileData = mobileDataUsage.getOrDefault(
                        NetworkStats.Bucket.UID_REMOVED,
                        0L
                    ),
                    wifiData = wifiDataUsage.getOrDefault(
                        NetworkStats.Bucket.UID_REMOVED,
                        0L
                    ),
                )
            )

            onSuccess(appsUsageMapList)
        }.start()
    }
}
