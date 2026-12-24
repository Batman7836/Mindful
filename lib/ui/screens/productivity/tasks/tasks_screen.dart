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
import 'package:mindful/core/enums/item_position.dart';
import 'package:mindful/core/enums/task_priority.dart';
import 'package:mindful/core/extensions/ext_build_context.dart';
import 'package:mindful/core/extensions/ext_num.dart';
import 'package:mindful/core/extensions/ext_widget.dart';
import 'package:mindful/core/utils/widget_utils.dart';
import 'package:mindful/providers/productivity/tasks_provider.dart';
import 'package:mindful/ui/common/content_section_header.dart';
import 'package:mindful/ui/common/default_fab_button.dart';
import 'package:mindful/ui/common/default_list_tile.dart';
import 'package:mindful/ui/common/default_refresh_indicator.dart';
import 'package:mindful/ui/common/empty_list_indicator.dart';
import 'package:mindful/ui/common/rounded_container.dart';
import 'package:mindful/ui/common/scaffold_shell.dart';
import 'package:mindful/ui/common/sliver_tabs_bottom_padding.dart';
import 'package:mindful/ui/common/styled_text.dart';
import 'package:mindful/ui/dialogs/confirmation_dialog.dart';
import 'package:mindful/ui/screens/productivity/tasks/task_card.dart';
import 'package:mindful/ui/screens/productivity/tasks/task_editor_sheet.dart';
import 'package:sliver_tools/sliver_tools.dart';

class TasksScreen extends ConsumerStatefulWidget {
  const TasksScreen({super.key});

  @override
  ConsumerState<TasksScreen> createState() => _TasksScreenState();
}

class _TasksScreenState extends ConsumerState<TasksScreen> {
  bool _showCompleted = true;

  Future<void> _confirmClearCompleted(BuildContext context) async {
    final confirmed = await showConfirmationDialog(
      context: context,
      heroTag: "tasks.clear.completed",
      title: context.locale.tasks_clear_completed_dialog_title,
      info: context.locale.tasks_clear_completed_dialog_info,
      icon: FluentIcons.delete_20_filled,
      positiveLabel: context.locale.dialog_button_remove,
    );

    if (confirmed) {
      await ref.read(tasksProvider.notifier).clearCompleted();
    }
  }

  String _filterLabel(BuildContext context, TaskPriority? priority) =>
      switch (priority) {
        null => context.locale.tasks_filter_all,
        TaskPriority.high => context.locale.tasks_priority_high,
        TaskPriority.medium => context.locale.tasks_priority_medium,
        TaskPriority.low => context.locale.tasks_priority_low,
      };

  @override
  Widget build(BuildContext context) {
    final tasksState = ref.watch(tasksProvider);
    final pendingTasks = tasksState.pendingTasks;
    final completedTasks = tasksState.completedTasks;
    final activeFilter = tasksState.priorityFilter;
    final colorScheme = Theme.of(context).colorScheme;

    const filterOptions = <TaskPriority?>[
      null,
      TaskPriority.high,
      TaskPriority.medium,
      TaskPriority.low,
    ];

    return ScaffoldShell(
      items: [
        NavbarItem(
          icon: FluentIcons.reading_list_20_regular,
          filledIcon: FluentIcons.reading_list_20_filled,
          titleText: context.locale.tasks_tab_title,
          actions: [
            if (tasksState.totalCompletedCount > 0)
              IconButton(
                tooltip: context.locale.tasks_clear_completed_button,
                onPressed: () => _confirmClearCompleted(context),
                icon: const Icon(FluentIcons.delete_20_regular),
              ),
          ],
          fab: DefaultFabButton(
            label: context.locale.tasks_new_fab_button,
            icon: FluentIcons.add_20_filled,
            onPressed: () => showTaskEditorSheet(context: context),
          ),
          sliverBody: DefaultRefreshIndicator(
            onRefresh: () => ref.read(tasksProvider.notifier).refresh(),
            child: CustomScrollView(
              physics: const BouncingScrollPhysics(),
              slivers: [
                /// Info
                StyledText(context.locale.tasks_tab_info).sliver,

                14.vSliverBox,

                /// Priority filter bar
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
                              .read(tasksProvider.notifier)
                              .setPriorityFilter(option),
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

                /// Pending section
                if (pendingTasks.isNotEmpty)
                  ContentSectionHeader(
                    title: context.locale
                        .tasks_pending_heading(pendingTasks.length),
                  ).sliver,

                SliverAnimatedSwitcher(
                  duration: 250.ms,
                  child: pendingTasks.isEmpty
                      ? EmptyListIndicator(
                          isHappy: completedTasks.isNotEmpty,
                          info: context.locale.tasks_empty_list_hint,
                        ).sliver
                      : SliverList.builder(
                          itemCount: pendingTasks.length,
                          itemBuilder: (context, index) => TaskCard(
                            task: pendingTasks[index],
                            position: getItemPositionInList(
                              index,
                              pendingTasks.length,
                            ),
                          ),
                        ),
                ),

                /// Collapsible completed tasks section
                if (completedTasks.isNotEmpty) ...[
                  12.vSliverBox,
                  DefaultListTile(
                    position:
                        _showCompleted ? ItemPosition.top : ItemPosition.none,
                    leadingIcon: FluentIcons.checkmark_circle_20_regular,
                    titleText: context.locale
                        .tasks_completed_heading(completedTasks.length),
                    trailing: Icon(
                      _showCompleted
                          ? FluentIcons.chevron_up_20_regular
                          : FluentIcons.chevron_down_20_regular,
                    ),
                    onPressed: () =>
                        setState(() => _showCompleted = !_showCompleted),
                  ).sliver,
                  if (_showCompleted)
                    SliverList.builder(
                      itemCount: completedTasks.length,
                      itemBuilder: (context, index) => TaskCard(
                        task: completedTasks[index],
                        position: index == completedTasks.length - 1
                            ? ItemPosition.bottom
                            : ItemPosition.mid,
                      ),
                    ),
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
