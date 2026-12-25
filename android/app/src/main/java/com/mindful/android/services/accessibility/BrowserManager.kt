package com.mindful.android.services.accessibility

import android.content.Context
import android.content.Intent
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.provider.Browser
import android.util.Log
import android.view.accessibility.AccessibilityNodeInfo
import android.widget.Toast
import androidx.core.net.toUri
import com.mindful.android.R
import com.mindful.android.helpers.SessionAndFrictionEngine
import com.mindful.android.helpers.storage.SharedPrefsHelper
import com.mindful.android.models.Wellbeing
import com.mindful.android.utils.JsonUtils
import com.mindful.android.utils.NsfwDomains
import com.mindful.android.utils.NsfwKeywords
import com.mindful.android.utils.ScheduleEvaluator
import com.mindful.android.utils.ThreadUtils
import com.mindful.android.utils.Utils
import com.mindful.android.utils.executors.Throttler

/**
 * Pure, testable URL extraction and domain/path/keyword matching logic for all Android browsers,
 * including Firefox for Android (Jetpack Compose ADDRESSBAR_URL_BOX #327, #285),
 * Arc Search (#289), Opera Mini (#314), Chrome, Brave, Edge, Samsung Internet, etc.
 */
object BrowserUrlMatcher {

    data class NodeSnapshot(
        val viewId: String?,
        val className: String?,
        val text: String?,
        val contentDescription: String?,
        val isFocused: Boolean = false,
    )

    val URL_BAR_ID_SUFFIXES: Set<String> = setOf(
        ":id/url_bar",                          // Chrome, Brave, Edge, Vivaldi, Kiwi
        ":id/mozac_browser_toolbar_url_view",   // Legacy Firefox / Mull / Fennec
        ":id/mozac_browser_toolbar_edit_url_view",
        ":id/url_bar_title",                    // Firefox Compose variants
        "ADDRESSBAR_URL_BOX",                   // Firefox Android 140+/152+ Jetpack Compose (#327)
        ":id/url",                              // Generic / Via / DuckDuckGo variants
        ":id/search",
        ":id/omnibarTextInput",                 // DuckDuckGo
        ":id/url_field",                        // Opera / Opera Mini (#314)
        ":id/address_bar_url",                  // Opera Mini variants
        ":id/url_bar_text",
        ":id/location_bar_edit_text",           // Samsung Internet
        ":id/addressbarEdit",                   // UC / OEM browsers
        ":id/bro_omnibar_address_title_text",   // Yandex
        ":id/cbn_tv_title",                     // Quetta Browser
        ":id/search_box_text",                  // Arc Search / Chromium forks (#289)
        ":id/toolbar_url",
        ":id/address_bar",
    )

    private val DOMAIN_CANDIDATE_REGEX = Regex(
        pattern = """(?:https?://)?(?:[a-zA-Z0-9-]+\.)+[a-zA-Z]{2,}(?::\d+)?(?:/[^\s]*)?"""
    )

    /**
     * Extracts a candidate URL from a list of node snapshots (checked in priority order).
     * Inspects both `text` AND `contentDescription` so Firefox Compose `ADDRESSBAR_URL_BOX` (#327)
     * and Arc Search / Opera Mini (#289, #314) are reliably captured.
     */
    fun extractUrlFromSnapshots(snapshots: List<NodeSnapshot>): String {
        // Pass 1: Known URL bar IDs (exact or suffix match, including Firefox ADDRESSBAR_URL_BOX)
        for (snap in snapshots) {
            val id = snap.viewId ?: continue
            val isKnownUrlBar = URL_BAR_ID_SUFFIXES.any { suffix ->
                id == suffix || id.endsWith(suffix)
            }
            if (!isKnownUrlBar) continue

            // Check text first, then contentDescription (Firefox 152+ puts URL in contentDescription!)
            extractDomainCandidate(snap.text)?.let { return it }
            extractDomainCandidate(snap.contentDescription)?.let { return it }
        }

        // Pass 2: Unfocused EditText containing a domain/URL (covers Arc Search, Opera Mini, custom browsers)
        for (snap in snapshots) {
            if (snap.className == "android.widget.EditText" && !snap.isFocused) {
                extractDomainCandidate(snap.text)?.let { return it }
                extractDomainCandidate(snap.contentDescription)?.let { return it }
            }
        }

        // Pass 3: Toolbar-like contentDescription explicitly labeled as address/url bar
        for (snap in snapshots) {
            val desc = snap.contentDescription ?: continue
            val lower = desc.lowercase()
            if (lower.contains("address") || lower.contains("url") || lower.contains("website")) {
                extractDomainCandidate(desc)?.let { return it }
                extractDomainCandidate(snap.text)?.let { return it }
            }
        }

        return ""
    }

    /**
     * Extracts a clean domain/URL string from a raw text or accessibility contentDescription
     * (e.g. Firefox's `"instagram.com, Search or enter address"` or `"https://example.com/path"`).
     */
    fun extractDomainCandidate(raw: String?): String? {
        if (raw.isNullOrBlank()) return null
        val trimmed = raw.trim()
        // Direct URL without spaces
        if (!trimmed.contains(" ") && trimmed.contains(".")) {
            return trimmed
        }
        // Extract first domain/URL token from descriptions like "instagram.com. Tap to edit"
        val match = DOMAIN_CANDIDATE_REGEX.find(trimmed) ?: return null
        val candidate = match.value.trimEnd('.', ',', ';', ')', ']')
        return if (candidate.contains(".")) candidate else null
    }

    /**
     * Checks if [host] or [fullUrl] matches any blocked entry (supports exact domains,
     * subdomains like `www.reddit.com` / `old.reddit.com` matching `reddit.com`,
     * and path rules like `reddit.com/r/pics` from `.txt` imports #187).
     */
    fun isHostOrUrlBlocked(
        host: String,
        fullUrl: String,
        blockedEntries: Set<String>,
    ): Boolean {
        val cleanHost = normalizeHost(host)
        val cleanUrl = fullUrl.lowercase()
            .removePrefix("https://")
            .removePrefix("http://")
            .removePrefix("www.")
            .removePrefix("m.")
            .removePrefix("mobile.")

        for (rawEntry in blockedEntries) {
            val entry = rawEntry.trim().lowercase()
                .removePrefix("https://")
                .removePrefix("http://")
                .removePrefix("www.")
                .removePrefix("m.")
                .removePrefix("mobile.")
            if (entry.isEmpty()) continue

            if (entry.contains("/")) {
                // Path-scoped rule (e.g. reddit.com/r/pics)
                if (cleanUrl == entry || cleanUrl.startsWith("$entry/") || cleanUrl.startsWith("$entry?") || cleanUrl.contains(entry)) {
                    return true
                }
            } else {
                // Domain or subdomain match
                if (cleanHost == entry || cleanHost.endsWith(".$entry")) {
                    return true
                }
            }
        }
        return false
    }

    /**
     * Checks whether [host] or any parent domain exists in the NSFW domain dictionary.
     */
    fun isNsfwDomain(host: String, nsfwDomains: Map<String, Boolean>): Boolean {
        if (nsfwDomains.isEmpty()) return false
        var current = normalizeHost(host)
        while (current.contains(".")) {
            if (nsfwDomains[current] == true) return true
            val dot = current.indexOf('.')
            if (dot < 0 || dot + 1 >= current.length) break
            current = current.substring(dot + 1)
        }
        return false
    }

    /**
     * Checks if URL or page text matches any user-configured blocked keyword (#234).
     */
    fun matchesBlockedKeyword(url: String, keywords: Collection<String>): Boolean {
        if (keywords.isEmpty()) return false
        val lowerUrl = url.lowercase()
        return keywords.any { kw ->
            val trimmed = kw.trim().lowercase()
            trimmed.isNotEmpty() && lowerUrl.contains(trimmed)
        }
    }

    fun normalizeHost(host: String): String {
        return host.trim().lowercase()
            .removePrefix("www.")
            .removePrefix("mobile.")
            .removePrefix("m.")
            .substringBefore(':')
    }
}

class BrowserManager(
    private val context: Context,
    private val shortsPlatformManager: ShortsPlatformManager,
    private val blockedContentGoBack: () -> Unit,
) {
    private var mLastRedirectedUrl = ""
    private val throttler: Throttler = Throttler(1000L)
    private val sessionEngine: SessionAndFrictionEngine = SessionAndFrictionEngine()

    fun resetDailyWebsiteLimits() {
        sessionEngine.resetDailyCounters()
    }

    /**
     * Blocks access to websites, keywords, and short-form content across all modern Android browsers.
     */
    fun blockDistraction(
        packageName: String,
        node: AccessibilityNodeInfo,
        wellbeing: Wellbeing,
    ) {
        // Ensure NSFW domains are initialized whenever blockNsfwSites is enabled (#332)
        if (wellbeing.blockNsfwSites && nsfwDomains.isEmpty()) {
            initializeNsfwDomains()
        }

        var url = extractBrowserUrl(node, packageName)

        // Return if url is empty or does not contain dot or have space
        if (url.isBlank() || url.contains(" ") || !url.contains(".")) return

        // Clean Google AMP wrapper
        url = url.replace("google.com/amp/s/amp.", "")

        val host = Utils.parseHostNameFromUrl(url) ?: return

        // Evaluate advanced website rules (keywords #234, per-website limits/schedules #50/#310/#323)
        val advConfig = SharedPrefsHelper.readAdvancedConfigObject(context)
        val blockedKeywords = JsonUtils.parseStringSet(
            advConfig.optJSONArray("blockedKeywords")?.toString()
        )
        val websiteRuleBlocked = evaluatePerWebsiteRules(advConfig, host)

        when {
            BrowserUrlMatcher.isHostOrUrlBlocked(host, url, wellbeing.blockedWebsites)
                    || BrowserUrlMatcher.isHostOrUrlBlocked(host, url, wellbeing.nsfwWebsites)
                    || (wellbeing.blockNsfwSites && BrowserUrlMatcher.isNsfwDomain(host, nsfwDomains))
                    || BrowserUrlMatcher.matchesBlockedKeyword(url, blockedKeywords)
                    || websiteRuleBlocked
                -> {
                Log.d(TAG, "blockDistraction: Blocked website/keyword $host opened in $packageName")
                blockedContentGoBack.invoke()
            }

            // Block short form content in browser
            shortsPlatformManager.checkAndBlockShortsOnBrowser(wellbeing, url) -> return

            // Activate safe search if NSFW is blocked
            wellbeing.blockNsfwSites -> applySafeSearch(packageName, url, host)
        }
    }

    private fun evaluatePerWebsiteRules(advConfig: org.json.JSONObject, host: String): Boolean {
        val rulesArr = advConfig.optJSONArray("websiteRules") ?: return false
        val cleanHost = BrowserUrlMatcher.normalizeHost(host)
        val nowWall = System.currentTimeMillis()
        val nowElapsed = SystemClock.elapsedRealtime()

        for (i in 0 until rulesArr.length()) {
            val item = rulesArr.optJSONObject(i) ?: continue
            val ruleHost = BrowserUrlMatcher.normalizeHost(item.optString("host", ""))
            if (ruleHost.isEmpty()) continue
            if (cleanHost != ruleHost && !cleanHost.endsWith(".$ruleHost")) continue

            val dailyLimitSec = item.optInt("dailyLimitSec", 0)
            val windowsArr = item.optJSONArray("activeWindows")
            val windows = mutableListOf<ScheduleEvaluator.TimeWindow>()
            if (windowsArr != null) {
                for (w in 0 until windowsArr.length()) {
                    val wo = windowsArr.optJSONObject(w) ?: continue
                    windows.add(
                        ScheduleEvaluator.TimeWindow(
                            startTodMin = wo.optInt("startTodMin", 0),
                            endTodMin = wo.optInt("endTodMin", 0),
                        )
                    )
                }
            }
            val rule = SessionAndFrictionEngine.WebsiteRule(
                host = ruleHost,
                dailyLimitSec = dailyLimitSec,
                activeWindows = windows,
            )
            if (sessionEngine.recordAndShouldBlockWebsite(ruleHost, rule, nowWall, nowElapsed)) {
                return true
            }
        }
        return false
    }

    private fun applySafeSearch(browserPackage: String, url: String, hostDomain: String) {
        val query = runCatching {
            url.toUri().getQueryParameter("q")?.lowercase()
        }.getOrNull() ?: url.lowercase()

        if (NsfwKeywords.keywords.none { query.contains(it) }) return

        val safeUrl = when {
            !url.contains("safe=active")
                    && (url.contains("google.com/search?") || url.contains("bing.com/search?"))
                -> url.replace("/search?", "/search?safe=active&")

            !hostDomain.contains("safe.") && hostDomain.contains("search.brave.com")
                -> url.replace("search.brave.com", "safe.search.brave.com")

            !hostDomain.contains("safe.") && hostDomain.contains("duckduckgo.com")
                -> url.replace("duckduckgo.com", "safe.duckduckgo.com")

            else -> return
        }

        throttler.submit {
            redirectUserToUrl(safeUrl, browserPackage)
        }
    }

    private fun redirectUserToUrl(url: String, browserPackage: String) {
        if (mLastRedirectedUrl == url) return
        mLastRedirectedUrl = url

        ThreadUtils.runOnMainThread {
            val intent = Intent(Intent.ACTION_VIEW, Utils.validateHttpsProtocol(url).toUri())
                .apply {
                    putExtra(Browser.EXTRA_APPLICATION_ID, browserPackage)
                    setPackage(browserPackage)
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                }

            if (intent.resolveActivity(context.packageManager) != null) {
                Toast.makeText(
                    context,
                    context.getString(R.string.toast_redirecting),
                    Toast.LENGTH_SHORT
                ).show()

                context.startActivity(intent)
                Log.d(
                    TAG,
                    "Redirecting user to safe search results in $browserPackage for url: $url"
                )

                Handler(
                    Looper.myLooper() ?: Looper.getMainLooper()
                ).postDelayed({ mLastRedirectedUrl = "" }, 500L)
            } else {
                Log.e(TAG, "No application found to handle the Intent for URL: $url")
            }
        }
    }

    companion object {
        private const val TAG = "Mindful.BrowserEventsManager"

        @Volatile
        private var nsfwDomains: Map<String, Boolean> = mapOf()

        fun initializeNsfwDomains() {
            nsfwDomains = NsfwDomains.init()
        }

        fun clearNsfwDomains() {
            nsfwDomains = mapOf()
        }

        private val fastLookupIdSuffixes = listOf(
            ":id/url_bar",
            ":id/mozac_browser_toolbar_url_view",
            ":id/mozac_browser_toolbar_edit_url_view",
            ":id/url_bar_title",
            ":id/url",
            ":id/search",
            ":id/omnibarTextInput",
            ":id/url_field",
            ":id/address_bar_url",
            ":id/url_bar_text",
            ":id/location_bar_edit_text",
            ":id/addressbarEdit",
            ":id/bro_omnibar_address_title_text",
            ":id/cbn_tv_title",
            ":id/search_box_text",
        )

        /**
         * Extracts the URL from any modern Android browser:
         * 1. Fast direct view-ID lookup (inspecting BOTH text and contentDescription)
         * 2. Firefox Jetpack Compose `ADDRESSBAR_URL_BOX` lookup (#327, #285)
         * 3. Bounded BFS fallback for Arc Search (#289), Opera Mini (#314), and other custom browsers
         */
        private fun extractBrowserUrl(node: AccessibilityNodeInfo, packageName: String): String {
            try {
                // Skip while Chromium omnibox autocomplete dropdown is open
                if (node.findAccessibilityNodeInfosByViewId("$packageName:id/omnibox_suggestions_dropdown")
                        .isNotEmpty()
                ) {
                    return ""
                }

                // 1. Direct Firefox Compose ADDRESSBAR_URL_BOX lookup (#327)
                val composeNodes = runCatching {
                    node.findAccessibilityNodeInfosByViewId("ADDRESSBAR_URL_BOX")
                }.getOrDefault(emptyList())
                for (cn in composeNodes) {
                    BrowserUrlMatcher.extractDomainCandidate(cn.text?.toString())?.let { return it }
                    BrowserUrlMatcher.extractDomainCandidate(cn.contentDescription?.toString())?.let { return it }
                }

                // 2. Fast known package-qualified view IDs (check both text and contentDescription)
                for (suffix in fastLookupIdSuffixes) {
                    val urlBarNodes = node.findAccessibilityNodeInfosByViewId(packageName + suffix)
                    for (bar in urlBarNodes) {
                        if (bar.isFocused) continue
                        BrowserUrlMatcher.extractDomainCandidate(bar.text?.toString())?.let { return it }
                        BrowserUrlMatcher.extractDomainCandidate(bar.contentDescription?.toString())?.let { return it }
                    }
                }

                // 3. Direct EditText check on root/source
                if (node.className == "android.widget.EditText" && !node.isFocused) {
                    BrowserUrlMatcher.extractDomainCandidate(node.text?.toString())?.let { return it }
                }

                // 4. Bounded BFS traversal for browsers with obfuscated/Compose view IDs
                //    (Firefox Fenix variants, Arc Search #289, Opera Mini #314)
                val snapshots = ArrayList<BrowserUrlMatcher.NodeSnapshot>(64)
                val queue = ArrayDeque<AccessibilityNodeInfo>()
                queue.add(node)
                var visited = 0
                while (queue.isNotEmpty() && visited < 80) {
                    val cur = queue.removeFirst()
                    visited++
                    val viewId = cur.viewIdResourceName
                    val txt = cur.text?.toString()
                    val desc = cur.contentDescription?.toString()
                    if (viewId != null || !txt.isNullOrBlank() || !desc.isNullOrBlank()) {
                        snapshots.add(
                            BrowserUrlMatcher.NodeSnapshot(
                                viewId = viewId,
                                className = cur.className?.toString(),
                                text = txt,
                                contentDescription = desc,
                                isFocused = cur.isFocused,
                            )
                        )
                    }
                    val children = cur.childCount
                    for (i in 0 until children) {
                        cur.getChild(i)?.let { queue.addLast(it) }
                    }
                }
                val matched = BrowserUrlMatcher.extractUrlFromSnapshots(snapshots)
                if (matched.isNotEmpty()) return matched
            } catch (ignored: Exception) {
            }

            return ""
        }
    }
}
