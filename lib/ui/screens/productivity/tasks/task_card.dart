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
import 'package:mindful/core/enums/task_priority.dart';
import 'package:mindful/core/extensions/ext_build_context.dart';
import 'package:mindful/core/extensions/ext_date_time.dart';
import 'package:mindful/core/extensions/ext_num.dart';
import 'package:mindful/core/utils/widget_utils.dart';
import 'package:mindful/providers/productivity/tasks_provider.dart';
import 'package:mindful/ui/common/default_slide_to_remove.dart';
import 'package:mindful/ui/common/rounded_container.dart';
import 'package:mindful/ui/common/styled_text.dart';
import 'package:mindful/ui/dialogs/confirmation_dialog.dart';
import 'package:mindful/ui/screens/productivity/tasks/task_editor_sheet.dart';
import 'package:mindful/ui/screens/productivity/widgets/productivity_enforcement_controls.dart';

class TaskCard extends ConsumerWidget {
  const TaskCard({
    super.key,
    required this.task,
    required this.position,
  });

  final TaskItem task;
  final ItemPosition position;

  Future<void> _confirmDelete(BuildContext context, WidgetRef ref) async {
    final confirmed = await showConfirmationDialog(
      context: context,
      heroTag: "task.card.delete.${task.id}",
      title: context.locale.tasks_delete_dialog_title,
      info: context.locale.tasks_delete_dialog_info,
      icon: FluentIcons.delete_20_filled,
      positiveLabel: context.locale.dialog_button_remove,
    );

    if (confirmed) {
      await ref.read(tasksProvider.notifier).deleteTask(task.id);
    }
  }

  String _priorityLabel(BuildContext context) => switch (task.priority) {
        TaskPriority.low => context.locale.tasks_priority_low,
        TaskPriority.medium => context.locale.tasks_priority_medium,
        TaskPriority.high => context.locale.tasks_priority_high,
      };

  Color _priorityColor(ColorScheme colorScheme) => switch (task.priority) {
        TaskPriority.low => colorScheme.onSurfaceVariant,
        TaskPriority.medium => colorScheme.primary,
        TaskPriority.high => colorScheme.error,
      };

  (String label, bool isOverdue) _dueDateMeta(BuildContext context) {
    final due = task.dueDate!.dateOnly;
    final today = DateTime.now().dateOnly;
    final tomorrow = today.add(const Duration(days: 1));

    if (due.isBefore(today)) {
      return (
        "${context.locale.tasks_overdue_label} · ${due.dateStringShort(context)}",
        !task.isCompleted,
      );
    } else if (due == today) {
      return (context.locale.tasks_due_today_label, false);
    } else if (due == tomorrow) {
      return (context.locale.tasks_due_tomorrow_label, false);
    }
    return (due.dateStringShort(context), false);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colorScheme = Theme.of(context).colorScheme;
    final priorityColor = _priorityColor(colorScheme);
    final dueMeta = task.dueDate != null ? _dueDateMeta(context) : null;
    final hasEnforcement = task.enforceBlocking && task.blockedApps.isNotEmpty;

    return DefaultSlideToRemove(
      key: ValueKey("task.slide.${task.id}"),
      position: position,
      onDismiss: () => _confirmDelete(context, ref),
      child: RoundedContainer(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        borderRadius: getBorderRadiusFromPosition(position),
        onPressed: () => showTaskEditorSheet(
          context: context,
          existingTask: task,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            /// Leading check toggle
            RoundedContainer(
              width: 34,
              height: 34,
              circularRadius: 10,
              margin: const EdgeInsets.only(top: 2),
              color: task.isCompleted
                  ? colorScheme.primary
                  : colorScheme.surfaceContainerHigh,
              onPressed: () => ref
                  .read(tasksProvider.notifier)
                  .toggleCompletion(task.id, !task.isCompleted),
              child: Icon(
                task.isCompleted
                    ? FluentIcons.checkmark_20_filled
                    : FluentIcons.circle_20_regular,
                size: 18,
                color: task.isCompleted
                    ? colorScheme.onPrimary
                    : colorScheme.onSurfaceVariant,
              ),
            ),
            12.hBox,

            /// Content
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  /// Title row + quick Focus shortcut
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Text(
                          task.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w500,
                            color: task.isCompleted
                                ? Theme.of(context).disabledColor
                                : null,
                            decoration: task.isCompleted
                                ? TextDecoration.lineThrough
                                : TextDecoration.none,
                          ),
                        ),
                      ),
                      if (!task.isCompleted)
                        IconButton(
                          tooltip:
                              context.locale.productivity_focus_action_tooltip,
                          visualDensity: VisualDensity.compact,
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(
                            minWidth: 32,
                            minHeight: 32,
                          ),
                          onPressed: () => Navigator.of(context)
                              .pushNamed(AppRoutes.focusModePath),
                          icon: Icon(
                            FluentIcons.target_arrow_20_regular,
                            size: 18,
                            color: colorScheme.primary,
                          ),
                        ),
                    ],
                  ),

                  /// Optional description
                  if (task.description.isNotEmpty) ...[
                    2.vBox,
                    StyledText(
                      task.description,
                      fontSize: 13,
                      isSubtitle: true,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],

                  8.vBox,

                  /// Priority, Due Date, Reminder, Nudge & App-Lock badges
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      _MetaPill(
                        icon: FluentIcons.flag_20_filled,
                        label: _priorityLabel(context),
                        color: task.isCompleted
                            ? Theme.of(context).disabledColor
                            : priorityColor,
                      ),
                      if (dueMeta != null)
                        _MetaPill(
                          icon: FluentIcons.calendar_ltr_20_regular,
                          label: dueMeta.$1,
                          color: dueMeta.$2
                              ? colorScheme.error
                              : colorScheme.onSurfaceVariant,
                        ),
                      if (task.reminderMinutes != null)
                        _MetaPill(
                          icon: FluentIcons.clock_20_regular,
                          label: formatMinutesOfDay(
                            context,
                            task.reminderMinutes!,
                          ),
                          color: colorScheme.onSurfaceVariant,
                        ),
                      if (task.reminderMinutes != null && task.nagEnabled)
                        _MetaPill(
                          icon: FluentIcons.alert_urgent_20_regular,
                          label: context.locale
                              .productivity_nag_badge(task.nagIntervalMins),
                          color: task.isCompleted
                              ? Theme.of(context).disabledColor
                              : colorScheme.primary,
                        ),
                      if (hasEnforcement)
                        _MetaPill(
                          icon: task.isCompleted
                              ? FluentIcons.lock_open_20_regular
                              : FluentIcons.lock_closed_20_filled,
                          label: context.locale.productivity_locked_apps_badge(
                            task.blockedApps.length,
                          ),
                          color: task.isCompleted
                              ? Theme.of(context).disabledColor
                              : colorScheme.error,
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MetaPill extends StatelessWidget {
  const _MetaPill({
    required this.icon,
    required this.label,
    required this.color,
  });

  final IconData icon;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return RoundedContainer(
      circularRadius: 8,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      color: color.withValues(alpha: 0.14),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: color),
          4.hBox,
          StyledText(
            label,
            fontSize: 12,
            fontWeight: FontWeight.w500,
            color: color,
          ),
        ],
      ),
    );
  }
}
