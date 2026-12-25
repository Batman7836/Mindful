package com.mindful.android.services.accessibility

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class ShortsNodeMatcherTest {

    @Test
    fun instagramReelsDoesNotBlockHomeFeedOrDirectMessages() {
        // #324: Cached/inline clips_video_container on Home Feed must NOT trigger Reels block!
        val homeFeedNodes = listOf(
            ShortsNodeMatcher.NodeInfo("com.instagram.android:id/feed_tab", null, "Home", isSelected = true, isVisibleToUser = true),
            ShortsNodeMatcher.NodeInfo("com.instagram.android:id/clips_video_container", null, null, isSelected = false, isVisibleToUser = true),
        )
        assertFalse(ShortsNodeMatcher.isInstagramReelsActive(homeFeedNodes))

        // Direct Messages / Inbox must NEVER trigger Reels block
        val dmNodes = listOf(
            ShortsNodeMatcher.NodeInfo("com.instagram.android:id/row_inbox_container", null, null, isVisibleToUser = true),
            ShortsNodeMatcher.NodeInfo("com.instagram.android:id/clips_video_container", null, null, isVisibleToUser = true),
        )
        assertFalse(ShortsNodeMatcher.isInstagramReelsActive(dmNodes))

        // Offscreen hidden clips_video_container must NOT trigger Reels block
        val hiddenNodes = listOf(
            ShortsNodeMatcher.NodeInfo("com.instagram.android:id/clips_video_container", null, null, isVisibleToUser = false),
        )
        assertFalse(ShortsNodeMatcher.isInstagramReelsActive(hiddenNodes))

        // Actual Reels tab selected MUST trigger Reels block
        val reelsTabNodes = listOf(
            ShortsNodeMatcher.NodeInfo("com.instagram.android:id/clips_tab", null, "Reels", isSelected = true, isVisibleToUser = true),
            ShortsNodeMatcher.NodeInfo("com.instagram.android:id/clips_viewer_view_pager", null, null, isVisibleToUser = true),
        )
        assertTrue(ShortsNodeMatcher.isInstagramReelsActive(reelsTabNodes))
    }

    @Test
    fun detectsSnapchatSpotlightModernAndLegacyLayouts() {
        // #342, #309, #288: Selected Spotlight tab or new spotlight player controls
        assertTrue(
            ShortsNodeMatcher.isSnapchatSpotlightActive(
                listOf(
                    ShortsNodeMatcher.NodeInfo("com.snapchat.android:id/ngs_spotlight_icon_container", null, "Spotlight", isSelected = true, isVisibleToUser = true),
                )
            )
        )
        assertTrue(
            ShortsNodeMatcher.isSnapchatSpotlightActive(
                listOf(
                    ShortsNodeMatcher.NodeInfo("com.snapchat.android:id/spotlight_action_bar", null, null, isVisibleToUser = true),
                )
            )
        )
        assertFalse(
            ShortsNodeMatcher.isSnapchatSpotlightActive(
                listOf(
                    ShortsNodeMatcher.NodeInfo("com.snapchat.android:id/ngs_spotlight_icon_container", null, "Spotlight", isSelected = false, isVisibleToUser = true),
                )
            )
        )
    }

    @Test
    fun detectsFacebookReelsMultilingualAndViewIds() {
        // #197: Reels tab selected or Reels chrome + comment control
        assertTrue(
            ShortsNodeMatcher.isFacebookReelsActive(
                listOf(
                    ShortsNodeMatcher.NodeInfo(null, "Reels", "Reels", isSelected = true, isVisibleToUser = true),
                )
            )
        )
        assertTrue(
            ShortsNodeMatcher.isFacebookReelsActive(
                listOf(
                    ShortsNodeMatcher.NodeInfo(null, "Reels", "Original audio", isVisibleToUser = true),
                    ShortsNodeMatcher.NodeInfo(null, "Añadir un comentario", null, isVisibleToUser = true),
                )
            )
        )
    }

    @Test
    fun detectsWhatsAppUpdatesAndLineVoom() {
        // #248 & #78
        assertTrue(
            ShortsNodeMatcher.isWhatsAppUpdatesTabActive(
                listOf(
                    ShortsNodeMatcher.NodeInfo("com.whatsapp:id/updates_tab", "Updates", "Updates", isSelected = true, isVisibleToUser = true),
                )
            )
        )
        assertTrue(
            ShortsNodeMatcher.isLineVoomActive(
                listOf(
                    ShortsNodeMatcher.NodeInfo("jp.naver.line.android:id/bnb_voom_tab", "VOOM", "VOOM", isSelected = true, isVisibleToUser = true),
                )
            )
        )
    }
}
