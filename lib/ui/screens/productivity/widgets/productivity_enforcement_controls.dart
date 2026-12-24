/*
 *
 *  * Copyright (c) 2024 Mindful (https://github.com/akaMrNagar/Mindful)
 *  * Author : Pawan Nagar (https://github.com/akaMrNagar)
 *  *
 *  * This source code is licensed under the GPL-2.0 license license found in the
 *  * LICENSE file in the root directory of this source tree.
 *
 */

import 'package:fluentui_system_icons/fluentui_system_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mindful/config/app_constants.dart';
import 'package:mindful/core/enums/item_position.dart';
import 'package:mindful/core/extensions/ext_build_context.dart';
import 'package:mindful/core/extensions/ext_num.dart';
import 'package:mindful/core/services/method_channel_service.dart';
import 'package:mindful/ui/common/default_list_tile.dart';
import 'package:mindful/ui/common/rounded_container.dart';
import 'package:mindful/ui/common/styled_text.dart';
import 'package:mindful/ui/screens/productivity/widgets/productivity_apps_picker_sheet.dart';

/// Formats minutes-from-midnight into the user's localized clock string (e.g., 8:00 AM).
String formatMinutesOfDay(BuildContext context, int minutesFromMidnight) {
  final tod = TimeOfDay(
    hour: (minutesFromMidnight ~/ 60) % 24,
    minute: minutesFromMidnight % 60,
  );
  return tod.format(context);
}

/// Shared reminder, persistent-nudge, and Complete-to-Unlock app-blocking controls
/// embedded in both Habit and Task editor sheets.
class ProductivityEnforcementControls extends StatelessWidget {
  const ProductivityEnforcementControls({
    super.key,
    required this.reminderMinutes,
    required this.onReminderMinutesChanged,
    this.reminderDays,
    this.onReminderDaysChanged,
    required this.nagEnabled,
    required this.onNagEnabledChanged,
    required this.nagIntervalMins,
    required this.onNagIntervalChanged,
    required this.enforceBlocking,
    required this.onEnforceBlockingChanged,
    required this.blockedApps,
    required this.onBlockedAppsChanged,
  });

  final int? reminderMinutes;
  final ValueChanged<int?> onReminderMinutesChanged;

  /// Non-null for habits (7 booleans Mon..Sun); null for one-off tasks.
  final List<bool>? reminderDays;
  final ValueChanged<List<bool>>? onReminderDaysChanged;

  final bool nagEnabled;
  final ValueChanged<bool> onNagEnabledChanged;

  final int nagIntervalMins;
  final ValueChanged<int> onNagIntervalChanged;

  final bool enforceBlocking;
  final ValueChanged<bool> onEnforceBlockingChanged;

  final List<String> blockedApps;
  final ValueChanged<List<String>> onBlockedAppsChanged;

  static const List<int> _nagIntervals = [15, 30, 60];

  Future<void> _ensureReminderPermissions() async {
    await MethodChannelService.instance
        .getAndAskNotificationPermission(askPermissionToo: true);
    await MethodChannelService.instance
        .getAndAskExactAlarmPermission(askPermissionToo: true);
  }

  Future<void> _ensureBlockingPermissions() async {
    final hasUsage = await MethodChannelService.instance
        .getAndAskUsageAccessPermission(askPermissionToo: true);
    if (hasUsage) {
      await MethodChannelService.instance
          .getAndAskDisplayOverlayPermission(askPermissionToo: true);
    }
  }

  Future<void> _pickTime(BuildContext context) async {
    final initial = reminderMinutes != null
        ? TimeOfDay(
            hour: reminderMinutes! ~/ 60,
            minute: reminderMinutes! % 60,
          )
        : const TimeOfDay(hour: 9, minute: 0);

    final picked = await showTimePicker(
      context: context,
      initialTime: initial,
    );
    if (picked != null) {
      onReminderMinutesChanged(picked.hour * 60 + picked.minute);
      await _ensureReminderPermissions();
    }
  }

  Future<void> _pickApps(BuildContext context) async {
    final picked = await showProductivityAppsPickerSheet(
      context: context,
      initialSelectedPackages: blockedApps,
    );
    if (picked != null) {
      onBlockedAppsChanged(picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final dayLabels = AppConstants.daysShort(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StyledText(
          context.locale.productivity_reminder_section,
          fontSize: 14,
          isSubtitle: true,
          fontWeight: FontWeight.w600,
        ),
        8.vBox,

        /// 1. Reminder time selector
        RoundedContainer(
          circularRadius: 16,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          color: colorScheme.surfaceContainerHigh,
          onPressed: () => _pickTime(context),
          child: Row(
            children: [
              Icon(
                FluentIcons.clock_20_regular,
                size: 20,
                color: reminderMinutes != null
                    ? colorScheme.primary
                    : colorScheme.onSurfaceVariant,
              ),
              12.hBox,
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    StyledText(
                      context.locale.productivity_reminder_time_label,
                      fontSize: 12,
                      isSubtitle: true,
                    ),
                    StyledText(
                      reminderMinutes != null
                          ? formatMinutesOfDay(context, reminderMinutes!)
                          : context.locale.productivity_no_reminder_label,
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      color: reminderMinutes != null
                          ? colorScheme.onSurface
                          : colorScheme.onSurfaceVariant,
                    ),
                  ],
                ),
              ),
              if (reminderMinutes != null)
                IconButton(
                  tooltip: context.locale.productivity_clear_reminder_tooltip,
                  visualDensity: VisualDensity.compact,
                  onPressed: () => onReminderMinutesChanged(null),
                  icon: const Icon(FluentIcons.dismiss_20_regular, size: 18),
                ),
            ],
          ),
        ),

        /// Repeat weekdays (Habits only, when reminder or blocking is active)
        if (reminderDays != null &&
            onReminderDaysChanged != null &&
            (reminderMinutes != null || enforceBlocking)) ...[
          10.vBox,
          StyledText(
            context.locale.productivity_reminder_days_label,
            fontSize: 12,
            isSubtitle: true,
          ),
          6.vBox,
          Row(
            children: List.generate(7, (index) {
              final selected =
                  index < reminderDays!.length && reminderDays![index];
              final label = index < dayLabels.length
                  ? dayLabels[index].substring(0, 1)
                  : "${index + 1}";
              return Expanded(
                child: Padding(
                  padding: EdgeInsets.only(right: index < 6 ? 4 : 0),
                  child: RoundedContainer(
                    height: 36,
                    circularRadius: 10,
                    color: selected
                        ? colorScheme.primaryContainer
                        : colorScheme.surfaceContainerHigh,
                    onPressed: () {
                      final updated = List<bool>.from(reminderDays!);
                      updated[index] = !updated[index];
                      onReminderDaysChanged!(updated);
                    },
                    child: StyledText(
                      label,
                      fontSize: 12,
                      fontWeight:
                          selected ? FontWeight.w700 : FontWeight.normal,
                      color: selected
                          ? colorScheme.onPrimaryContainer
                          : colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              );
            }),
          ),
        ],

        /// 2. Persistent / Nag reminders toggle + interval
        if (reminderMinutes != null) ...[
          8.vBox,
          DefaultListTile(
            position: nagEnabled ? ItemPosition.top : ItemPosition.none,
            color: colorScheme.surfaceContainerHigh,
            leadingIcon: FluentIcons.alert_urgent_20_regular,
            titleText: context.locale.productivity_nag_toggle_title,
            subtitleText: context.locale.productivity_nag_toggle_subtitle,
            switchValue: nagEnabled,
            onPressed: () {
              final next = !nagEnabled;
              onNagEnabledChanged(next);
              if (next) _ensureReminderPermissions();
            },
          ),
          if (nagEnabled)
            RoundedContainer(
              margin: const EdgeInsets.only(top: 4),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(6),
                bottom: Radius.circular(24),
              ),
              color: colorScheme.surfaceContainerHigh,
              child: Row(
                children: _nagIntervals.map((mins) {
                  final selected = nagIntervalMins == mins;
                  return Expanded(
                    child: Padding(
                      padding: EdgeInsets.only(
                        right: mins != _nagIntervals.last ? 6 : 0,
                      ),
                      child: RoundedContainer(
                        circularRadius: 10,
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        color: selected
                            ? colorScheme.primaryContainer
                            : colorScheme.surfaceContainer,
                        onPressed: () => onNagIntervalChanged(mins),
                        child: StyledText(
                          context.locale.productivity_nag_interval_label(mins),
                          fontSize: 12,
                          fontWeight:
                              selected ? FontWeight.w600 : FontWeight.normal,
                          color: selected
                              ? colorScheme.onPrimaryContainer
                              : colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
        ],

        /// 3. Complete-to-Unlock App Blocking toggle + app picker
        8.vBox,
        DefaultListTile(
          position: enforceBlocking ? ItemPosition.top : ItemPosition.none,
          color: colorScheme.surfaceContainerHigh,
          leadingIcon: FluentIcons.lock_closed_20_regular,
          titleText: context.locale.productivity_enforce_toggle_title,
          subtitleText: context.locale.productivity_enforce_toggle_subtitle,
          switchValue: enforceBlocking,
          onPressed: () async {
            final next = !enforceBlocking;
            onEnforceBlockingChanged(next);
            if (next) {
              await _ensureBlockingPermissions();
              if (blockedApps.isEmpty && context.mounted) {
                await _pickApps(context);
              }
            }
          },
        ),
        if (enforceBlocking)
          DefaultListTile(
            position: ItemPosition.bottom,
            color: colorScheme.surfaceContainerHigh,
            leadingIcon: FluentIcons.apps_20_regular,
            titleText: context.locale.productivity_select_apps_label,
            subtitleText: blockedApps.isNotEmpty
                ? context.locale
                    .productivity_select_apps_count(blockedApps.length)
                : context.locale.productivity_select_apps_empty,
            trailing: const Icon(FluentIcons.chevron_right_20_regular),
            onPressed: () => _pickApps(context),
          ),
      ],
    );
  }
}
