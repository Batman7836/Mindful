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
import 'package:mindful/core/extensions/ext_build_context.dart';
import 'package:mindful/core/extensions/ext_num.dart';
import 'package:mindful/core/extensions/ext_widget.dart';
import 'package:mindful/core/utils/widget_utils.dart';
import 'package:mindful/providers/productivity/habits_provider.dart';
import 'package:mindful/ui/common/content_section_header.dart';
import 'package:mindful/ui/common/default_fab_button.dart';
import 'package:mindful/ui/common/default_list_tile.dart';
import 'package:mindful/ui/common/default_refresh_indicator.dart';
import 'package:mindful/ui/common/empty_list_indicator.dart';
import 'package:mindful/ui/common/rounded_container.dart';
import 'package:mindful/ui/common/scaffold_shell.dart';
import 'package:mindful/ui/common/sliver_tabs_bottom_padding.dart';
import 'package:mindful/ui/common/styled_text.dart';
import 'package:mindful/ui/screens/productivity/habits/habit_card.dart';
import 'package:mindful/ui/screens/productivity/habits/habit_editor_sheet.dart';
import 'package:sliver_tools/sliver_tools.dart';

class HabitsScreen extends ConsumerStatefulWidget {
  const HabitsScreen({super.key});

  @override
  ConsumerState<HabitsScreen> createState() => _HabitsScreenState();
}

class _HabitsScreenState extends ConsumerState<HabitsScreen> {
  bool _showArchived = false;

  @override
  Widget build(BuildContext context) {
    final habitsState = ref.watch(habitsProvider);
    final activeHabits = habitsState.activeHabits;
    final archivedHabits = habitsState.archivedHabits;
    final completedToday = habitsState.completedTodayCount;
    final progress =
        activeHabits.isEmpty ? 0.0 : completedToday / activeHabits.length;

    return ScaffoldShell(
      items: [
        NavbarItem(
          icon: FluentIcons.drink_coffee_20_regular,
          filledIcon: FluentIcons.drink_coffee_20_filled,
          titleText: context.locale.habits_tab_title,
          fab: DefaultFabButton(
            label: context.locale.habits_new_fab_button,
            icon: FluentIcons.add_20_filled,
            onPressed: () => showHabitEditorSheet(context: context),
          ),
          sliverBody: DefaultRefreshIndicator(
            onRefresh: () => ref.read(habitsProvider.notifier).refresh(),
            child: CustomScrollView(
              physics: const BouncingScrollPhysics(),
              slivers: [
                /// Info
                StyledText(context.locale.habits_tab_info).sliver,

                16.vSliverBox,

                /// Daily summary card when active habits exist
                if (activeHabits.isNotEmpty) ...[
                  RoundedContainer(
                    padding: const EdgeInsets.all(16),
                    circularRadius: 20,
                    color: Theme.of(context).colorScheme.secondaryContainer,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              FluentIcons.checkmark_circle_20_filled,
                              size: 20,
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSecondaryContainer,
                            ),
                            8.hBox,
                            Expanded(
                              child: StyledText(
                                context.locale.habits_today_progress(
                                  completedToday,
                                  activeHabits.length,
                                ),
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSecondaryContainer,
                              ),
                            ),
                            StyledText(
                              "${(progress * 100).round()}%",
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSecondaryContainer,
                            ),
                          ],
                        ),
                        10.vBox,
                        ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: LinearProgressIndicator(
                            value: progress,
                            minHeight: 8,
                          ),
                        ),
                      ],
                    ),
                  ).sliver,
                  ContentSectionHeader(
                    title: context.locale.habits_active_heading,
                  ).sliver,
                ],

                /// Active habits list or empty indicator
                SliverAnimatedSwitcher(
                  duration: 250.ms,
                  child: activeHabits.isEmpty
                      ? EmptyListIndicator(
                          isHappy: archivedHabits.isNotEmpty,
                          info: context.locale.habits_empty_list_hint,
                        ).sliver
                      : SliverList.builder(
                          itemCount: activeHabits.length,
                          itemBuilder: (context, index) => HabitCard(
                            habit: activeHabits[index],
                            position: getItemPositionInList(
                              index,
                              activeHabits.length,
                            ),
                          ),
                        ),
                ),

                /// Collapsible Archived habits section
                if (archivedHabits.isNotEmpty) ...[
                  12.vSliverBox,
                  DefaultListTile(
                    position: _showArchived
                        ? ItemPosition.top
                        : ItemPosition.none,
                    leadingIcon: FluentIcons.archive_20_regular,
                    titleText: context.locale.habits_show_archived_button(
                      archivedHabits.length,
                    ),
                    trailing: Icon(
                      _showArchived
                          ? FluentIcons.chevron_up_20_regular
                          : FluentIcons.chevron_down_20_regular,
                    ),
                    onPressed: () =>
                        setState(() => _showArchived = !_showArchived),
                  ).sliver,
                  if (_showArchived)
                    SliverList.builder(
                      itemCount: archivedHabits.length,
                      itemBuilder: (context, index) => HabitCard(
                        habit: archivedHabits[index],
                        position: index == archivedHabits.length - 1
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
