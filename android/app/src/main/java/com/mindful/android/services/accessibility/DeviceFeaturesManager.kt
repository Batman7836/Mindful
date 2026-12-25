package com.mindful.android.services.accessibility

import android.content.Context
import android.view.accessibility.AccessibilityNodeInfo
import com.mindful.android.AppConstants.SYSTEM_SETTINGS_PACKAGE
import com.mindful.android.R
import com.mindful.android.helpers.device.PermissionsHelper
import com.mindful.android.helpers.storage.SharedPrefsHelper
import com.mindful.android.models.Wellbeing

/**
 * Pure, testable matcher for Settings, OEM Process Manager, and Package Installer
 * tamper-protection bypass paths (#174, #178, #252, #265, #287, #293, #296, #183).
 */
object TamperProtectionMatcher {

    val MONITORED_TAMPER_PACKAGES: Set<String> = setOf(
        SYSTEM_SETTINGS_PACKAGE,
        "com.samsung.android.lool",           // Samsung Device Care
        "com.miui.securitycenter",            // Xiaomi HyperOS / MIUI Security & Process Manager
        "com.oplus.athena",                   // OnePlus / Oppo Process Manager
        "com.coloros.athena",                 // ColorOS Process Manager
        "com.oneplus.security",               // OnePlus Security
        "com.iqoo.secure",                    // Vivo / iQOO Process Manager
        "com.huawei.systemmanager",           // Huawei System Manager
        "com.transsion.phonemaster",          // Infinix / Tecno / Itel Phone Master
    )

    val INSTALLER_PACKAGES: Set<String> = setOf(
        "com.google.android.packageinstaller",
        "com.android.packageinstaller",
        "com.samsung.android.packageinstaller",
        "com.miui.packageinstaller",
        "com.oplus.appdetail",
        "com.android.vending",                // Google Play Store
        "org.fdroid.fdroid",                  // F-Droid
        "com.aurora.store",                   // Aurora Store
    )

    private val APP_INFO_DANGER_TOKENS = listOf(
        "uninstall",
        "disable",
        "force stop",
        "deactivate",
        "clear storage",
        "clear data",
        "clear all data",
        "delete data",
        "revoke",
        "freeze",
        "display over other apps",
        "appear on top",
        "usage access",
        "permit usage access",
        "special app access",
        "device admin",
    )

    private val DATE_TIME_TAMPER_TOKENS = listOf(
        "set time automatically",
        "use network-provided time",
        "automatic date & time",
        "set date",
        "set time",
        "date & time",
        "date and time",
    )

    private val PROCESS_MANAGER_STOP_TOKENS = listOf(
        "process manager",
        "running services",
        "background processes",
        "freeze",
        "stop",
        "force stop",
        "kill",
        "third party",
    )

    private val INSTALL_ACTION_TOKENS = listOf(
        "install",
        "do you want to install",
        "install this app",
    )

    /**
     * Evaluates extracted lowercase texts/content-descriptions and view IDs from a Settings
     * or Process Manager window to decide whether a tamper attempt is occurring.
     */
    fun isTamperScreen(
        packageName: String,
        appName: String,
        accessibilityDescription: String,
        nodeTexts: List<String>,
        adminNameText: String?,
        isTamperProtectionActive: Boolean,
        blockNewAppInstalls: Boolean,
    ): Boolean {
        if (!isTamperProtectionActive && !blockNewAppInstalls) return false

        val normalizedTexts = nodeTexts.map { it.trim().lowercase() }.filter { it.isNotEmpty() }
        val appNameLower = appName.trim().lowercase()
        val descLower = accessibilityDescription.trim().lowercase()

        // 1. Optional new-app installation blocking (#183)
        if (blockNewAppInstalls && packageName in INSTALLER_PACKAGES) {
            // Never block installing/updating Mindful itself if outside tamper; block installing new apps
            val mentionsInstall = normalizedTexts.any { txt ->
                INSTALL_ACTION_TOKENS.any { token -> txt == token || txt.contains(token) }
            }
            if (mentionsInstall) return true
        }

        if (!isTamperProtectionActive) return false

        // 2. Device Admin deactivation page (#178, #265)
        if (adminNameText?.trim()?.equals(appName.trim(), ignoreCase = true) == true) {
            return true
        }

        // 3. Mindful's Accessibility Settings page (#265, #252)
        val mentionsApp = normalizedTexts.any { it == appNameLower || it.contains(appNameLower) }
        if (mentionsApp && descLower.isNotEmpty() && normalizedTexts.any { it.contains(descLower) }) {
            return true
        }

        // 4. App Info / Disable / Uninstall / Force Stop / Special Permissions for Mindful
        //    Covers AOSP, Pixel Android 15/16, GrapheneOS (#293), Samsung One UI, HyperOS (#174, #178, #252)
        if (mentionsApp && packageName in MONITORED_TAMPER_PACKAGES) {
            val hasDangerAction = normalizedTexts.any { txt ->
                APP_INFO_DANGER_TOKENS.any { token -> txt.contains(token) }
            }
            if (hasDangerAction) return true
        }

        // 5. OEM Process Manager / Running Services showing Mindful (#287)
        if (mentionsApp && packageName != SYSTEM_SETTINGS_PACKAGE && packageName in MONITORED_TAMPER_PACKAGES) {
            val hasProcessStop = normalizedTexts.any { txt ->
                PROCESS_MANAGER_STOP_TOKENS.any { token -> txt.contains(token) }
            }
            if (hasProcessStop) return true
        }

        // 6. System Date & Time manipulation screen (#201, #287, #296)
        if (packageName == SYSTEM_SETTINGS_PACKAGE) {
            var dateTimeMatches = 0
            for (txt in normalizedTexts) {
                if (DATE_TIME_TAMPER_TOKENS.any { token -> txt.contains(token) }) {
                    dateTimeMatches++
                    if (dateTimeMatches >= 2) return true
                }
            }
        }

        return false
    }
}

class DeviceFeaturesManager(
    private val context: Context,
    private val blockedContentGoBack: () -> Unit,
) {
    /**
     * Checks if a tamper-protected system/installer screen is open and immediately navigates away.
     * Runs independently of Wellbeing content blockers (#265).
     */
    fun blockFeatures(
        packageName: String,
        node: AccessibilityNodeInfo,
        wellbeing: Wellbeing,
    ) {
        val isTamperActive =
            PermissionsHelper.getAndAskAdminPermission(context, false) ||
                SharedPrefsHelper.getSetTamperProtectionEnabled(context, null)
        val blockInstalls = SharedPrefsHelper.getSetBlockNewAppInstalls(context, null)

        if (!isTamperActive && !blockInstalls) return

        val appName = context.getString(R.string.app_name)
        val accessibilityDesc = context.getString(R.string.accessibility_description)

        val adminNameText = runCatching {
            node.findAccessibilityNodeInfosByViewId("com.android.settings:id/admin_name")
                .firstOrNull()?.text?.toString()
        }.getOrNull()

        val collectedTexts = ArrayList<String>(64)
        collectNodeTexts(node, collectedTexts, maxNodes = 160)

        val shouldBlock = TamperProtectionMatcher.isTamperScreen(
            packageName = packageName,
            appName = appName,
            accessibilityDescription = accessibilityDesc,
            nodeTexts = collectedTexts,
            adminNameText = adminNameText,
            isTamperProtectionActive = isTamperActive,
            blockNewAppInstalls = blockInstalls,
        )

        if (shouldBlock) {
            blockedContentGoBack.invoke()
        }
    }

    private fun collectNodeTexts(
        root: AccessibilityNodeInfo,
        out: MutableList<String>,
        maxNodes: Int,
    ) {
        val queue = ArrayDeque<AccessibilityNodeInfo>()
        queue.add(root)
        var visited = 0
        while (queue.isNotEmpty() && visited < maxNodes) {
            val current = queue.removeFirst()
            visited++
            current.text?.toString()?.takeIf { it.isNotBlank() }?.let { out.add(it) }
            current.contentDescription?.toString()?.takeIf { it.isNotBlank() }?.let { out.add(it) }
            val count = current.childCount
            for (i in 0 until count) {
                current.getChild(i)?.let { queue.addLast(it) }
            }
        }
    }
}
