package com.mindful.android.services.accessibility

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class AccessibilityWindowFilterTest {

    @Test
    fun excludesPictureInPictureWindowSoYouTubeCannotTrapOverlayOnHome() {
        val result = AccessibilityWindowFilter.filterWindows(
            candidates = listOf(
                AccessibilityWindowFilter.WindowCandidate(
                    packageName = "com.sec.android.app.launcher",
                    isApplicationWindow = true,
                    isInPictureInPictureMode = false,
                ),
                AccessibilityWindowFilter.WindowCandidate(
                    packageName = "com.google.android.youtube",
                    isApplicationWindow = true,
                    isInPictureInPictureMode = true,
                ),
            ),
            selfPackageName = "com.mindful.android",
        )

        assertEquals(listOf("com.sec.android.app.launcher"), result.activePackages)
        assertFalse(result.isMultiWindow)
        assertEquals(listOf("com.google.android.youtube"), result.pipPackages)
    }

    @Test
    fun stillDetectsGenuineSplitScreenAndFloatingWindows() {
        val result = AccessibilityWindowFilter.filterWindows(
            candidates = listOf(
                AccessibilityWindowFilter.WindowCandidate(
                    packageName = "com.android.chrome",
                    isApplicationWindow = true,
                    isInPictureInPictureMode = false,
                ),
                AccessibilityWindowFilter.WindowCandidate(
                    packageName = "com.google.android.youtube",
                    isApplicationWindow = true,
                    isInPictureInPictureMode = false,
                ),
                AccessibilityWindowFilter.WindowCandidate(
                    packageName = "com.mindful.android",
                    isApplicationWindow = true,
                    isInPictureInPictureMode = false,
                ),
            ),
            selfPackageName = "com.mindful.android",
        )

        assertEquals(listOf("com.android.chrome", "com.google.android.youtube"), result.activePackages)
        assertTrue(result.isMultiWindow)
        assertTrue(result.pipPackages.isEmpty())
    }
}
