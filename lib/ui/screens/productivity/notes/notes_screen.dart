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
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mindful/core/enums/note_type.dart';
import 'package:mindful/core/extensions/ext_build_context.dart';
import 'package:mindful/core/extensions/ext_num.dart';
import 'package:mindful/core/extensions/ext_widget.dart';
import 'package:mindful/core/utils/widget_utils.dart';
import 'package:mindful/providers/productivity/notes_provider.dart';
import 'package:mindful/ui/common/content_section_header.dart';
import 'package:mindful/ui/common/default_fab_button.dart';
import 'package:mindful/ui/common/default_refresh_indicator.dart';
import 'package:mindful/ui/common/empty_list_indicator.dart';
import 'package:mindful/ui/common/rounded_container.dart';
import 'package:mindful/ui/common/scaffold_shell.dart';
import 'package:mindful/ui/common/sliver_tabs_bottom_padding.dart';
import 'package:mindful/ui/common/styled_text.dart';
import 'package:mindful/ui/screens/productivity/notes/note_card.dart';
import 'package:mindful/ui/screens/productivity/notes/note_editor_sheet.dart';
import 'package:sliver_tools/sliver_tools.dart';

class NotesScreen extends ConsumerWidget {
  const NotesScreen({super.key});

  String _filterLabel(BuildContext context, NoteType? type) => switch (type) {
        null => context.locale.notes_filter_all,
        NoteType.text => context.locale.notes_type_text_label,
        NoteType.checklist => context.locale.notes_type_checklist_label,
      };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notesState = ref.watch(notesProvider);
    final pinnedNotes = notesState.pinnedNotes;
    final otherNotes = notesState.otherNotes;
    final activeFilter = notesState.typeFilter;
    final colorScheme = Theme.of(context).colorScheme;
    final hasAnyNotes = pinnedNotes.isNotEmpty || otherNotes.isNotEmpty;

    const filterOptions = <NoteType?>[
      null,
      NoteType.text,
      NoteType.checklist,
    ];

    return ScaffoldShell(
      items: [
        NavbarItem(
          icon: FluentIcons.note_20_regular,
          filledIcon: FluentIcons.note_20_filled,
          titleText: context.locale.notes_tab_title,
          fab: DefaultFabButton(
            label: context.locale.notes_new_fab_button,
            icon: FluentIcons.add_20_filled,
            onPressed: () => showNoteEditorSheet(context: context),
          ),
          sliverBody: DefaultRefreshIndicator(
            onRefresh: () => ref.read(notesProvider.notifier).refresh(),
            child: CustomScrollView(
              physics: const BouncingScrollPhysics(),
              slivers: [
                /// Info
                StyledText(context.locale.notes_tab_info).sliver,

                14.vSliverBox,

                /// Type filter bar
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: filterOptions.map((option) {
                      final isSelected = activeFilter == option;
                      return Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: RoundedContainer(
                          circularRadius: 12,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 8,
                          ),
                          color: isSelected
                              ? colorScheme.primaryContainer
                              : colorScheme.surfaceContainer,
                          onPressed: () => ref
                              .read(notesProvider.notifier)
                              .setTypeFilter(option),
                          child: StyledText(
                            _filterLabel(context, option),
                            fontSize: 13,
                            fontWeight:
                                isSelected ? FontWeight.w600 : FontWeight.normal,
                            color: isSelected
                                ? colorScheme.onPrimaryContainer
                                : colorScheme.onSurfaceVariant,
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ).sliver,

                /// Empty state vs Pinned + Others lists
                if (!hasAnyNotes)
                  SliverAnimatedSwitcher(
                    duration: 250.ms,
                    child: EmptyListIndicator(
                      info: context.locale.notes_empty_list_hint,
                    ).sliver,
                  )
                else ...[
                  /// Pinned notes section
                  if (pinnedNotes.isNotEmpty) ...[
                    ContentSectionHeader(
                      title: context.locale.notes_pinned_heading,
                    ).sliver,
                    SliverList.builder(
                      itemCount: pinnedNotes.length,
                      itemBuilder: (context, index) => NoteCard(
                        note: pinnedNotes[index],
                        position: getItemPositionInList(
                          index,
                          pinnedNotes.length,
                        ),
                      ),
                    ),
                  ],

                  /// Other notes section
                  if (otherNotes.isNotEmpty) ...[
                    if (pinnedNotes.isNotEmpty)
                      ContentSectionHeader(
                        title: context.locale.notes_others_heading,
                      ).sliver
                    else
                      12.vSliverBox,
                    SliverList.builder(
                      itemCount: otherNotes.length,
                      itemBuilder: (context, index) => NoteCard(
                        note: otherNotes[index],
                        position: getItemPositionInList(
                          index,
                          otherNotes.length,
                        ),
                      ),
                    ),
                  ],
                ],

                const SliverTabsBottomPadding(),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
