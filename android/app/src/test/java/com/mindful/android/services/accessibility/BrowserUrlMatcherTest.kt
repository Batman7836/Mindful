package com.mindful.android.services.accessibility

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class BrowserUrlMatcherTest {

    @Test
    fun extractsUrlFromFirefoxComposeAddressBarContentDescription() {
        // #327 & #285: Firefox Android 152+ Jetpack Compose ADDRESSBAR_URL_BOX puts URL in contentDescription
        val url = BrowserUrlMatcher.extractUrlFromSnapshots(
            listOf(
                BrowserUrlMatcher.NodeSnapshot(
                    viewId = "ADDRESSBAR_URL_BOX",
                    className = "android.view.View",
                    text = null,
                    contentDescription = "instagram.com, Search or enter address",
                    isFocused = false,
                )
            )
        )
        assertEquals("instagram.com", url)
    }

    @Test
    fun extractsUrlFromArcSearchAndOperaMini() {
        // #289: Arc Search toolbar EditText / search box
        val arcUrl = BrowserUrlMatcher.extractUrlFromSnapshots(
            listOf(
                BrowserUrlMatcher.NodeSnapshot(
                    viewId = "company.thebrowser.arc:id/search_box_text",
                    className = "android.widget.TextView",
                    text = "https://example-nsfw.com/videos",
                    contentDescription = null,
                )
            )
        )
        assertEquals("https://example-nsfw.com/videos", arcUrl)

        // #314: Opera Mini address bar
        val operaUrl = BrowserUrlMatcher.extractUrlFromSnapshots(
            listOf(
                BrowserUrlMatcher.NodeSnapshot(
                    viewId = "com.opera.mini.native:id/url_field",
                    className = "android.widget.EditText",
                    text = "m.adultsite.org/page",
                    contentDescription = null,
                )
            )
        )
        assertEquals("m.adultsite.org/page", operaUrl)
    }

    @Test
    fun matchesBlockedDomainsSubdomainsAndPaths() {
        val blocked = setOf("instagram.com", "reddit.com/r/pics")

        assertTrue(BrowserUrlMatcher.isHostOrUrlBlocked("www.instagram.com", "https://www.instagram.com/feed", blocked))
        assertTrue(BrowserUrlMatcher.isHostOrUrlBlocked("m.instagram.com", "https://m.instagram.com/", blocked))
        assertTrue(BrowserUrlMatcher.isHostOrUrlBlocked("reddit.com", "https://www.reddit.com/r/pics/comments/123", blocked))
        assertFalse(BrowserUrlMatcher.isHostOrUrlBlocked("reddit.com", "https://www.reddit.com/r/programming", blocked))
    }

    @Test
    fun matchesNsfwSubdomainsAndKeywords() {
        val nsfwMap = mapOf("badsite.com" to true)
        assertTrue(BrowserUrlMatcher.isNsfwDomain("cdn.mobile.badsite.com", nsfwMap))
        assertFalse(BrowserUrlMatcher.isNsfwDomain("goodsite.com", nsfwMap))

        assertTrue(BrowserUrlMatcher.matchesBlockedKeyword("https://news.com/gossip-story", listOf("gossip")))
        assertFalse(BrowserUrlMatcher.matchesBlockedKeyword("https://docs.flutter.dev", listOf("gossip")))
    }
}
