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
import 'package:mindful/core/extensions/ext_build_context.dart';
import 'package:mindful/core/extensions/ext_num.dart';
import 'package:mindful/providers/productivity/habits_provider.dart';
import 'package:mindful/ui/common/content_section_header.dart';
import 'package:mindful/ui/common/rounded_container.dart';
import 'package:mindful/ui/common/styled_text.dart';
import 'package:mindful/ui/dialogs/confirmation_dialog.dart';
import 'package:mindful/ui/screens/productivity/habits/habit_icons.dart';
import 'package:mindful/ui/screens/productivity/widgets/productivity_enforcement_controls.dart';

/// Opens a Material 3 modal bottom sheet to create or edit a [Habit].
Future<void> showHabitEditorSheet({
  required BuildContext context,
  Habit? existingHabit,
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
    builder: (sheetContext) => _HabitEditorSheet(existingHabit: existingHabit),
  );
}

class _HabitEditorSheet extends ConsumerStatefulWidget {
  const _HabitEditorSheet({this.existingHabit});

  final Habit? existingHabit;

  @override
  ConsumerState<_HabitEditorSheet> createState() => _HabitEditorSheetState();
}

class _HabitEditorSheetState extends ConsumerState<_HabitEditorSheet> {
  late final TextEditingController _titleController;
  late final TextEditingController _descriptionController;
  late int _selectedIconIndex;
  int? _reminderMinutes;
  late List<bool> _reminderDays;
  late bool _nagEnabled;
  late int _nagIntervalMins;
  late bool _enforceBlocking;
  late List<String> _blockedApps;
  bool _isSaving = false;

  bool get _isEditing => widget.existingHabit != null;

  @override
  void initState() {
    super.initState();
    final existing = widget.existingHabit;
    _titleController = TextEditingController(text: existing?.title ?? "");
    _descriptionController =
        TextEditingController(text: existing?.description ?? "");
    _selectedIconIndex = existing?.iconIndex ?? 0;
    _reminderMinutes = existing?.reminderMinutes;
    _reminderDays = existing != null && existing.reminderDays.length == 7
        ? List<bool>.from(existing.reminderDays)
        : List<bool>.filled(7, true);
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

  Future<void> _save() async {
    final title = _titleController.text.trim();
    if (title.isEmpty) {
      context.showSnackAlert(context.locale.habits_empty_title_alert);
      return;
    }

    setState(() => _isSaving = true);
    final notifier = ref.read(habitsProvider.notifier);

    if (_isEditing) {
      await notifier.updateHabit(
        widget.existingHabit!.copyWith(
          title: title,
          description: _descriptionController.text.trim(),
          iconIndex: _selectedIconIndex,
          reminderMinutes: Value(_reminderMinutes),
          reminderDays: _reminderDays,
          nagEnabled: _reminderMinutes != null && _nagEnabled,
          nagIntervalMins: _nagIntervalMins,
          enforceBlocking: _enforceBlocking && _blockedApps.isNotEmpty,
          blockedApps: _blockedApps,
        ),
      );
    } else {
      await notifier.createHabit(
        title: title,
        description: _descriptionController.text.trim(),
        iconIndex: _selectedIconIndex,
        reminderMinutes: _reminderMinutes,
        reminderDays: _reminderDays,
        nagEnabled: _reminderMinutes != null && _nagEnabled,
        nagIntervalMins: _nagIntervalMins,
        enforceBlocking: _enforceBlocking && _blockedApps.isNotEmpty,
        blockedApps: _blockedApps,
      );
    }

    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _toggleArchive() async {
    final habit = widget.existingHabit;
    if (habit == null) return;
    await ref
        .read(habitsProvider.notifier)
        .setArchived(habit.id, !habit.isArchived);
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _deleteHabit() async {
    final habit = widget.existingHabit;
    if (habit == null) return;

    final confirmed = await showConfirmationDialog(
      context: context,
      heroTag: "habit.delete.${habit.id}",
      title: context.locale.habits_delete_dialog_title,
      info: context.locale.habits_delete_dialog_info,
      icon: FluentIcons.delete_20_filled,
      positiveLabel: context.locale.dialog_button_remove,
    );

    if (confirmed && mounted) {
      await ref.read(habitsProvider.notifier).deleteHabit(habit.id);
      if (mounted) Navigator.of(context).pop();
    }
  }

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
                  ? context.locale.habits_edit_dialog_title
                  : context.locale.habits_create_dialog_title,
              padding: const EdgeInsets.only(bottom: 12),
            ),

            /// Habit title field
            TextField(
              controller: _titleController,
              autofocus: !_isEditing,
              textCapitalization: TextCapitalization.sentences,
              textInputAction: TextInputAction.next,
              decoration: InputDecoration(
                labelText: context.locale.habits_title_hint,
                prefixIcon: Icon(habitIconAt(_selectedIconIndex)),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
            ),
            12.vBox,

            /// Optional description field
            TextField(
              controller: _descriptionController,
              textCapitalization: TextCapitalization.sentences,
              maxLines: 2,
              decoration: InputDecoration(
                labelText: context.locale.habits_description_hint,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
            ),
            16.vBox,

            /// Icon picker label
            StyledText(
              context.locale.habits_icon_label,
              fontSize: 14,
              isSubtitle: true,
              fontWeight: FontWeight.w600,
            ),
            8.vBox,

            /// Icon palette
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: List.generate(kHabitIcons.length, (index) {
                final isSelected = index == _selectedIconIndex;
                return RoundedContainer(
                  width: 44,
                  height: 44,
                  circularRadius: 14,
                  color: isSelected
                      ? colorScheme.primaryContainer
                      : colorScheme.surfaceContainerHigh,
                  onPressed: () => setState(() => _selectedIconIndex = index),
                  child: Icon(
                    kHabitIcons[index],
                    color: isSelected
                        ? colorScheme.onPrimaryContainer
                        : colorScheme.onSurfaceVariant,
                  ),
                );
              }),
            ),
            16.vBox,

            /// Reminders, persistent nudges, and app-blocking enforcement
            ProductivityEnforcementControls(
              reminderMinutes: _reminderMinutes,
              onReminderMinutesChanged: (v) =>
                  setState(() => _reminderMinutes = v),
              reminderDays: _reminderDays,
              onReminderDaysChanged: (days) =>
                  setState(() => _reminderDays = days),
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

            /// Action buttons
            Row(
              children: [
                if (_isEditing) ...[
                  IconButton.filledTonal(
                    tooltip: widget.existingHabit!.isArchived
                        ? context.locale.habits_unarchive_action
                        : context.locale.habits_archive_action,
                    onPressed: _isSaving ? null : _toggleArchive,
                    icon: Icon(
                      widget.existingHabit!.isArchived
                          ? FluentIcons.arrow_undo_20_regular
                          : FluentIcons.archive_20_regular,
                    ),
                  ),
                  8.hBox,
                  IconButton.filledTonal(
                    tooltip: context.locale.dialog_button_remove,
                    style: IconButton.styleFrom(
                      backgroundColor: colorScheme.errorContainer,
                      foregroundColor: colorScheme.onErrorContainer,
                    ),
                    onPressed: _isSaving ? null : _deleteHabit,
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
                    child: Text(context.locale.habits_save_button),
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
