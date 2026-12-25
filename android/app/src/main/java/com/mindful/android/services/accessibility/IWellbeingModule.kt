package com.mindful.android.services.accessibility

import android.view.accessibility.AccessibilityNodeInfo
import com.mindful.android.models.Wellbeing

/**
 * Modular Accessibility wellbeing module interface (aligned with #203 / PR #200).
 * Keeps Accessibility event handling cleanly separated across tracking, browser,
 * short-form content, and tamper-protection domains while preserving the registered
 * MindfulAccessibilityService component name so existing permissions remain intact.
 */
interface IWellbeingModule {
    fun onEvent(packageName: String, node: AccessibilityNodeInfo, wellbeing: Wellbeing)
    fun onMidnightReset() {}
    fun onConfigRefreshed(wellbeing: Wellbeing) {}
    fun onDispose() {}
}
