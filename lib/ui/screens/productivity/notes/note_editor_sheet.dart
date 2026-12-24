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
import 'package:mindful/config/app_constants.dart';
import 'package:mindful/core/database/app_database.dart';
import 'package:mindful/core/enums/note_type.dart';
import 'package:mindful/core/extensions/ext_build_context.dart';
import 'package:mindful/core/extensions/ext_num.dart';
import 'package:mindful/models/note_checklist_item.dart';
import 'package:mindful/providers/productivity/notes_provider.dart';
import 'package:mindful/ui/common/content_section_header.dart';
import 'package:mindful/ui/common/rounded_container.dart';
import 'package:mindful/ui/common/styled_text.dart';
import 'package:mindful/ui/dialogs/confirmation_dialog.dart';

/// Opens a Material 3 modal bottom sheet to create or edit a [NoteItem].
Future<void> showNoteEditorSheet({
  required BuildContext context,
  NoteItem? existingNote,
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
    builder: (sheetContext) => _NoteEditorSheet(existingNote: existingNote),
  );
}

class _NoteEditorSheet extends ConsumerStatefulWidget {
  const _NoteEditorSheet({this.existingNote});

  final NoteItem? existingNote;

  @override
  ConsumerState<_NoteEditorSheet> createState() => _NoteEditorSheetState();
}

class _NoteEditorSheetState extends ConsumerState<_NoteEditorSheet> {
  late final TextEditingController _titleController;
  late final TextEditingController _contentController;
  late final TextEditingController _newItemController;
  late NoteType _type;
  late bool _isPinned;
  late List<NoteChecklistItem> _checklistItems;
  int _nextItemSeed = 0;
  bool _isSaving = false;

  bool get _isEditing => widget.existingNote != null;

  @override
  void initState() {
    super.initState();
    _titleController =
        TextEditingController(text: widget.existingNote?.title ?? "");
    _contentController =
        TextEditingController(text: widget.existingNote?.content ?? "");
    _newItemController = TextEditingController();
    _type = widget.existingNote?.type ?? NoteType.text;
    _isPinned = widget.existingNote?.isPinned ?? false;
    _checklistItems = List<NoteChecklistItem>.from(
      widget.existingNote?.checklistItems ?? const [],
    );
  }

  @override
  void dispose() {
    _titleController.dispose();
    _contentController.dispose();
    _newItemController.dispose();
    super.dispose();
  }

  String _generateItemId() {
    _nextItemSeed++;
    return "${DateTime.now().microsecondsSinceEpoch}_$_nextItemSeed";
  }

  void _addChecklistItem() {
    final text = _newItemController.text.trim();
    if (text.isEmpty) return;
    setState(() {
      _checklistItems.add(
        NoteChecklistItem(
          id: _generateItemId(),
          text: text,
        ),
      );
      _newItemController.clear();
    });
  }

  void _switchType(NoteType newType) {
    if (_type == newType) return;
    setState(() {
      if (newType == NoteType.checklist &&
          _checklistItems.isEmpty &&
          _contentController.text.trim().isNotEmpty) {
        final lines = _contentController.text
            .split('\n')
            .map((e) => e.trim())
            .where((e) => e.isNotEmpty);
        _checklistItems = lines
            .map((line) => NoteChecklistItem(id: _generateItemId(), text: line))
            .toList();
      } else if (newType == NoteType.text &&
          _contentController.text.trim().isEmpty &&
          _checklistItems.isNotEmpty) {
        _contentController.text =
            _checklistItems.map((e) => e.text).join('\n');
      }
      _type = newType;
    });
  }

  Future<void> _save() async {
    // Capture any uncommitted checklist item text automatically
    if (_type == NoteType.checklist &&
        _newItemController.text.trim().isNotEmpty) {
      _addChecklistItem();
    }

    final title = _titleController.text.trim();
    final content = _contentController.text.trim();

    final isEmptyNote = title.isEmpty &&
        (_type == NoteType.text ? content.isEmpty : _checklistItems.isEmpty);
    if (isEmptyNote) {
      context.showSnackAlert(context.locale.notes_empty_alert);
      return;
    }

    setState(() => _isSaving = true);
    final notifier = ref.read(notesProvider.notifier);

    if (_isEditing) {
      await notifier.updateNote(
        widget.existingNote!.copyWith(
          title: title,
          content: _type == NoteType.text ? content : "",
          type: _type,
          checklistItems:
              _type == NoteType.checklist ? _checklistItems : const [],
          isPinned: _isPinned,
        ),
      );
    } else {
      await notifier.createNote(
        title: title,
        content: _type == NoteType.text ? content : "",
        type: _type,
        checklistItems:
            _type == NoteType.checklist ? _checklistItems : const [],
        isPinned: _isPinned,
      );
    }

    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _deleteNote() async {
    final note = widget.existingNote;
    if (note == null) return;

    final confirmed = await showConfirmationDialog(
      context: context,
      heroTag: "note.delete.${note.id}",
      title: context.locale.notes_delete_dialog_title,
      info: context.locale.notes_delete_dialog_info,
      icon: FluentIcons.delete_20_filled,
      positiveLabel: context.locale.dialog_button_remove,
    );

    if (confirmed && mounted) {
      await ref.read(notesProvider.notifier).deleteNote(note.id);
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
            /// Header + Pin toggle
            Row(
              children: [
                Expanded(
                  child: ContentSectionHeader(
                    title: _isEditing
                        ? context.locale.notes_edit_dialog_title
                        : context.locale.notes_create_dialog_title,
                    padding: const EdgeInsets.only(bottom: 12),
                  ),
                ),
                IconButton.filledTonal(
                  tooltip: _isPinned
                      ? context.locale.notes_unpin_tooltip
                      : context.locale.notes_pin_tooltip,
                  style: IconButton.styleFrom(
                    backgroundColor: _isPinned
                        ? colorScheme.primaryContainer
                        : colorScheme.surfaceContainerHigh,
                    foregroundColor: _isPinned
                        ? colorScheme.onPrimaryContainer
                        : colorScheme.onSurfaceVariant,
                  ),
                  onPressed: () => setState(() => _isPinned = !_isPinned),
                  icon: Icon(
                    _isPinned
                        ? FluentIcons.pin_20_filled
                        : FluentIcons.pin_20_regular,
                    size: 18,
                  ),
                ),
              ],
            ),

            /// Type switch (Plain Note vs Checklist)
            Row(
              children: [
                Expanded(
                  child: _TypeOptionButton(
                    icon: FluentIcons.note_20_regular,
                    label: context.locale.notes_type_text_label,
                    isSelected: _type == NoteType.text,
                    onPressed: () => _switchType(NoteType.text),
                  ),
                ),
                8.hBox,
                Expanded(
                  child: _TypeOptionButton(
                    icon: FluentIcons.checkbox_checked_20_regular,
                    label: context.locale.notes_type_checklist_label,
                    isSelected: _type == NoteType.checklist,
                    onPressed: () => _switchType(NoteType.checklist),
                  ),
                ),
              ],
            ),
            12.vBox,

            /// Title field
            TextField(
              controller: _titleController,
              autofocus: !_isEditing,
              textCapitalization: TextCapitalization.sentences,
              textInputAction: TextInputAction.next,
              decoration: InputDecoration(
                labelText: context.locale.notes_title_hint,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
            ),
            12.vBox,

            /// Note body or interactive checklist editor
            if (_type == NoteType.text)
              TextField(
                controller: _contentController,
                textCapitalization: TextCapitalization.sentences,
                minLines: 4,
                maxLines: 10,
                decoration: InputDecoration(
                  labelText: context.locale.notes_content_hint,
                  alignLabelWithHint: true,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
              )
            else ...[
              /// Existing checklist items
              if (_checklistItems.isNotEmpty)
                Container(
                  constraints: const BoxConstraints(maxHeight: 240),
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: _checklistItems.length,
                    separatorBuilder: (_, __) => 6.vBox,
                    itemBuilder: (context, index) {
                      final item = _checklistItems[index];
                      return RoundedContainer(
                        circularRadius: 12,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        color: colorScheme.surfaceContainerHigh,
                        onPressed: () => setState(() {
                          _checklistItems[index] = item.copyWith(
                            isCompleted: !item.isCompleted,
                          );
                        }),
                        child: Row(
                          children: [
                            Icon(
                              item.isCompleted
                                  ? FluentIcons.checkbox_checked_20_filled
                                  : FluentIcons.checkbox_unchecked_20_regular,
                              size: 20,
                              color: item.isCompleted
                                  ? colorScheme.primary
                                  : colorScheme.onSurfaceVariant,
                            ),
                            10.hBox,
                            Expanded(
                              child: Text(
                                item.text,
                                style: TextStyle(
                                  fontSize: 14,
                                  color: item.isCompleted
                                      ? Theme.of(context).disabledColor
                                      : null,
                                  decoration: item.isCompleted
                                      ? TextDecoration.lineThrough
                                      : TextDecoration.none,
                                ),
                              ),
                            ),
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              onPressed: () => setState(
                                () => _checklistItems.removeAt(index),
                              ),
                              icon: const Icon(
                                FluentIcons.dismiss_20_regular,
                                size: 16,
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),

              if (_checklistItems.isNotEmpty) 10.vBox,

              /// Add new checklist item row
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _newItemController,
                      textCapitalization: TextCapitalization.sentences,
                      textInputAction: TextInputAction.done,
                      onSubmitted: (_) => _addChecklistItem(),
                      decoration: InputDecoration(
                        labelText: context.locale.notes_checklist_add_hint,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                    ),
                  ),
                  8.hBox,
                  IconButton.filledTonal(
                    onPressed: _addChecklistItem,
                    icon: const Icon(FluentIcons.add_20_filled),
                  ),
                ],
              ),
            ],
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
                    onPressed: _isSaving ? null : _deleteNote,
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
                    child: Text(context.locale.notes_save_button),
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

class _TypeOptionButton extends StatelessWidget {
  const _TypeOptionButton({
    required this.icon,
    required this.label,
    required this.isSelected,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final bool isSelected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return RoundedContainer(
      circularRadius: 14,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      color: isSelected
          ? colorScheme.primaryContainer
          : colorScheme.surfaceContainerHigh,
      onPressed: onPressed,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            icon,
            size: 18,
            color: isSelected
                ? colorScheme.onPrimaryContainer
                : colorScheme.onSurfaceVariant,
          ),
          6.hBox,
          StyledText(
            label,
            fontSize: 13,
            fontWeight: isSelected ? FontWeight.w600 : FontWeight.normal,
            color: isSelected
                ? colorScheme.onPrimaryContainer
                : colorScheme.onSurfaceVariant,
          ),
        ],
      ),
    );
  }
}
