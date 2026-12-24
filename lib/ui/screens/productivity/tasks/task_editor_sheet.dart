/*
 *
 *  * Copyright (c) 2024 Mindful (https://github.com/akaMrNagar/Mindful)
 *  * Author : Pawan Nagar (https://github.com/akaMrNagar)
 *  *
 *  * This source code is licensed under the GPL-2.0 license license found in the
 *  * LICENSE file in the root directory of this source tree.
 *
 */

import 'package:drift/drift.dart' show Value;
import 'package:fluentui_system_icons/fluentui_system_icons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mindful/config/app_constants.dart';
import 'package:mindful/core/database/app_database.dart';
import 'package:mindful/core/enums/task_priority.dart';
import 'package:mindful/core/extensions/ext_build_context.dart';
import 'package:mindful/core/extensions/ext_date_time.dart';
import 'package:mindful/core/extensions/ext_num.dart';
import 'package:mindful/providers/productivity/tasks_provider.dart';
import 'package:mindful/ui/common/content_section_header.dart';
import 'package:mindful/ui/common/rounded_container.dart';
import 'package:mindful/ui/common/styled_text.dart';
import 'package:mindful/ui/dialogs/confirmation_dialog.dart';
import 'package:mindful/ui/screens/productivity/widgets/productivity_enforcement_controls.dart';

/// Opens a Material 3 modal bottom sheet to create or edit a [TaskItem].
Future<void> showTaskEditorSheet({
  required BuildContext context,
  TaskItem? existingTask,
}) async {
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    sheetAnimationStyle: AnimationStyle(
      duration: AppConstants.defaultAnimDuration,
      curve: Curves.easeOutBack,
      reverseDuration: AppConstants.defaultAnimDuration,
      reverseCurve: Curves.easeOutBack.flipped,
    ),
    builder: (sheetContext) => _TaskEditorSheet(existingTask: existingTask),
  );
}

class _TaskEditorSheet extends ConsumerStatefulWidget {
  const _TaskEditorSheet({this.existingTask});

  final TaskItem? existingTask;

  @override
  ConsumerState<_TaskEditorSheet> createState() => _TaskEditorSheetState();
}

class _TaskEditorSheetState extends ConsumerState<_TaskEditorSheet> {
  late final TextEditingController _titleController;
  late final TextEditingController _descriptionController;
  late TaskPriority _priority;
  DateTime? _dueDate;
  int? _reminderMinutes;
  late bool _nagEnabled;
  late int _nagIntervalMins;
  late bool _enforceBlocking;
  late List<String> _blockedApps;
  bool _isSaving = false;

  bool get _isEditing => widget.existingTask != null;

  @override
  void initState() {
    super.initState();
    final existing = widget.existingTask;
    _titleController = TextEditingController(text: existing?.title ?? "");
    _descriptionController =
        TextEditingController(text: existing?.description ?? "");
    _priority = existing?.priority ?? TaskPriority.medium;
    _dueDate = existing?.dueDate?.dateOnly;
    _reminderMinutes = existing?.reminderMinutes;
    _nagEnabled = existing?.nagEnabled ?? false;
    _nagIntervalMins = existing?.nagIntervalMins ?? 15;
    _enforceBlocking = existing?.enforceBlocking ?? false;
    _blockedApps = List<String>.from(existing?.blockedApps ?? const []);
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  Future<void> _pickDueDate() async {
    final now = DateTime.now().dateOnly;
    final picked = await showDatePicker(
      context: context,
      initialDate: _dueDate ?? now,
      firstDate: DateTime(now.year - 2),
      lastDate: DateTime(now.year + 10),
    );
    if (picked != null && mounted) {
      setState(() => _dueDate = picked.dateOnly);
    }
  }

  Future<void> _save() async {
    final title = _titleController.text.trim();
    if (title.isEmpty) {
      context.showSnackAlert(context.locale.tasks_empty_title_alert);
      return;
    }

    setState(() => _isSaving = true);
    final notifier = ref.read(tasksProvider.notifier);

    if (_isEditing) {
      await notifier.updateTask(
        widget.existingTask!.copyWith(
          title: title,
          description: _descriptionController.text.trim(),
          priority: _priority,
          dueDate: Value(_dueDate),
          reminderMinutes: Value(_reminderMinutes),
          nagEnabled: _reminderMinutes != null && _nagEnabled,
          nagIntervalMins: _nagIntervalMins,
          enforceBlocking: _enforceBlocking && _blockedApps.isNotEmpty,
          blockedApps: _blockedApps,
        ),
      );
    } else {
      await notifier.createTask(
        title: title,
        description: _descriptionController.text.trim(),
        priority: _priority,
        dueDate: _dueDate,
        reminderMinutes: _reminderMinutes,
        nagEnabled: _reminderMinutes != null && _nagEnabled,
        nagIntervalMins: _nagIntervalMins,
        enforceBlocking: _enforceBlocking && _blockedApps.isNotEmpty,
        blockedApps: _blockedApps,
      );
    }

    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _deleteTask() async {
    final task = widget.existingTask;
    if (task == null) return;

    final confirmed = await showConfirmationDialog(
      context: context,
      heroTag: "task.delete.${task.id}",
      title: context.locale.tasks_delete_dialog_title,
      info: context.locale.tasks_delete_dialog_info,
      icon: FluentIcons.delete_20_filled,
      positiveLabel: context.locale.dialog_button_remove,
    );

    if (confirmed && mounted) {
      await ref.read(tasksProvider.notifier).deleteTask(task.id);
      if (mounted) Navigator.of(context).pop();
    }
  }

  String _priorityLabel(BuildContext context, TaskPriority priority) =>
      switch (priority) {
        TaskPriority.low => context.locale.tasks_priority_low,
        TaskPriority.medium => context.locale.tasks_priority_medium,
        TaskPriority.high => context.locale.tasks_priority_high,
      };

  Color _priorityAccent(ColorScheme colorScheme, TaskPriority priority) =>
      switch (priority) {
        TaskPriority.low => colorScheme.onSurfaceVariant,
        TaskPriority.medium => colorScheme.primary,
        TaskPriority.high => colorScheme.error,
      };

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, bottomInset + 20),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            /// Sheet title
            ContentSectionHeader(
              title: _isEditing
                  ? context.locale.tasks_edit_dialog_title
                  : context.locale.tasks_create_dialog_title,
              padding: const EdgeInsets.only(bottom: 12),
            ),

            /// Title
            TextField(
              controller: _titleController,
              autofocus: !_isEditing,
              textCapitalization: TextCapitalization.sentences,
              textInputAction: TextInputAction.next,
              decoration: InputDecoration(
                labelText: context.locale.tasks_title_hint,
                prefixIcon: const Icon(FluentIcons.reading_list_20_regular),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
            ),
            12.vBox,

            /// Optional description
            TextField(
              controller: _descriptionController,
              textCapitalization: TextCapitalization.sentences,
              maxLines: 3,
              minLines: 1,
              decoration: InputDecoration(
                labelText: context.locale.tasks_description_hint,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
            ),
            16.vBox,

            /// Priority selector
            StyledText(
              context.locale.tasks_priority_label,
              fontSize: 14,
              isSubtitle: true,
              fontWeight: FontWeight.w600,
            ),
            8.vBox,
            Row(
              children: TaskPriority.values.map((priority) {
                final selected = _priority == priority;
                final accent = _priorityAccent(colorScheme, priority);
                return Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(
                      right: priority != TaskPriority.values.last ? 8 : 0,
                    ),
                    child: RoundedContainer(
                      circularRadius: 14,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 10,
                      ),
                      color: selected
                          ? accent.withValues(alpha: 0.18)
                          : colorScheme.surfaceContainerHigh,
                      onPressed: () => setState(() => _priority = priority),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            selected
                                ? FluentIcons.flag_20_filled
                                : FluentIcons.flag_20_regular,
                            size: 16,
                            color: selected
                                ? accent
                                : colorScheme.onSurfaceVariant,
                          ),
                          6.hBox,
                          Flexible(
                            child: StyledText(
                              _priorityLabel(context, priority),
                              fontSize: 13,
                              fontWeight: selected
                                  ? FontWeight.w600
                                  : FontWeight.normal,
                              color: selected
                                  ? accent
                                  : colorScheme.onSurfaceVariant,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
            16.vBox,

            /// Optional due date picker
            StyledText(
              context.locale.tasks_due_date_label,
              fontSize: 14,
              isSubtitle: true,
              fontWeight: FontWeight.w600,
            ),
            8.vBox,
            RoundedContainer(
              circularRadius: 16,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              color: colorScheme.surfaceContainerHigh,
              onPressed: _pickDueDate,
              child: Row(
                children: [
                  Icon(
                    FluentIcons.calendar_ltr_20_regular,
                    size: 20,
                    color: _dueDate != null
                        ? colorScheme.primary
                        : colorScheme.onSurfaceVariant,
                  ),
                  12.hBox,
                  Expanded(
                    child: StyledText(
                      _dueDate != null
                          ? _dueDate!.dateString(context)
                          : context.locale.tasks_no_due_date_label,
                      fontSize: 14,
                      color: _dueDate != null
                          ? colorScheme.onSurface
                          : colorScheme.onSurfaceVariant,
                    ),
                  ),
                  if (_dueDate != null)
                    IconButton(
                      tooltip: context.locale.tasks_clear_date_tooltip,
                      visualDensity: VisualDensity.compact,
                      onPressed: () => setState(() => _dueDate = null),
                      icon: const Icon(
                        FluentIcons.dismiss_20_regular,
                        size: 18,
                      ),
                    ),
                ],
              ),
            ),
            16.vBox,

            /// Reminders, persistent nudges, and app-blocking enforcement
            ProductivityEnforcementControls(
              reminderMinutes: _reminderMinutes,
              onReminderMinutesChanged: (v) =>
                  setState(() => _reminderMinutes = v),
              nagEnabled: _nagEnabled,
              onNagEnabledChanged: (v) => setState(() => _nagEnabled = v),
              nagIntervalMins: _nagIntervalMins,
              onNagIntervalChanged: (v) => setState(() => _nagIntervalMins = v),
              enforceBlocking: _enforceBlocking,
              onEnforceBlockingChanged: (v) =>
                  setState(() => _enforceBlocking = v),
              blockedApps: _blockedApps,
              onBlockedAppsChanged: (apps) =>
                  setState(() => _blockedApps = apps),
            ),
            20.vBox,

            /// Actions
            Row(
              children: [
                if (_isEditing) ...[
                  IconButton.filledTonal(
                    tooltip: context.locale.dialog_button_remove,
                    style: IconButton.styleFrom(
                      backgroundColor: colorScheme.errorContainer,
                      foregroundColor: colorScheme.onErrorContainer,
                    ),
                    onPressed: _isSaving ? null : _deleteTask,
                    icon: const Icon(FluentIcons.delete_20_regular),
                  ),
                  12.hBox,
                ],
                Expanded(
                  child: FilledButton(
                    onPressed: _isSaving ? null : _save,
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    child: Text(context.locale.tasks_save_button),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
