package com.mindful.android.services.accessibility

import android.content.Context
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.view.KeyEvent

/**
 * Pure, testable window filter that distinguishes genuine split-screen / floating app windows
 * (#251, #336) from Android Picture-in-Picture (PiP) windows (e.g. YouTube minimizing into a
 * tiny PiP window when pressing Home) and Mindful's own windows.
 */
object AccessibilityWindowFilter {
    data class WindowCandidate(
        val packageName: String,
        val isApplicationWindow: Boolean,
        val isInPictureInPictureMode: Boolean,
    )

    data class FilterResult(
        val activePackages: List<String>,
        val isMultiWindow: Boolean,
        val pipPackages: List<String>,
    )

    fun filterWindows(
        candidates: List<WindowCandidate>,
        selfPackageName: String,
    ): FilterResult {
        val active = LinkedHashSet<String>()
        val pip = LinkedHashSet<String>()

        for (c in candidates) {
            if (!c.isApplicationWindow) continue
            val pkg = c.packageName.trim()
            if (pkg.isEmpty() || pkg == "null" || pkg == selfPackageName) continue

            if (c.isInPictureInPictureMode) {
                pip.add(pkg)
            } else {
                active.add(pkg)
            }
        }

        return FilterResult(
            activePackages = active.toList(),
            isMultiWindow = active.size > 1,
            pipPackages = pip.toList(),
        )
    }

    /**
     * Pauses active media playback (e.g. YouTube video) before navigating Home so Android
     * does not shrink the app into a Picture-in-Picture mini-window when closing it.
     */
    fun pauseMediaPlayback(context: Context) {
        runCatching {
            val audioManager = context.getSystemService(Context.AUDIO_SERVICE) as AudioManager
            val now = SystemClock.uptimeMillis()

            // 1. Dispatch standard media PAUSE key event
            audioManager.dispatchMediaKeyEvent(
                KeyEvent(now, now, KeyEvent.ACTION_DOWN, KeyEvent.KEYCODE_MEDIA_PAUSE, 0)
            )
            audioManager.dispatchMediaKeyEvent(
                KeyEvent(now, now, KeyEvent.ACTION_UP, KeyEvent.KEYCODE_MEDIA_PAUSE, 0)
            )

            // 2. Request brief exclusive transient audio focus so players that ignore media keys pause immediately
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                val focusRequest = AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN_TRANSIENT)
                    .setAudioAttributes(
                        AudioAttributes.Builder()
                            .setUsage(AudioAttributes.USAGE_ASSISTANCE_SONIFICATION)
                            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                            .build()
                    )
                    .setOnAudioFocusChangeListener { }
                    .build()
                audioManager.requestAudioFocus(focusRequest)
                Handler(Looper.getMainLooper()).postDelayed(
                    { runCatching { audioManager.abandonAudioFocusRequest(focusRequest) } },
                    350L,
                )
            } else {
                @Suppress("DEPRECATION")
                val listener = AudioManager.OnAudioFocusChangeListener { }
                @Suppress("DEPRECATION")
                audioManager.requestAudioFocus(
                    listener,
                    AudioManager.STREAM_MUSIC,
                    AudioManager.AUDIOFOCUS_GAIN_TRANSIENT,
                )
                Handler(Looper.getMainLooper()).postDelayed(
                    {
                        @Suppress("DEPRECATION")
                        runCatching { audioManager.abandonAudioFocus(listener) }
                    },
                    350L,
                )
            }
        }
    }
}
