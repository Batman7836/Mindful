package com.mindful.android.services.accessibility

import com.mindful.android.AppConstants.SYSTEM_SETTINGS_PACKAGE
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class TamperProtectionMatcherTest {

    @Test
    fun blocksGrapheneOsAndAndroid16AppInfoDisableAndUninstall() {
        // #174, #178, #293: App Info page for Mindful with Disable / Uninstall / Force stop buttons
        assertTrue(
            TamperProtectionMatcher.isTamperScreen(
                packageName = SYSTEM_SETTINGS_PACKAGE,
                appName = "Mindful",
                accessibilityDescription = "Mindful accessibility service",
                nodeTexts = listOf("App info", "Mindful", "Open", "Disable", "Force stop"),
                adminNameText = null,
                isTamperProtectionActive = true,
                blockNewAppInstalls = false,
            )
        )
        assertTrue(
            TamperProtectionMatcher.isTamperScreen(
                packageName = SYSTEM_SETTINGS_PACKAGE,
                appName = "Mindful",
                accessibilityDescription = "Mindful accessibility service",
                nodeTexts = listOf("Mindful", "Disable & uninstall", "Device admin app"),
                adminNameText = null,
                isTamperProtectionActive = true,
                blockNewAppInstalls = false,
            )
        )
    }

    @Test
    fun blocksDateAndTimeManipulationSettings() {
        // #201, #287, #296: User opens Date & Time to jump clock to 12:00 AM
        assertTrue(
            TamperProtectionMatcher.isTamperScreen(
                packageName = SYSTEM_SETTINGS_PACKAGE,
                appName = "Mindful",
                accessibilityDescription = "Mindful accessibility service",
                nodeTexts = listOf("Date & time", "Set time automatically", "Set date", "Set time"),
                adminNameText = null,
                isTamperProtectionActive = true,
                blockNewAppInstalls = false,
            )
        )
    }

    @Test
    fun blocksOemProcessManagerTargetingMindful() {
        // #287: OEM Process Manager showing Freeze / Stop on Mindful
        assertTrue(
            TamperProtectionMatcher.isTamperScreen(
                packageName = "com.oplus.athena",
                appName = "Mindful",
                accessibilityDescription = "Mindful accessibility service",
                nodeTexts = listOf("Process Manager", "Third Party Applications", "Mindful", "Freeze", "Stop"),
                adminNameText = null,
                isTamperProtectionActive = true,
                blockNewAppInstalls = false,
            )
        )
    }

    @Test
    fun doesNotBlockNormalSettingsScreens() {
        // Normal Wi-Fi or Display settings must NOT be blocked
        assertFalse(
            TamperProtectionMatcher.isTamperScreen(
                packageName = SYSTEM_SETTINGS_PACKAGE,
                appName = "Mindful",
                accessibilityDescription = "Mindful accessibility service",
                nodeTexts = listOf("Display", "Brightness level", "Dark theme", "Screen timeout"),
                adminNameText = null,
                isTamperProtectionActive = true,
                blockNewAppInstalls = false,
            )
        )
    }

    @Test
    fun blocksAppInstallerWhenBlockNewAppInstallsIsEnabled() {
        // #183: Prevent installing new distracting apps via APK / Play Store
        assertTrue(
            TamperProtectionMatcher.isTamperScreen(
                packageName = "com.google.android.packageinstaller",
                appName = "Mindful",
                accessibilityDescription = "Mindful accessibility service",
                nodeTexts = listOf("Tor Browser", "Do you want to install this app?", "Cancel", "Install"),
                adminNameText = null,
                isTamperProtectionActive = false,
                blockNewAppInstalls = true,
            )
        )
    }
}
