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
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mindful/config/navigation/app_routes.dart';
import 'package:mindful/core/database/app_database.dart';
import 'package:mindful/core/enums/item_position.dart';
import 'package:mindful/core/extensions/ext_build_context.dart';
import 'package:mindful/core/extensions/ext_date_time.dart';
import 'package:mindful/core/extensions/ext_num.dart';
import 'package:mindful/core/utils/widget_utils.dart';
import 'package:mindful/providers/productivity/habits_provider.dart';
import 'package:mindful/ui/common/default_slide_to_remove.dart';
import 'package:mindful/ui/common/rounded_container.dart';
import 'package:mindful/ui/common/styled_text.dart';
import 'package:mindful/ui/dialogs/confirmation_dialog.dart';
import 'package:mindful/ui/screens/productivity/habits/habit_editor_sheet.dart';
import 'package:mindful/ui/screens/productivity/habits/habit_icons.dart';
import 'package:mindful/ui/screens/productivity/widgets/productivity_enforcement_controls.dart';

class HabitCard extends ConsumerWidget {
  const HabitCard({
    super.key,
    required this.habit,
    required this.position,
  });

  final Habit habit;
  final ItemPosition position;

  Future<void> _confirmDelete(BuildContext context, WidgetRef ref) async {
    final confirmed = await showConfirmationDialog(
      context: context,
      heroTag: "habit.card.delete.${habit.id}",
      title: context.locale.habits_delete_dialog_title,
      info: context.locale.habits_delete_dialog_info,
      icon: FluentIcons.delete_20_filled,
      positiveLabel: context.locale.dialog_button_remove,
    );

    if (confirmed) {
      await ref.read(habitsProvider.notifier).deleteHabit(habit.id);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final habitsState = ref.watch(habitsProvider);
    final today = DateTime.now().dateOnly;
    final isDoneToday = habitsState.isCompletedOn(habit.id, today);
    final currentStreak = habitsState.currentStreak(habit.id);
    final bestStreak = habitsState.longestStreak(habit.id);
    final colorScheme = Theme.of(context).colorScheme;
    final hasEnforcement =
        habit.enforceBlocking && habit.blockedApps.isNotEmpty;

    // Last 7 calendar days ending today (oldest -> today)
    final last7Days = List.generate(
      7,
      (i) => today.subtract(Duration(days: 6 - i)),
    );

    return DefaultSlideToRemove(
      key: ValueKey("habit.slide.${habit.id}"),
      position: position,
      onDismiss: () => _confirmDelete(context, ref),
      child: RoundedContainer(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        borderRadius: getBorderRadiusFromPosition(position),
        onPressed: () => showHabitEditorSheet(
          context: context,
          existingHabit: habit,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                /// Leading icon
                RoundedContainer(
                  width: 40,
                  height: 40,
                  circularRadius: 12,
                  color: isDoneToday
                      ? colorScheme.primaryContainer
                      : colorScheme.surfaceContainerHigh,
                  child: Icon(
                    habitIconAt(habit.iconIndex),
                    size: 20,
                    color: isDoneToday
                        ? colorScheme.onPrimaryContainer
                        : colorScheme.onSurfaceVariant,
                  ),
                ),
                12.hBox,

                /// Title & optional description
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      StyledText(
                        habit.title,
                        fontSize: 16,
                        fontWeight: FontWeight.w500,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (habit.description.isNotEmpty)
                        StyledText(
                          habit.description,
                          fontSize: 13,
                          isSubtitle: true,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                    ],
                  ),
                ),
                6.hBox,

                /// Quick Focus Mode shortcut for incomplete active habits
                if (!habit.isArchived && !isDoneToday) ...[
                  IconButton(
                    tooltip: context.locale.productivity_focus_action_tooltip,
                    visualDensity: VisualDensity.compact,
                    onPressed: () => Navigator.of(context)
                        .pushNamed(AppRoutes.focusModePath),
                    icon: Icon(
                      FluentIcons.target_arrow_20_regular,
                      size: 20,
                      color: colorScheme.primary,
                    ),
                  ),
                  4.hBox,
                ],

                /// Trailing daily check-off button (or unarchive button for archived habits)
                if (habit.isArchived)
                  IconButton.filledTonal(
                    tooltip: context.locale.habits_unarchive_action,
                    onPressed: () => ref
                        .read(habitsProvider.notifier)
                        .setArchived(habit.id, false),
                    icon: const Icon(FluentIcons.arrow_undo_20_regular),
                  )
                else
                  RoundedContainer(
                    width: 40,
                    height: 40,
                    circularRadius: 12,
                    color: isDoneToday
                        ? colorScheme.primary
                        : colorScheme.surfaceContainerHigh,
                    onPressed: () => ref
                        .read(habitsProvider.notifier)
                        .toggleCompletion(habit.id, date: today),
                    child: Icon(
                      isDoneToday
                          ? FluentIcons.checkmark_20_filled
                          : FluentIcons.circle_20_regular,
                      size: 20,
                      color: isDoneToday
                          ? colorScheme.onPrimary
                          : colorScheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),

            /// Reminder, nudge & app-lock badges
            if (habit.reminderMinutes != null || hasEnforcement) ...[
              10.vBox,
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  if (habit.reminderMinutes != null)
                    _StreakPill(
                      icon: FluentIcons.clock_20_regular,
                      label: formatMinutesOfDay(
                        context,
                        habit.reminderMinutes!,
                      ),
                      fgColor: colorScheme.onSurfaceVariant,
                      bgColor: colorScheme.surfaceContainerHigh,
                    ),
                  if (habit.reminderMinutes != null && habit.nagEnabled)
                    _StreakPill(
                      icon: FluentIcons.alert_urgent_20_regular,
                      label: context.locale
                          .productivity_nag_badge(habit.nagIntervalMins),
                      fgColor: colorScheme.primary,
                      bgColor: colorScheme.primary.withValues(alpha: 0.14),
                    ),
                  if (hasEnforcement)
                    _StreakPill(
                      icon: isDoneToday
                          ? FluentIcons.lock_open_20_regular
                          : FluentIcons.lock_closed_20_filled,
                      label: context.locale.productivity_locked_apps_badge(
                        habit.blockedApps.length,
                      ),
                      fgColor: isDoneToday
                          ? colorScheme.onSurfaceVariant
                          : colorScheme.error,
                      bgColor: isDoneToday
                          ? colorScheme.surfaceContainerHigh
                          : colorScheme.error.withValues(alpha: 0.14),
                    ),
                ],
              ),
            ],

            10.vBox,

            /// Streak metrics & 7-day check-off strip
            Row(
              children: [
                /// Current streak pill
                _StreakPill(
                  icon: FluentIcons.fire_20_filled,
                  label: context.locale.habits_streak_current(currentStreak),
                  fgColor: currentStreak > 0
                      ? colorScheme.primary
                      : colorScheme.onSurfaceVariant,
                  bgColor: currentStreak > 0
                      ? colorScheme.primary.withValues(alpha: 0.14)
                      : colorScheme.surfaceContainerHigh,
                ),
                6.hBox,

                /// Best streak pill
                _StreakPill(
                  icon: FluentIcons.trophy_20_regular,
                  label: context.locale.habits_streak_best(bestStreak),
                  fgColor: colorScheme.onSurfaceVariant,
                  bgColor: colorScheme.surfaceContainerHigh,
                ),

                const Spacer(),

                /// Last 7 days mini dots (tap any day to backfill/toggle)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: last7Days.map((day) {
                    final done = habitsState.isCompletedOn(habit.id, day);
                    final isToday = day == today;
                    return Padding(
                      padding: const EdgeInsets.only(left: 4),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(8),
                        onTap: habit.isArchived
                            ? null
                            : () => ref
                                .read(habitsProvider.notifier)
                                .toggleCompletion(habit.id, date: day),
                        child: Container(
                          width: 14,
                          height: 14,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: done
                                ? colorScheme.primary
                                : colorScheme.surfaceContainerHighest,
                            border: isToday
                                ? Border.all(
                                    color: colorScheme.primary,
                                    width: 1.5,
                                  )
                                : null,
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _StreakPill extends StatelessWidget {
  const _StreakPill({
    required this.icon,
    required this.label,
    required this.fgColor,
    required this.bgColor,
  });

  final IconData icon;
  final String label;
  final Color fgColor;
  final Color bgColor;

  @override
  Widget build(BuildContext context) {
    return RoundedContainer(
      circularRadius: 8,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      color: bgColor,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: fgColor),
          4.hBox,
          StyledText(
            label,
            fontSize: 12,
            fontWeight: FontWeight.w500,
            color: fgColor,
          ),
        ],
      ),
    );
  }
}
