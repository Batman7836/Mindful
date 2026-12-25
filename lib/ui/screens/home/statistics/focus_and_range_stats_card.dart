import 'dart:math';

import 'package:fluentui_system_icons/fluentui_system_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mindful/core/extensions/ext_build_context.dart';
import 'package:mindful/core/extensions/ext_date_time.dart';
import 'package:mindful/core/extensions/ext_duration.dart';
import 'package:mindful/core/extensions/ext_num.dart';
import 'package:mindful/core/services/drift_db_service.dart';
import 'package:mindful/models/usage_model.dart';
import 'package:mindful/providers/apps/apps_info_provider.dart';
import 'package:mindful/providers/shared_unique_data_provider.dart';
import 'package:mindful/ui/common/content_section_header.dart';
import 'package:mindful/ui/common/rounded_container.dart';
import 'package:mindful/ui/common/styled_text.dart';

/// Displays:
/// 1. Daily Focus Time bar chart for the selected week (#350, #220)
/// 2. Weekly / Monthly / Yearly / Custom Date Range usage overview (#292, #77)
class FocusAndRangeStatsCard extends ConsumerStatefulWidget {
  const FocusAndRangeStatsCard({
    super.key,
    required this.selectedWeek,
  });

  final DateTimeRange selectedWeek;

  @override
  ConsumerState<FocusAndRangeStatsCard> createState() =>
      _FocusAndRangeStatsCardState();
}

class _FocusAndRangeStatsCardState
    extends ConsumerState<FocusAndRangeStatsCard> {
  int _rangePreset = 0; // 0 = 7d, 1 = 30d, 2 = 365d, 3 = custom
  DateTimeRange? _customRange;
  Map<DateTime, int> _focusByDay = {};
  Map<String, UsageModel> _rangeUsage = {};
  int _rangeFocusSec = 0;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  @override
  void didUpdateWidget(covariant FocusAndRangeStatsCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedWeek != widget.selectedWeek) {
      _loadData();
    }
  }

  DateTimeRange _resolveRange() {
    final now = DateTime.now().dateOnly;
    return switch (_rangePreset) {
      1 => DateTimeRange(start: now.subtract(const Duration(days: 29)), end: now),
      2 => DateTimeRange(start: now.subtract(const Duration(days: 364)), end: now),
      3 => _customRange ??
          DateTimeRange(start: now.subtract(const Duration(days: 6)), end: now),
      _ => DateTimeRange(start: now.subtract(const Duration(days: 6)), end: now),
    };
  }

  Future<void> _loadData() async {
    final dao = DriftDbService.instance.driftDb.dynamicRecordsDao;
    final excluded = ref.read(sharedUniqueDataProvider).excludedApps;
    final focusMap = await dao.fetchSessionsDurationMapForInterval(
      widget.selectedWeek.start,
      widget.selectedWeek.end.add(const Duration(days: 1)),
    );

    final range = _resolveRange();
    final aggregatedUsage = await dao.fetchAggregatedAppsUsageForRange(
      start: range.start,
      end: range.end,
      excludedApps: excluded,
    );
    final rangeFocus = await dao.fetchSessionsDurationForInterval(
      range.start,
      range.end.add(const Duration(days: 1)),
    );

    if (!mounted) return;
    setState(() {
      _focusByDay = focusMap;
      _rangeUsage = aggregatedUsage;
      _rangeFocusSec = rangeFocus;
    });
  }

  Future<void> _pickCustomRange() async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(now.year - 2),
      lastDate: now,
      initialDateRange: _customRange ??
          DateTimeRange(
            start: now.subtract(const Duration(days: 6)),
            end: now,
          ),
    );
    if (picked == null) return;
    setState(() {
      _rangePreset = 3;
      _customRange = DateTimeRange(
        start: picked.start.dateOnly,
        end: picked.end.dateOnly,
      );
    });
    await _loadData();
  }

  @override
  Widget build(BuildContext context) {
    final appInfos = ref.watch(appsInfoProvider).value ?? {};
    final days = List.generate(
      7,
      (i) => widget.selectedWeek.start.add(Duration(days: i)).dateOnly,
    );
    final maxFocus = days.fold<int>(
      60,
      (m, d) => max(m, _focusByDay[d] ?? 0),
    );
    final totalWeekFocus = days.fold<int>(0, (s, d) => s + (_focusByDay[d] ?? 0));

    final totalRangeScreenSec =
        _rangeUsage.values.fold<int>(0, (s, u) => s + u.screenTime);
    final topApps = _rangeUsage.entries.toList()
      ..sort((a, b) => b.value.screenTime.compareTo(a.value.screenTime));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        /// 1. Focus Time Bar Graph (#350, #220)
        ContentSectionHeader(title: context.locale.stats_focus_chart_heading),
        RoundedContainer(
          padding: const EdgeInsets.all(16),
          circularRadius: 20,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  StyledText(
                    totalWeekFocus.seconds.toTimeShort(context),
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                  const Icon(FluentIcons.brain_circuit_20_regular, size: 20),
                ],
              ),
              12.vBox,
              SizedBox(
                height: 84,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    for (final day in days) ...[
                      Expanded(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            Expanded(
                              child: Align(
                                alignment: Alignment.bottomCenter,
                                child: FractionallySizedBox(
                                  heightFactor: ((_focusByDay[day] ?? 0) / maxFocus)
                                      .clamp(0.06, 1.0),
                                  child: Container(
                                    width: 14,
                                    decoration: BoxDecoration(
                                      color: (_focusByDay[day] ?? 0) > 0
                                          ? Theme.of(context).colorScheme.primary
                                          : Theme.of(context)
                                              .colorScheme
                                              .surfaceContainerHighest,
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            6.vBox,
                            StyledText(
                              const ['M', 'T', 'W', 'T', 'F', 'S', 'S']
                                  [day.weekday - 1],
                              fontSize: 11,
                              isSubtitle: true,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),

        16.vBox,

        /// 2. Extended Usage Overview (7d / 30d / Year / Custom Date Range #292, #77)
        ContentSectionHeader(title: context.locale.stats_range_overview_heading),
        RoundedContainer(
          padding: const EdgeInsets.all(16),
          circularRadius: 20,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                children: [
                  ChoiceChip(
                    label: Text(context.locale.stats_range_week),
                    selected: _rangePreset == 0,
                    onSelected: (_) {
                      setState(() => _rangePreset = 0);
                      _loadData();
                    },
                  ),
                  ChoiceChip(
                    label: Text(context.locale.stats_range_month),
                    selected: _rangePreset == 1,
                    onSelected: (_) {
                      setState(() => _rangePreset = 1);
                      _loadData();
                    },
                  ),
                  ChoiceChip(
                    label: Text(context.locale.stats_range_year),
                    selected: _rangePreset == 2,
                    onSelected: (_) {
                      setState(() => _rangePreset = 2);
                      _loadData();
                    },
                  ),
                  ActionChip(
                    label: Text(context.locale.stats_range_custom),
                    avatar: const Icon(FluentIcons.calendar_ltr_20_regular, size: 16),
                    onPressed: _pickCustomRange,
                  ),
                ],
              ),
              12.vBox,
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  StyledText(
                    'Screen: ${totalRangeScreenSec.seconds.toTimeShort(context)}',
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                  StyledText(
                    'Focus: ${_rangeFocusSec.seconds.toTimeShort(context)}',
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ],
              ),
              if (topApps.isNotEmpty) ...[
                10.vBox,
                for (final entry in topApps.take(5))
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: StyledText(
                            appInfos[entry.key]?.name ?? entry.key,
                            fontSize: 13,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        StyledText(
                          entry.value.screenTime.seconds.toTimeShort(context),
                          fontSize: 13,
                          isSubtitle: true,
                        ),
                      ],
                    ),
                  ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
