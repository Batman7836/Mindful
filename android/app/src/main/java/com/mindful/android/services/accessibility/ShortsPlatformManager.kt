package com.mindful.android.services.accessibility

import android.content.Context
import android.os.SystemClock
import android.util.Log
import android.view.accessibility.AccessibilityNodeInfo
import com.mindful.android.AppConstants.FACEBOOK_PACKAGE
import com.mindful.android.AppConstants.INSTAGRAM_PACKAGE
import com.mindful.android.AppConstants.REDDIT_PACKAGE
import com.mindful.android.AppConstants.SNAPCHAT_PACKAGE
import com.mindful.android.AppConstants.YOUTUBE_CLIENT_PACKAGE_SUFFIX
import com.mindful.android.AppConstants.YOUTUBE_PACKAGE
import com.mindful.android.enums.PlatformFeatures
import com.mindful.android.helpers.storage.SharedPrefsHelper
import com.mindful.android.models.Wellbeing
import org.jetbrains.annotations.Contract

/**
 * Pure, testable Accessibility node matcher for short-form video platforms & distracting tabs:
 * - Instagram Reels (surgically excludes Home Feed & Direct Messages on Android 15/16 #324)
 * - Snapchat Spotlight (#342, #309, #288)
 * - Facebook Reels (#197)
 * - YouTube Shorts, Reddit Shorts
 * - WhatsApp Updates tab (#248) and LINE VOOM (#78)
 */
object ShortsNodeMatcher {
    const val WHATSAPP_PACKAGE = "com.whatsapp"
    const val WHATSAPP_BUSINESS_PACKAGE = "com.whatsapp.w4b"
    const val LINE_PACKAGE = "jp.naver.line.android"

    data class NodeInfo(
        val viewId: String?,
        val text: String?,
        val contentDescription: String?,
        val isSelected: Boolean = false,
        val isVisibleToUser: Boolean = true,
    )

    /**
     * Instagram Reels surgical detection (#324):
     * On Android 15/16 & recent Instagram builds, `clips_video_container` can remain cached
     * offscreen or inside inline feed cards while on Home Feed or DMs.
     * Only return true when actually viewing fullscreen Reels (Reels tab selected OR visible
     * fullscreen Reels viewer without Home Feed / Direct Inbox active).
     */
    fun isInstagramReelsActive(nodes: List<NodeInfo>): Boolean {
        val visible = nodes.filter { it.isVisibleToUser }

        // If Direct Inbox / Chat is visibly open, NEVER treat as Reels (#324)
        val isInDirectMessages = visible.any { n ->
            val id = n.viewId ?: ""
            id.endsWith(":id/row_inbox_container") ||
                id.endsWith(":id/direct_thread_header") ||
                id.endsWith(":id/row_thread_composer_edittext")
        }
        if (isInDirectMessages) return false

        // Positive signal 1: Reels bottom navigation tab is actively selected
        val isReelsTabSelected = visible.any { n ->
            n.isSelected && (
                (n.viewId?.endsWith(":id/clips_tab") == true) ||
                    n.contentDescription?.equals("Reels", ignoreCase = true) == true
                )
        }
        if (isReelsTabSelected) return true

        // If Home Feed tab is explicitly selected, inline feed video previews must NOT trigger Reels block (#324)
        val isHomeFeedSelected = visible.any { n ->
            n.isSelected && (
                (n.viewId?.endsWith(":id/feed_tab") == true) ||
                    n.contentDescription?.equals("Home", ignoreCase = true) == true
                )
        }
        if (isHomeFeedSelected) return false

        // Positive signal 2: Fullscreen Reels viewer pager / UFI controls visibly rendered
        val hasVisibleClipsViewer = visible.any { n ->
            val id = n.viewId ?: ""
            id.endsWith(":id/clips_viewer_view_pager") ||
                id.endsWith(":id/clips_ufi_component") ||
                id.endsWith(":id/clips_video_container")
        }
        return hasVisibleClipsViewer
    }

    /**
     * Snapchat Spotlight detection (#342, #309, #288):
     * Handles both legacy view IDs and modern obfuscated Spotlight tab/player structures.
     */
    fun isSnapchatSpotlightActive(nodes: List<NodeInfo>): Boolean {
        val visible = nodes.filter { it.isVisibleToUser }
        return visible.any { n ->
            val id = n.viewId ?: ""
            val desc = n.contentDescription?.lowercase() ?: ""
            val txt = n.text?.lowercase() ?: ""

            // Direct Spotlight player view IDs
            id.endsWith(":id/spotlight_card_static_thumbnail") ||
                id.endsWith(":id/spotlight_view_count") ||
                id.endsWith(":id/spotlight_caption") ||
                id.endsWith(":id/spotlight_subscribe_button") ||
                id.endsWith(":id/spotlight_action_bar") ||
                id.endsWith(":id/spotlight_feed_container") ||
                // Selected Spotlight bottom tab (obfuscation-resilient)
                (n.isSelected && (
                    id.endsWith(":id/ngs_spotlight_icon_container") ||
                        id.endsWith(":id/spotlight_tab") ||
                        desc == "spotlight" ||
                        desc.startsWith("spotlight,") ||
                        txt == "spotlight"
                    ))
        }
    }

    /**
     * Facebook Reels detection (#197):
     * Multi-signal, language-resilient detection using Reels tab selection, Reels view IDs,
     * and multilingual comment/remix controls.
     */
    fun isFacebookReelsActive(nodes: List<NodeInfo>): Boolean {
        val visible = nodes.filter { it.isVisibleToUser }

        val fbReelsCommentHints = listOf(
            "add a comment",
            "write a comment",
            "कमेंट जोड़ें",
            "añadir un comentario",
            "ajouter un commentaire",
            "kommentar hinzufügen",
            "إضافة تعليق",
        )

        var hasReelsChrome = false
        var hasCommentAction = false

        for (n in visible) {
            val id = n.viewId?.lowercase() ?: ""
            val desc = n.contentDescription?.lowercase() ?: ""
            val txt = n.text?.lowercase() ?: ""

            if (id.contains("fb_shorts") || id.contains("reels_viewer") || id.contains("reel_player")) {
                return true
            }
            if (n.isSelected && (desc == "reels" || txt == "reels" || desc.startsWith("reels,"))) {
                return true
            }
            if (desc.contains("remix this reel") || desc.contains("original audio") || txt == "reels") {
                hasReelsChrome = true
            }
            if (fbReelsCommentHints.any { hint -> txt.contains(hint) || desc.contains(hint) }) {
                hasCommentAction = true
            }
        }
        return hasReelsChrome && hasCommentAction
    }

    /**
     * WhatsApp Updates / Channels tab detection (#248).
     */
    fun isWhatsAppUpdatesTabActive(nodes: List<NodeInfo>): Boolean {
        val visible = nodes.filter { it.isVisibleToUser }
        return visible.any { n ->
            val id = n.viewId ?: ""
            val desc = n.contentDescription?.lowercase() ?: ""
            val txt = n.text?.lowercase() ?: ""
            (n.isSelected && (
                id.endsWith(":id/updates_tab") ||
                    id.endsWith(":id/status_tab") ||
                    desc == "updates" ||
                    txt == "updates"
                )) ||
                id.endsWith(":id/newsletter_directory_entry_point") ||
                id.endsWith(":id/status_list")
        }
    }

    /**
     * LINE VOOM tab/feed detection (#78).
     */
    fun isLineVoomActive(nodes: List<NodeInfo>): Boolean {
        val visible = nodes.filter { it.isVisibleToUser }
        return visible.any { n ->
            val id = n.viewId?.lowercase() ?: ""
            val desc = n.contentDescription?.lowercase() ?: ""
            val txt = n.text?.lowercase() ?: ""
            id.contains("voom") ||
                (n.isSelected && (desc.contains("voom") || txt == "voom"))
        }
    }
}

class ShortsPlatformManager(
    private val context: Context,
    private val blockedContentGoBack: () -> Unit,
) {

    private var lastTimeShortsEvent = 0L
    private var lastTimeSaved = 0L
    private var shortContentScreenTime = SharedPrefsHelper.getSetShortsScreenTimeMs(context, null)

    // Rolling timestamps (elapsedRealtime ms) of distinct reels watched for per-hour limit (#291)
    private val reelsWatchedTimestamps = ArrayDeque<Long>()
    private var lastReelScrollRecordedMs = 0L

    fun resetShortsScreenTime() {
        shortContentScreenTime = 0L
        reelsWatchedTimestamps.clear()
        SharedPrefsHelper.getSetShortsScreenTimeMs(context, 0L)
    }

    /**
     * Checks if a blocked short-form content feature is open and applies restrictions.
     */
    fun blockDistraction(
        packageName: String,
        node: AccessibilityNodeInfo,
        wellbeing: Wellbeing,
    ) {
        val resolvedPackage =
            if (packageName.contains(YOUTUBE_CLIENT_PACKAGE_SUFFIX)) YOUTUBE_PACKAGE
            else packageName

        val blockedFeatures = wellbeing.blockedFeatures

        // WhatsApp Updates (#248) & LINE VOOM (#78) via optional feature flags in SharedPrefs
        if (resolvedPackage == ShortsNodeMatcher.WHATSAPP_PACKAGE ||
            resolvedPackage == ShortsNodeMatcher.WHATSAPP_BUSINESS_PACKAGE
        ) {
            if (SharedPrefsHelper.getSetBlockWhatsAppUpdates(context, null)) {
                val snapshots = collectNodeInfos(node, maxNodes = 80)
                if (ShortsNodeMatcher.isWhatsAppUpdatesTabActive(snapshots)) {
                    blockedContentGoBack.invoke()
                }
            }
            return
        }

        if (resolvedPackage == ShortsNodeMatcher.LINE_PACKAGE) {
            if (SharedPrefsHelper.getSetBlockLineVoom(context, null)) {
                val snapshots = collectNodeInfos(node, maxNodes = 80)
                if (ShortsNodeMatcher.isLineVoomActive(snapshots)) {
                    blockedContentGoBack.invoke()
                }
            }
            return
        }

        val isFeatureOpen = when (resolvedPackage) {
            INSTAGRAM_PACKAGE -> isInstagramFeatureOpen(node, blockedFeatures)
            SNAPCHAT_PACKAGE -> isSnapchatFeatureOpen(node, blockedFeatures)
            FACEBOOK_PACKAGE -> isFacebookFeatureOpen(node, blockedFeatures)
            REDDIT_PACKAGE -> isRedditFeatureOpen(node, blockedFeatures)
            YOUTUBE_PACKAGE -> isYoutubeFeatureOpen(node, blockedFeatures)
            else -> false
        }

        if (isFeatureOpen) {
            maxAllowedDuration[resolvedPackage]?.let {
                updateShortsScreenTime(wellbeing.allowedShortsTimeMs, it)
            }
        }
    }

    fun checkAndBlockShortsOnBrowser(wellbeing: Wellbeing, url: String): Boolean {
        when {
            PlatformFeatures.INSTAGRAM_REELS in wellbeing.blockedFeatures
                    && doesUrlContainsAnyElement(mInstaReelUrls, url) -> true

            PlatformFeatures.INSTAGRAM_EXPLORE in wellbeing.blockedFeatures
                    && doesUrlContainsAnyElement(mInstaExploreUrls, url) -> true

            PlatformFeatures.YOUTUBE_SHORTS in wellbeing.blockedFeatures
                    && doesUrlContainsAnyElement(mYtShortUrls, url) -> true

            PlatformFeatures.FACEBOOK_REELS in wellbeing.blockedFeatures
                    && doesUrlContainsAnyElement(mFbReelUrls, url) -> true

            PlatformFeatures.SNAPCHAT_SPOTLIGHT in wellbeing.blockedFeatures
                    && doesUrlContainsAnyElement(mSnapSpotlightUrls, url) -> true

            PlatformFeatures.SNAPCHAT_DISCOVER in wellbeing.blockedFeatures
                    && doesUrlContainsAnyElement(mSnapDiscoverUrls, url) -> true

            else -> false
        }.let {
            if (it) {
                updateShortsScreenTime(wellbeing.allowedShortsTimeMs)
                return true
            }
        }

        return false
    }

    private fun updateShortsScreenTime(
        allowedShortContentTimeMs: Long,
        maxAllowedDuration: Long = 30 * 1000L,
    ) {
        val currentTime = SystemClock.elapsedRealtime()

        // Optional Reels-per-hour limit (#291)
        val reelsPerHourLimit = SharedPrefsHelper.getSetReelsPerHourLimit(context, null)
        if (reelsPerHourLimit > 0) {
            val oneHourAgo = currentTime - 3_600_000L
            while (reelsWatchedTimestamps.isNotEmpty() && reelsWatchedTimestamps.first() < oneHourAgo) {
                reelsWatchedTimestamps.removeFirst()
            }
            // Count a distinct reel transition at most once every 3 seconds
            if (currentTime - lastReelScrollRecordedMs >= 3_000L) {
                reelsWatchedTimestamps.addLast(currentTime)
                lastReelScrollRecordedMs = currentTime
            }
            if (reelsWatchedTimestamps.size > reelsPerHourLimit) {
                blockedContentGoBack.invoke()
                return
            }
        }

        // Check if daily shorts time limit is exhausted
        if (allowedShortContentTimeMs < 0 || shortContentScreenTime > (allowedShortContentTimeMs + SAVING_INTERVAL_MS)) {
            blockedContentGoBack.invoke()
            return
        }

        val elapsedTime = if (lastTimeShortsEvent != 0L) maxOf(0L, currentTime - lastTimeShortsEvent) else 0L
        shortContentScreenTime += (if (elapsedTime <= maxAllowedDuration) elapsedTime else 0L)
        lastTimeShortsEvent = currentTime

        if (lastTimeSaved == 0L || (currentTime - lastTimeSaved) > SAVING_INTERVAL_MS) {
            SharedPrefsHelper.getSetShortsScreenTimeMs(context, shortContentScreenTime)
            lastTimeSaved = currentTime
            Log.d(
                TAG,
                "checkTimerAndBlockShortContent: shorts time saved: " + (shortContentScreenTime / 1000L) + " seconds"
            )
        }
    }

    companion object {
        private const val TAG = "Mindful.ShortsPlatformManager"
        private const val SAVING_INTERVAL_MS = (30 * 1000L)

        private val maxAllowedDuration = mapOf(
            INSTAGRAM_PACKAGE to (90 * 1000L),
            SNAPCHAT_PACKAGE to (60 * 1000L),
            FACEBOOK_PACKAGE to (90 * 1000L),
            REDDIT_PACKAGE to (60 * 1000L),
            YOUTUBE_PACKAGE to (3 * 60 * 1000L),
        )

        private val mInstaReelUrls = listOf("instagram.com/reels/", "m.instagram.com/reels/", "instagram.com/reel/")
        private val mInstaExploreUrls = listOf("instagram.com/explore/", "m.instagram.com/explore/")
        private val mYtShortUrls = listOf("youtube.com/shorts/", "m.youtube.com/shorts/")
        private val mFbReelUrls = listOf("facebook.com/reel/", "m.facebook.com/reel/", "facebook.com/reels/")
        private val mSnapSpotlightUrls = listOf(
            "snapchat.com/spotlight/",
            "m.snapchat.com/spotlight/",
            "web.snapchat.com/spotlight/"
        )
        private val mSnapDiscoverUrls = listOf(
            "snapchat.com/discover/",
            "m.snapchat.com/discover/",
            "web.snapchat.com/discover/"
        )

        private fun collectNodeInfos(root: AccessibilityNodeInfo, maxNodes: Int = 100): List<ShortsNodeMatcher.NodeInfo> {
            val out = ArrayList<ShortsNodeMatcher.NodeInfo>(48)
            val queue = ArrayDeque<AccessibilityNodeInfo>()
            queue.add(root)
            var visited = 0
            while (queue.isNotEmpty() && visited < maxNodes) {
                val cur = queue.removeFirst()
                visited++
                out.add(
                    ShortsNodeMatcher.NodeInfo(
                        viewId = cur.viewIdResourceName,
                        text = cur.text?.toString(),
                        contentDescription = cur.contentDescription?.toString(),
                        isSelected = cur.isSelected,
                        isVisibleToUser = cur.isVisibleToUser,
                    )
                )
                val count = cur.childCount
                for (i in 0 until count) {
                    cur.getChild(i)?.let { queue.addLast(it) }
                }
            }
            return out
        }

        private fun isInstagramFeatureOpen(
            node: AccessibilityNodeInfo,
            blockedFeatures: Set<PlatformFeatures>,
        ): Boolean {
            if (PlatformFeatures.INSTAGRAM_EXPLORE in blockedFeatures &&
                doesNodeByIdExists(node, "com.instagram.android:id/action_bar_search_edit_text")
            ) {
                return true
            }

            if (PlatformFeatures.INSTAGRAM_REELS in blockedFeatures) {
                val nodes = collectNodeInfos(node, maxNodes = 100)
                return ShortsNodeMatcher.isInstagramReelsActive(nodes)
            }
            return false
        }

        private fun isYoutubeFeatureOpen(
            node: AccessibilityNodeInfo,
            blockedFeatures: Set<PlatformFeatures>,
        ): Boolean {
            return PlatformFeatures.YOUTUBE_SHORTS in blockedFeatures &&
                    (doesNodeByIdExists(node, "${node.packageName}:id/reel_player_underlay") ||
                        doesNodeByIdExists(node, "${node.packageName}:id/reel_recycler"))
        }

        private fun isSnapchatFeatureOpen(
            node: AccessibilityNodeInfo,
            blockedFeatures: Set<PlatformFeatures>,
        ): Boolean {
            if (PlatformFeatures.SNAPCHAT_DISCOVER in blockedFeatures &&
                doesNodeByIdExists(node, "com.snapchat.android:id/df_large_story")
            ) {
                return true
            }
            if (PlatformFeatures.SNAPCHAT_SPOTLIGHT in blockedFeatures) {
                val nodes = collectNodeInfos(node, maxNodes = 100)
                return ShortsNodeMatcher.isSnapchatSpotlightActive(nodes)
            }
            return false
        }

        private fun isFacebookFeatureOpen(
            node: AccessibilityNodeInfo,
            blockedFeatures: Set<PlatformFeatures>,
        ): Boolean {
            if (PlatformFeatures.FACEBOOK_REELS !in blockedFeatures) return false
            val nodes = collectNodeInfos(node, maxNodes = 100)
            return ShortsNodeMatcher.isFacebookReelsActive(nodes)
        }

        private fun isRedditFeatureOpen(
            node: AccessibilityNodeInfo,
            blockedFeatures: Set<PlatformFeatures>,
        ): Boolean {
            return PlatformFeatures.REDDIT_SHORTS in blockedFeatures && node.viewIdResourceName == "feed_vertical_pager"
        }

        @Contract(pure = true)
        private fun doesUrlContainsAnyElement(urlList: List<String>, url: String): Boolean {
            for (element in urlList) {
                if (url.contains(element)) return true
            }
            return false
        }

        private fun doesNodeByIdExists(node: AccessibilityNodeInfo, viewId: String): Boolean {
            return node.findAccessibilityNodeInfosByViewId(viewId).any { it.isVisibleToUser }
        }
    }
}
