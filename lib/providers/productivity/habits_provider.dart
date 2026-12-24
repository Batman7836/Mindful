/*
 *
 *  * Copyright (c) 2024 Mindful (https://github.com/akaMrNagar/Mindful)
 *  * Author : Pawan Nagar (https://github.com/akaMrNagar)
 *  *
 *  * This source code is licensed under the GPL-2.0 license license found in the
 *  * LICENSE file in the root directory of this source tree.
 *
 */

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mindful/core/database/app_database.dart';
import 'package:mindful/core/database/daos/productivity_dao.dart';
import 'package:mindful/core/extensions/ext_date_time.dart';
import 'package:mindful/core/services/drift_db_service.dart';
import 'package:mindful/core/services/productivity_sync_service.dart';

@immutable
class HabitsState {
  final List<Habit> habits;
  final Map<int, Set<DateTime>> completedDatesByHabit;
  final bool isLoading;

  const HabitsState({
    this.habits = const [],
    this.completedDatesByHabit = const {},
    this.isLoading = true,
  });

  List<Habit> get activeHabits =>
      habits.where((h) => !h.isArchived).toList(growable: false);

  List<Habit> get archivedHabits =>
      habits.where((h) => h.isArchived).toList(growable: false);

  bool isCompletedOn(int habitId, DateTime date) {
    final normalized = date.dateOnly;
    return completedDatesByHabit[habitId]?.contains(normalized) ?? false;
  }

  int get completedTodayCount {
    final today = DateTime.now().dateOnly;
    return activeHabits.where((h) => isCompletedOn(h.id, today)).length;
  }

  int totalCompletions(int habitId) =>
      completedDatesByHabit[habitId]?.length ?? 0;

  /// Calculates the active consecutive-day streak for [habitId].
  /// Counts backwards from today if completed today, or from yesterday
  /// so an active streak remains visible before today's check-off.
  int currentStreak(int habitId, {DateTime? referenceDate}) {
    final dates = completedDatesByHabit[habitId];
    if (dates == null || dates.isEmpty) return 0;

    final dayKeys = dates.map(_utcDay).toSet();
    final ref = (referenceDate ?? DateTime.now()).dateOnly;
    var cursor = _utcDay(ref);

    if (!dayKeys.contains(cursor)) {
      cursor = cursor.subtract(const Duration(days: 1));
      if (!dayKeys.contains(cursor)) return 0;
    }

    var streak = 0;
    while (dayKeys.contains(cursor)) {
      streak++;
      cursor = cursor.subtract(const Duration(days: 1));
    }
    return streak;
  }

  /// Calculates the longest consecutive-day streak ever achieved for [habitId].
  int longestStreak(int habitId) {
    final dates = completedDatesByHabit[habitId];
    if (dates == null || dates.isEmpty) return 0;

    final sortedUtcDays = dates.map(_utcDay).toSet().toList()..sort();
    var best = 1;
    var current = 1;

    for (var i = 1; i < sortedUtcDays.length; i++) {
      final diff = sortedUtcDays[i].difference(sortedUtcDays[i - 1]).inDays;
      if (diff == 1) {
        current++;
        if (current > best) best = current;
      } else {
        current = 1;
      }
    }
    return best;
  }

  static DateTime _utcDay(DateTime dt) => DateTime.utc(dt.year, dt.month, dt.day);

  HabitsState copyWith({
    List<Habit>? habits,
    Map<int, Set<DateTime>>? completedDatesByHabit,
    bool? isLoading,
  }) {
    return HabitsState(
      habits: habits ?? this.habits,
      completedDatesByHabit:
          completedDatesByHabit ?? this.completedDatesByHabit,
      isLoading: isLoading ?? this.isLoading,
    );
  }
}

final habitsProvider = StateNotifierProvider<HabitsNotifier, HabitsState>(
  (ref) => HabitsNotifier(),
);

class HabitsNotifier extends StateNotifier<HabitsState>
    with WidgetsBindingObserver {
  late final ProductivityDao _dao;

  HabitsNotifier() : super(const HabitsState()) {
    _dao = DriftDbService.instance.driftDb.productivityDao;
    WidgetsBinding.instance.addObserver(this);
    refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      refresh();
    }
  }

  Future<void> refresh() async {
    final habits = await _dao.fetchHabits();
    final logs = await _dao.fetchAllHabitLogs();

    final map = <int, Set<DateTime>>{};
    for (final log in logs) {
      map.putIfAbsent(log.habitId, () => <DateTime>{}).add(log.date.dateOnly);
    }

    if (!mounted) return;
    state = HabitsState(
      habits: habits,
      completedDatesByHabit: map,
      isLoading: false,
    );
  }

  Future<Habit> createHabit({
    required String title,
    String description = "",
    int iconIndex = 0,
    int? reminderMinutes,
    List<bool> reminderDays = const [true, true, true, true, true, true, true],
    bool nagEnabled = false,
    int nagIntervalMins = 15,
    bool enforceBlocking = false,
    List<String> blockedApps = const [],
  }) async {
    final created = await _dao.insertHabit(
      title: title.trim(),
      description: description.trim(),
      iconIndex: iconIndex,
      reminderMinutes: reminderMinutes,
      reminderDays: reminderDays,
      nagEnabled: nagEnabled,
      nagIntervalMins: nagIntervalMins,
      enforceBlocking: enforceBlocking,
      blockedApps: blockedApps,
    );
    await refresh();
    await ProductivitySyncService.syncToNative();
    return created;
  }

  Future<void> updateHabit(Habit habit) async {
    await _dao.updateHabit(
      habit.copyWith(
        title: habit.title.trim(),
        description: habit.description.trim(),
      ),
    );
    await refresh();
    await ProductivitySyncService.syncToNative();
  }

  Future<void> setArchived(int id, bool isArchived) async {
    await _dao.setHabitArchived(id, isArchived);
    await refresh();
    await ProductivitySyncService.syncToNative();
  }

  Future<void> deleteHabit(int id) async {
    await _dao.deleteHabit(id);
    await refresh();
    await ProductivitySyncService.syncToNative();
  }

  Future<bool> toggleCompletion(int habitId, {DateTime? date}) async {
    final targetDate = (date ?? DateTime.now()).dateOnly;
    final isNowCompleted = await _dao.toggleHabitCompletion(
      habitId: habitId,
      date: targetDate,
    );

    if (!mounted) return isNowCompleted;

    final updatedMap = {
      for (final entry in state.completedDatesByHabit.entries)
        entry.key: Set<DateTime>.from(entry.value),
    };
    final habitDates = updatedMap.putIfAbsent(habitId, () => <DateTime>{});
    if (isNowCompleted) {
      habitDates.add(targetDate);
    } else {
      habitDates.remove(targetDate);
    }

    state = state.copyWith(completedDatesByHabit: updatedMap);
    await ProductivitySyncService.syncToNative();
    return isNowCompleted;
  }
}
