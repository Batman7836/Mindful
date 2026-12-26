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
package com.mindful.android.services.accessibility

import android.accessibilityservice.AccessibilityService
import android.content.Intent
import android.content.SharedPreferences
import android.content.SharedPreferences.OnSharedPreferenceChangeListener
import android.content.pm.PackageManager
import android.net.Uri
import android.util.Log
import android.view.accessibility.AccessibilityEvent
import android.view.accessibility.AccessibilityEvent.TYPE_VIEW_SCROLLED
import android.view.accessibility.AccessibilityEvent.TYPE_WINDOW_CONTENT_CHANGED
import android.view.accessibility.AccessibilityEvent.TYPE_WINDOWS_CHANGED
import android.view.accessibility.AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED
import android.view.accessibility.AccessibilityNodeInfo
import android.view.accessibility.AccessibilityWindowInfo
import android.widget.Toast
import com.mindful.android.AppConstants.FACEBOOK_PACKAGE
import com.mindful.android.AppConstants.INSTAGRAM_PACKAGE
import com.mindful.android.AppConstants.REDDIT_PACKAGE
import com.mindful.android.AppConstants.SETTINGS_PACKAGE
import com.mindful.android.AppConstants.SNAPCHAT_PACKAGE
import com.mindful.android.AppConstants.YOUTUBE_PACKAGE
import com.mindful.android.R
import com.mindful.android.enums.PlatformFeatures
import com.mindful.android.helpers.NewAppPolicyHelper
import com.mindful.android.helpers.device.PermissionsHelper
import com.mindful.android.helpers.storage.SharedPrefsHelper
import com.mindful.android.helpers.usages.LocalUsageStore
import com.mindful.android.models.Wellbeing
import com.mindful.android.receivers.DeviceAppsChangedReceiver
import com.mindful.android.receivers.DeviceLockUnlockReceiver
import com.mindful.android.utils.ThreadUtils
import com.mindful.android.utils.executors.Throttler
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors

/**
 * An AccessibilityService that monitors app usage and blocks access to specified content based on user settings.
 */
class MindfulAccessibilityService : AccessibilityService(), OnSharedPreferenceChangeListener {
    companion object {
        private const val TAG = "Mindful.MindfulAccessibilityService"

        const val ACTION_PERFORM_HOME_PRESS = "com.mindful.android.action.performHomePress"
        const val ACTION_MIDNIGHT_ACCESSIBILITY_RESET =
            "com.mindful.android.action.midnightAccessibilityReset"
        const val ACTION_TAMPER_PROTECTION_CHANGED =
            "com.mindful.android.action.tamperProtectionChanged"

        // Set of desired events which will be processed
        private val desiredEvents = setOf(
            TYPE_WINDOWS_CHANGED,
            TYPE_WINDOW_STATE_CHANGED,
            TYPE_VIEW_SCROLLED,
            TYPE_WINDOW_CONTENT_CHANGED,
        )

        // Known browser packages added as fallback in case OEM queryIntentActivities omits them (#289, #314, #327)
        private val knownFallbackBrowserPackages = setOf(
            "org.mozilla.firefox",
            "org.mozilla.firefox_beta",
            "org.mozilla.fenix",
            "org.mozilla.focus",
            "io.github.forkmaintainers.iceraven",
            "company.thebrowser.arc",
            "com.opera.mini.native",
            "com.opera.browser",
            "com.opera.gx",
            "com.android.chrome",
            "com.brave.browser",
            "com.microsoft.emmx",
            "com.duckduckgo.mobile.android",
            "com.sec.android.app.sbrowser",
            "org.torproject.torbrowser",
        )

        private val browserPackages = mutableSetOf<String>()
        private val shortsPlatformPackages = mutableSetOf<String>()
        private val devicePlatformPackages = mutableSetOf<String>()
    }


    // Fixed thread pool for parallel event processing
    private val executorService: ExecutorService = Executors.newFixedThreadPool(4)
    private val throttler: Throttler = Throttler(500L)
    @Volatile
    private var lastContentChangedMs: Long = 0L
    private val deviceAppsChangedReceiver: DeviceAppsChangedReceiver =
        DeviceAppsChangedReceiver(onAppsChanged = { packageName, isAdded, isReplacing ->
            if (!isAdded && !isReplacing) {
                val resetTod = SharedPrefsHelper.getSetDayResetTodMinutes(this, null)
                LocalUsageStore.onAppUninstalled(this, packageName, resetTod)
            } else if (isAdded && !isReplacing) {
                NewAppPolicyHelper.handlePackageInstalled(this, packageName, false)
            }
            refreshServiceConfig()
        })

    private val lockUnlockReceiver: DeviceLockUnlockReceiver =
        DeviceLockUnlockReceiver { isUnlocked ->
            if (isUnlocked) {
                trackingManager.onScreenUnlocked()
            } else {
                trackingManager.onScreenOff()
            }
        }

    // Managers
    private lateinit var shortsPlatformManager: ShortsPlatformManager
    private lateinit var browserManager: BrowserManager
    private lateinit var deviceFeaturesManager: DeviceFeaturesManager
    private lateinit var trackingManager: TrackingManager

    private var wellbeing = Wellbeing()

    override fun onCreate() {
        super.onCreate()
        trackingManager = TrackingManager(context = this)
        deviceFeaturesManager = DeviceFeaturesManager(
            context = this,
            blockedContentGoBack = this::goBackWithToast
        )
        shortsPlatformManager = ShortsPlatformManager(
            context = this,
            blockedContentGoBack = this::goBackWithToast
        )
        browserManager = BrowserManager(
            context = this,
            shortsPlatformManager = shortsPlatformManager,
            blockedContentGoBack = this::goBackWithToast
        )

        // Register shared prefs listener and load data
        SharedPrefsHelper.registerUnregisterListenerToListenablePrefs(this, true, this)
        wellbeing = SharedPrefsHelper.getSetWellBeingSettings(this, null)

        // Register listener for install/uninstall and lock/unlock events
        deviceAppsChangedReceiver.register(this)
        lockUnlockReceiver.register(this)
    }


    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_MIDNIGHT_ACCESSIBILITY_RESET -> {
                shortsPlatformManager.resetShortsScreenTime()
                Log.d(TAG, "onStartCommand: Midnight reset completed")
            }

            ACTION_TAMPER_PROTECTION_CHANGED -> {
                Log.d(TAG, "onStartCommand: Tamper protection changed")
                refreshServiceConfig()
            }

            ACTION_PERFORM_HOME_PRESS -> {
                Log.d(TAG, "onStartCommand: Pressing home button")
                goBackWithToast(GLOBAL_ACTION_HOME)
            }
        }
        return super.onStartCommand(intent, flags, startId)
    }

    override fun onServiceConnected() {
        refreshServiceConfig()
        trackingManager.stopManualTracking()
        Log.d(TAG, "onCreate: Accessibility service started successfully")
        super.onServiceConnected()
    }

    override fun onAccessibilityEvent(event: AccessibilityEvent) {
        try {
            // If not desired event or executor is shutdown, then just return
            if (!desiredEvents.contains(event.eventType) || executorService.isShutdown) return

            val eventPackageName = event.packageName?.toString() ?: ""

            // Battery-efficient throttle for noisy TYPE_WINDOW_CONTENT_CHANGED events:
            // only process when package is a monitored browser, shorts platform, or tamper screen,
            // and at most once per 350ms.
            if (event.eventType == TYPE_WINDOW_CONTENT_CHANGED) {
                val isRelevant = eventPackageName in browserPackages ||
                    eventPackageName in shortsPlatformPackages ||
                    eventPackageName in devicePlatformPackages
                if (!isRelevant) return
                val nowElapsed = android.os.SystemClock.elapsedRealtime()
                if (nowElapsed - lastContentChangedMs < 350L) return
                lastContentChangedMs = nowElapsed
            }

            executorService.submit {
                // Collect ALL visible application windows to catch floating windows, Samsung Pop-up View,
                // Xiaomi Small Window, and Split-Screen (#251, #336, #337).
                val visibleNodes = collectVisibleAppNodes(event, eventPackageName)
                val isMultiWindow = visibleNodes.size > 1

                for ((pkg, node) in visibleNodes) {
                    // Broadcast launch & record screen time
                    trackingManager.onNewEvent(pkg, isMultiWindow)

                    // ALWAYS enforce tamper protection independently of Wellbeing content blocking (#265)!
                    if (pkg in devicePlatformPackages) {
                        deviceFeaturesManager.blockFeatures(pkg, node, wellbeing.copy())
                    }

                    // Process Wellbeing content blockers when enabled
                    if (shouldBlockContent()) {
                        processEventInBackground(
                            packageName = pkg,
                            node = node,
                            wellBeing = wellbeing.copy()
                        )
                    }
                }
            }

        } catch (ignored: Exception) {
        }
    }

    /**
     * Collects all currently visible interactive application window roots (handling split-screen
     * and floating windows in #251/#336) with fallback to rootInActiveWindow / event.source.
     */
    private fun collectVisibleAppNodes(
        event: AccessibilityEvent,
        eventPackageName: String,
    ): List<Pair<String, AccessibilityNodeInfo>> {
        val result = ArrayList<Pair<String, AccessibilityNodeInfo>>(2)
        val seenPackages = HashSet<String>(4)

        // Reddit requires event.source for accurate feed/video child node traversal
        if (eventPackageName == REDDIT_PACKAGE) {
            event.source?.let { src ->
                result.add(REDDIT_PACKAGE to src)
                seenPackages.add(REDDIT_PACKAGE)
            }
        }

        // Inspect all visible TYPE_APPLICATION windows (covers split-screen & floating pop-up windows
        // while excluding Picture-in-Picture mini-windows and Mindful itself so closing YouTube
        // cannot get stuck in a PiP re-trigger loop).
        runCatching {
            val allWindows = windows
            if (!allWindows.isNullOrEmpty()) {
                val windowNodesByPkg = LinkedHashMap<String, AccessibilityNodeInfo>()
                val candidates = ArrayList<AccessibilityWindowFilter.WindowCandidate>(allWindows.size)

                for (window in allWindows) {
                    if (window.type != AccessibilityWindowInfo.TYPE_APPLICATION) continue
                    val root = window.root ?: continue
                    val pkg = root.packageName?.toString() ?: continue
                    val isPip = android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.O &&
                        window.isInPictureInPictureMode
                    candidates.add(
                        AccessibilityWindowFilter.WindowCandidate(
                            packageName = pkg,
                            isApplicationWindow = true,
                            isInPictureInPictureMode = isPip,
                        )
                    )
                    if (!isPip && pkg != packageName && !windowNodesByPkg.containsKey(pkg)) {
                        windowNodesByPkg[pkg] = root
                    }
                }

                val filtered = AccessibilityWindowFilter.filterWindows(candidates, packageName)
                for (pkg in filtered.activePackages) {
                    val root = windowNodesByPkg[pkg] ?: continue
                    if (seenPackages.add(pkg)) {
                        result.add(pkg to root)
                    }
                }
            }
        }

        // Fallback to active window / event source
        if (result.isEmpty()) {
            val node = rootInActiveWindow ?: event.source
            val pkg = node?.packageName?.toString()?.takeIf { it.isNotBlank() && it != "null" }
                ?: eventPackageName
            if (node != null && pkg.isNotBlank() && pkg != "null") {
                result.add(pkg to node)
            }
        }
        return result
    }

    /**
     * Processes accessibility event in background thread instead of main thread.
     *
     * @param packageName The package name of the app generating the event.
     * @param node        The accessibility node representing the UI element currently in focus.
     */
    private fun processEventInBackground(
        packageName: String,
        node: AccessibilityNodeInfo,
        wellBeing: Wellbeing,
    ) {
        try {
            when (packageName) {
                in shortsPlatformPackages ->
                    shortsPlatformManager.blockDistraction(packageName, node, wellBeing)

                in browserPackages ->
                    browserManager.blockDistraction(packageName, node, wellBeing)
            }

        } catch (e: Exception) {
            Log.e(
                TAG,
                "processEventInBackground: Failed to process accessibility event in background",
                e
            )
            SharedPrefsHelper.insertCrashLogToPrefs(this, e)
        }
    }


    /**
     * Determines whether content should be blocked based on the current settings.
     *
     * @return `true` if content should be blocked based on the current settings,
     * `false` otherwise.
     */
    private fun shouldBlockContent(): Boolean {
        return wellbeing.blockedFeatures.isNotEmpty() ||
                wellbeing.blockedWebsites.isNotEmpty() ||
                wellbeing.nsfwWebsites.isNotEmpty() ||
                wellbeing.blockNsfwSites ||
                SharedPrefsHelper.getSetBlockWhatsAppUpdates(this, null) ||
                SharedPrefsHelper.getSetBlockLineVoom(this, null)
    }


    /**
     * Performs the back action and shows a toast message indicating that the content is blocked.
     */
    private fun goBackWithToast(customAction: Int? = null) {
        throttler.submit {
            ThreadUtils.runOnMainThread {
                // Perform the back action (can be done on background thread)
                performGlobalAction(customAction ?: GLOBAL_ACTION_BACK)

                // Post Toast to main thread
                Toast.makeText(
                    this@MindfulAccessibilityService,
                    getString(R.string.toast_blocked_content),
                    Toast.LENGTH_LONG
                ).show()
            }
        }
    }

    /**
     * Updates the service info with the latest settings and registered packages.
     */
    private fun refreshServiceConfig() {
        try {
            // Using hashset to avoid duplicates
            browserPackages.clear()
            devicePlatformPackages.clear()
            shortsPlatformPackages.clear()
            val pm = packageManager

            // Always monitor Settings, OEM Process Managers, and Installers when tamper protection
            // or new-app install blocking is active — completely independent of Wellbeing blockers (#265, #178, #183, #287).
            val isTamperActive = PermissionsHelper.getAndAskAdminPermission(this, false) ||
                SharedPrefsHelper.getSetTamperProtectionEnabled(this, null)
            if (isTamperActive) {
                devicePlatformPackages.addAll(TamperProtectionMatcher.MONITORED_TAMPER_PACKAGES)
            }
            if (SharedPrefsHelper.getSetBlockNewAppInstalls(this, null)) {
                devicePlatformPackages.addAll(TamperProtectionMatcher.INSTALLER_PACKAGES)
            }

            // Fetch installed browser packages + known modern browsers (Firefox, Arc Search, Opera Mini #327, #289, #314)
            val browserIntent = Intent(Intent.ACTION_VIEW, Uri.parse("http://www.google.com"))
            pm.queryIntentActivities(browserIntent, PackageManager.MATCH_ALL).forEach {
                browserPackages.add(it.activityInfo.packageName)
            }
            val httpsIntent = Intent(Intent.ACTION_VIEW, Uri.parse("https://example.com"))
            pm.queryIntentActivities(httpsIntent, PackageManager.MATCH_ALL).forEach {
                browserPackages.add(it.activityInfo.packageName)
            }
            browserPackages.addAll(knownFallbackBrowserPackages)

            wellbeing.blockedFeatures.forEach { feature ->
                when (feature) {
                    /// Instagram
                    PlatformFeatures.INSTAGRAM_REELS,
                    PlatformFeatures.INSTAGRAM_EXPLORE,
                        -> shortsPlatformPackages.add(INSTAGRAM_PACKAGE)

                    // Snapchat
                    PlatformFeatures.SNAPCHAT_SPOTLIGHT,
                    PlatformFeatures.SNAPCHAT_DISCOVER,
                        -> shortsPlatformPackages.add(SNAPCHAT_PACKAGE)

                    // Facebook
                    PlatformFeatures.FACEBOOK_REELS ->
                        shortsPlatformPackages.add(FACEBOOK_PACKAGE)

                    // Reddit
                    PlatformFeatures.REDDIT_SHORTS ->
                        shortsPlatformPackages.add(REDDIT_PACKAGE)

                    // Youtube
                    PlatformFeatures.YOUTUBE_SHORTS -> {
                        // Add official package
                        shortsPlatformPackages.add(YOUTUBE_PACKAGE)

                        // Now add other unofficial clients
                        val ytIntent =
                            Intent(Intent.ACTION_VIEW, Uri.parse("https://www.youtube.com"))
                        pm.queryIntentActivities(ytIntent, PackageManager.MATCH_ALL)
                            .filterNot { browserPackages.contains(it.activityInfo.packageName) }
                            .forEach {
                                shortsPlatformPackages.add(it.activityInfo.packageName)
                            }
                    }
                }
            }


            if (SharedPrefsHelper.getSetBlockWhatsAppUpdates(this, null)) {
                shortsPlatformPackages.add(ShortsNodeMatcher.WHATSAPP_PACKAGE)
                shortsPlatformPackages.add(ShortsNodeMatcher.WHATSAPP_BUSINESS_PACKAGE)
            }
            if (SharedPrefsHelper.getSetBlockLineVoom(this, null)) {
                shortsPlatformPackages.add(ShortsNodeMatcher.LINE_PACKAGE)
            }

            // Load nsfw website domains if needed
            if (wellbeing.blockNsfwSites) BrowserManager.initializeNsfwDomains()
            else BrowserManager.clearNsfwDomains()

            Log.d(
                TAG, "refreshServiceConfig: Accessibility service config updated successfully: " +
                        "\n settings: $wellbeing" +
                        "\n device platforms: $devicePlatformPackages" +
                        "\n short platforms: $shortsPlatformPackages" +
                        "\n browsers: $browserPackages"
            )
        } catch (e: Exception) {
            Log.e(TAG, "refreshServiceInfo: Failed to refresh service info", e)
            SharedPrefsHelper.insertCrashLogToPrefs(this, e)
        }
    }

    override fun onSharedPreferenceChanged(prefs: SharedPreferences, changedKey: String?) {
        changedKey?.let { key ->
            if (key == SharedPrefsHelper.PREF_KEY_WELLBEING_SETTINGS) {
                Log.d(TAG, "OnSharedPrefsChanged: Key changed = $changedKey")
                wellbeing = SharedPrefsHelper.getSetWellBeingSettings(this, null)
                refreshServiceConfig()
            }
        }
    }

    override fun onInterrupt() {
    }

    override fun onDestroy() {
        try {
            executorService.shutdownNow()
            trackingManager.startManualTracking()

            // Unregister prefs listener and receivers
            deviceAppsChangedReceiver.unRegister(this)
            lockUnlockReceiver.unRegister(this)
            SharedPrefsHelper.registerUnregisterListenerToListenablePrefs(this, false, this)
        } catch (e: Exception) {
            // ignored
        }

        Log.d(TAG, "onDestroy: Accessibility service destroyed")
        super.onDestroy()
    }
}
