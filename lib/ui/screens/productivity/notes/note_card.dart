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
import 'package:mindful/core/database/app_database.dart';
import 'package:mindful/core/enums/item_position.dart';
import 'package:mindful/core/enums/note_type.dart';
import 'package:mindful/core/extensions/ext_build_context.dart';
import 'package:mindful/core/extensions/ext_date_time.dart';
import 'package:mindful/core/extensions/ext_num.dart';
import 'package:mindful/core/utils/widget_utils.dart';
import 'package:mindful/providers/productivity/notes_provider.dart';
import 'package:mindful/ui/common/default_slide_to_remove.dart';
import 'package:mindful/ui/common/rounded_container.dart';
import 'package:mindful/ui/common/styled_text.dart';
import 'package:mindful/ui/dialogs/confirmation_dialog.dart';
import 'package:mindful/ui/screens/productivity/notes/note_editor_sheet.dart';

class NoteCard extends ConsumerWidget {
  const NoteCard({
    super.key,
    required this.note,
    required this.position,
  });

  final NoteItem note;
  final ItemPosition position;

  static const int _maxPreviewChecklistItems = 4;

  Future<void> _confirmDelete(BuildContext context, WidgetRef ref) async {
    final confirmed = await showConfirmationDialog(
      context: context,
      heroTag: "note.card.delete.${note.id}",
      title: context.locale.notes_delete_dialog_title,
      info: context.locale.notes_delete_dialog_info,
      icon: FluentIcons.delete_20_filled,
      positiveLabel: context.locale.dialog_button_remove,
    );

    if (confirmed) {
      await ref.read(notesProvider.notifier).deleteNote(note.id);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colorScheme = Theme.of(context).colorScheme;
    final isChecklist = note.type == NoteType.checklist;
    final items = note.checklistItems;
    final completedItems = items.where((i) => i.isCompleted).length;
    final visibleItems = items.take(_maxPreviewChecklistItems).toList();
    final remainingCount = items.length - visibleItems.length;

    return DefaultSlideToRemove(
      key: ValueKey("note.slide.${note.id}"),
      position: position,
      onDismiss: () => _confirmDelete(context, ref),
      child: RoundedContainer(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        borderRadius: getBorderRadiusFromPosition(position),
        onPressed: () => showNoteEditorSheet(
          context: context,
          existingNote: note,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            /// Header: type icon, title, pin button
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Icon(
                  isChecklist
                      ? FluentIcons.checkbox_checked_20_regular
                      : FluentIcons.note_20_regular,
                  size: 18,
                  color: colorScheme.primary,
                ),
                10.hBox,
                Expanded(
                  child: StyledText(
                    note.title.isNotEmpty
                        ? note.title
                        : context.locale.notes_untitled_label,
                    fontSize: 16,
                    fontWeight: FontWeight.w500,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                IconButton(
                  tooltip: note.isPinned
                      ? context.locale.notes_unpin_tooltip
                      : context.locale.notes_pin_tooltip,
                  visualDensity: VisualDensity.compact,
                  onPressed: () => ref
                      .read(notesProvider.notifier)
                      .togglePinned(note.id, !note.isPinned),
                  icon: Icon(
                    note.isPinned
                        ? FluentIcons.pin_20_filled
                        : FluentIcons.pin_20_regular,
                    size: 18,
                    color: note.isPinned
                        ? colorScheme.primary
                        : colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),

            /// Body preview: plain text OR interactive checklist
            if (!isChecklist && note.content.isNotEmpty) ...[
              6.vBox,
              StyledText(
                note.content,
                fontSize: 14,
                isSubtitle: true,
                maxLines: 4,
                overflow: TextOverflow.ellipsis,
              ),
            ] else if (isChecklist && visibleItems.isNotEmpty) ...[
              6.vBox,
              ...visibleItems.map(
                (item) => InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: () => ref
                      .read(notesProvider.notifier)
                      .toggleChecklistItem(note, item.id),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      children: [
                        Icon(
                          item.isCompleted
                              ? FluentIcons.checkbox_checked_20_filled
                              : FluentIcons.checkbox_unchecked_20_regular,
                          size: 18,
                          color: item.isCompleted
                              ? colorScheme.primary
                              : colorScheme.onSurfaceVariant,
                        ),
                        8.hBox,
                        Expanded(
                          child: Text(
                            item.text,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 14,
                              color: item.isCompleted
                                  ? Theme.of(context).disabledColor
                                  : colorScheme.onSurface,
                              decoration: item.isCompleted
                                  ? TextDecoration.lineThrough
                                  : TextDecoration.none,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              if (remainingCount > 0) ...[
                4.vBox,
                StyledText(
                  context.locale.notes_checklist_more_items(remainingCount),
                  fontSize: 12,
                  color: colorScheme.primary,
                  fontWeight: FontWeight.w500,
                ),
              ],
            ],

            10.vBox,

            /// Footer: checklist progress pill + last updated date
            Row(
              children: [
                if (isChecklist && items.isNotEmpty)
                  RoundedContainer(
                    circularRadius: 8,
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    color: colorScheme.primary.withValues(alpha: 0.14),
                    child: StyledText(
                      context.locale.notes_checklist_progress(
                        completedItems,
                        items.length,
                      ),
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: colorScheme.primary,
                    ),
                  ),
                const Spacer(),
                StyledText(
                  note.updatedAt.dateStringShort(context),
                  fontSize: 12,
                  isSubtitle: true,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
