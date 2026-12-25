# Mindful — User Manual & Troubleshooting Guide

This manual documents Mindful's core architecture, anti-bypass protections, scheduling & friction controls, and platform-specific notes (resolving #298 and #343).

---

## 1. Permissions & Accessibility Service

Mindful uses an **Accessibility-first tracking model** (`#203`) backed by local monotonic screen-time storage:
- **Accessibility Service**: Tracks active foreground apps (including split-screen and floating windows), enforces Shorts/Reels/Spotlight/WhatsApp Updates/LINE VOOM blocking, filters websites/keywords in modern browsers (Chrome, Firefox Compose, Brave, Arc Search, Opera Mini, Samsung Internet), and protects Settings/App Info from tampering.
- **Display Over Other Apps**: Shows Mindful's full-screen block sheet, usage reminder toast, and custom block message.
- **Exact Alarms**: Triggers DST-safe Bedtime routines, daily resets, notification batches, and productivity reminders.
- **Device Admin (Optional)**: Prevents accidental uninstallation when Tamper Protection is enabled.

### Banking Apps & Accessibility Compatibility (#343)
Mindful declares `accessibilityFeedbackType="feedbackGeneric"` (NOT `feedbackSpoken` / `feedbackAllMask`) and disables deprecated `canRequestEnhancedWebAccessibility`, which resolves false "TalkBack / VoiceOver enabled" warnings in banking apps such as ENBD X.

> **Android Platform Limitation**: Some banking applications enforce a strict security policy that inspects `AccessibilityManager.getEnabledAccessibilityServiceList()` and refuses to launch whenever *any* Accessibility Service is enabled on the device. Because Android does not allow an Accessibility Service to hide itself from other apps, affected users must temporarily toggle Mindful's Accessibility Service off while using that banking app (or run the banking app inside a separate Android Work Profile / Private Space).

---

## 2. Anti-Bypass & Local Screen-Time Tracking

- **Monotonic Clock Anchor (#201, #276, #296)**: Focus Mode timers, Emergency Pause, Shorts counters, and Invincible/Uninstall unlock windows use boot-aware `SystemClock.elapsedRealtime()` anchors. Changing the system clock forward or setting it to `12:00 AM` will not end Focus Mode or unlock Tamper Protection.
- **Uninstall-Resistant Screen Time (#89, #249, #339)**: Daily screen time is persisted locally per logical day and merged with Android UsageStats, so uninstalling and reinstalling an app never deducts or resets its screen time.
- **Newly Installed Apps Policy (#249, #183)**: Configure *Settings -> Advanced -> Newly installed apps policy* to automatically block newly installed apps immediately or apply a default daily timer, and optionally block APK/Play Store installations altogether.

---

## 3. Scheduling, Mindful Friction & Content Controls

Configure these under **Settings -> Advanced**:
- **Custom Day Reset Time (#184, #331)**: Shift your logical day boundary (e.g., `03:00` or `04:00`) so late-night usage belongs to the current day.
- **Delay-to-Open & Startup Confirmation (#242, #302, #317, #334, #347)**: Introduce a breathing countdown or confirmation prompt before opening distracting apps.
- **Per-Session & Consecutive Usage Breaks (#264, #338, #341, #344, #345)**: Cap single sessions or require a mandatory break after continuous app/group usage.
- **Reels / Shorts Per-Hour Limit (#291)**: Limit short-form videos watched per rolling 60-minute window.
- **Bulk Website Blocklist Import (#187)**: In *Websites Blocking*, paste or import newline-separated `.txt` blocklists (supports `#` comments, hosts-file prefixes, and path rules like `reddit.com/r/pics`).
- **Per-Website Time Limits & Keyword Blocking (#50, #234, #310, #323)**: Set daily limits or schedules on specific domains and block URLs containing distracting keywords.
- **WhatsApp Updates Tab & LINE VOOM (#248, #78)**: Block distracting channel/video tabs inside messaging apps.

---

## 4. Focus Mode & Extended Statistics

- **Pause/Resume Focus Timer (#219, #215)**: Pause the countdown during a session without unlocking blocked apps.
- **Post-Focus Break Timer (#243)**: Start an optional 5m/10m/15m break countdown when a session finishes.
- **Quick-Add Group Apps (#207)**: Import all apps from any Restriction Group into your Focus profile in one tap.
- **Delete Focus Sessions (#215)**: Remove unwanted sessions from the Focus Timeline.
- **Focus Bar Graph & Extended Date Ranges (#77, #220, #292, #350)**: View daily Focus bars and 7-day, 30-day, 1-year, or custom date-range screen & focus totals under *Statistics*.

---

## 5. Privacy-First Self-Hosted Sync (#226)

Mindful stores all data 100% locally in SQLite. Under *Settings -> Advanced -> Self-hosted server sync*, you may optionally point Mindful at your own HTTPS WebDAV/REST JSON endpoint with an optional Bearer token to push or pull your configuration snapshot across devices.
