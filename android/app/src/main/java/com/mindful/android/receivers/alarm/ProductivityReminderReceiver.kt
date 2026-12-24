/*
 *
 *  *
 *  *  * Copyright (c) 2024 Mindful (https://github.com/akaMrNagar/Mindful)
 *  *  * Author : Pawan Nagar (https://github.com/akaMrNagar)
 *  *  *
 *  *  * This source code is licensed under the GPL-2.0 license license found in the
 *  *  * LICENSE file in the root directory of this source tree.
 *  *
 *
 */
package com.mindful.android.receivers.alarm

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import com.mindful.android.helpers.ProductivityEnforcementHelper

/**
 * Handles scheduled productivity reminder alarms, nag re-alerts, and
 * notification action buttons (Mark done / Snooze 15m).
 */
class ProductivityReminderReceiver : BroadcastReceiver() {
    companion object {
        const val ACTION_REMINDER_FIRE = "com.mindful.android.action.productivityReminderFire"
        const val ACTION_MARK_DONE = "com.mindful.android.action.productivityMarkDone"
        const val ACTION_SNOOZE = "com.mindful.android.action.productivitySnooze"

        const val EXTRA_KIND = "extra_kind"
        const val EXTRA_ITEM_ID = "extra_item_id"
        const val EXTRA_IS_NAG = "extra_is_nag"
    }

    override fun onReceive(context: Context, intent: Intent) {
        val kind = intent.getStringExtra(EXTRA_KIND) ?: return
        val itemId = intent.getIntExtra(EXTRA_ITEM_ID, -1)
        if (itemId < 0) return

        val pendingResult = goAsync()
        Thread {
            try {
                when (intent.action) {
                    ACTION_REMINDER_FIRE -> {
                        val isNag = intent.getBooleanExtra(EXTRA_IS_NAG, false)
                        ProductivityEnforcementHelper.handleReminderFire(
                            context = context.applicationContext,
                            kind = kind,
                            id = itemId,
                            isNag = isNag,
                        )
                    }

                    ACTION_MARK_DONE -> {
                        ProductivityEnforcementHelper.handleMarkDone(
                            context = context.applicationContext,
                            kind = kind,
                            id = itemId,
                        )
                    }

                    ACTION_SNOOZE -> {
                        ProductivityEnforcementHelper.handleSnooze(
                            context = context.applicationContext,
                            kind = kind,
                            id = itemId,
                        )
                    }
                }
            } finally {
                pendingResult.finish()
            }
        }.start()
    }
}
