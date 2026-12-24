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
import 'package:mindful/core/enums/task_priority.dart';
import 'package:mindful/core/services/drift_db_service.dart';
import 'package:mindful/core/services/productivity_sync_service.dart';

@immutable
class TasksState {
  final List<TaskItem> tasks;
  final TaskPriority? priorityFilter;
  final bool isLoading;

  const TasksState({
    this.tasks = const [],
    this.priorityFilter,
    this.isLoading = true,
  });

  List<TaskItem> get _filtered => priorityFilter == null
      ? tasks
      : tasks.where((t) => t.priority == priorityFilter).toList(growable: false);

  List<TaskItem> get pendingTasks =>
      _filtered.where((t) => !t.isCompleted).toList(growable: false);

  List<TaskItem> get completedTasks =>
      _filtered.where((t) => t.isCompleted).toList(growable: false);

  int get totalPendingCount => tasks.where((t) => !t.isCompleted).length;

  int get totalCompletedCount => tasks.where((t) => t.isCompleted).length;

  TasksState copyWith({
    List<TaskItem>? tasks,
    TaskPriority? Function()? priorityFilter,
    bool? isLoading,
  }) {
    return TasksState(
      tasks: tasks ?? this.tasks,
      priorityFilter:
          priorityFilter != null ? priorityFilter() : this.priorityFilter,
      isLoading: isLoading ?? this.isLoading,
    );
  }
}

final tasksProvider = StateNotifierProvider<TasksNotifier, TasksState>(
  (ref) => TasksNotifier(),
);

class TasksNotifier extends StateNotifier<TasksState>
    with WidgetsBindingObserver {
  late final ProductivityDao _dao;

  TasksNotifier() : super(const TasksState()) {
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
    final tasks = await _dao.fetchTasks();
    if (!mounted) return;
    state = state.copyWith(tasks: tasks, isLoading: false);
  }

  void setPriorityFilter(TaskPriority? priority) {
    state = state.copyWith(priorityFilter: () => priority);
  }

  Future<TaskItem> createTask({
    required String title,
    String description = "",
    TaskPriority priority = TaskPriority.medium,
    DateTime? dueDate,
    int? reminderMinutes,
    bool nagEnabled = false,
    int nagIntervalMins = 15,
    bool enforceBlocking = false,
    List<String> blockedApps = const [],
  }) async {
    final created = await _dao.insertTask(
      title: title.trim(),
      description: description.trim(),
      priority: priority,
      dueDate: dueDate,
      reminderMinutes: reminderMinutes,
      nagEnabled: nagEnabled,
      nagIntervalMins: nagIntervalMins,
      enforceBlocking: enforceBlocking,
      blockedApps: blockedApps,
    );
    await refresh();
    await ProductivitySyncService.syncToNative();
    return created;
  }

  Future<void> updateTask(TaskItem task) async {
    await _dao.updateTask(
      task.copyWith(
        title: task.title.trim(),
        description: task.description.trim(),
      ),
    );
    await refresh();
    await ProductivitySyncService.syncToNative();
  }

  Future<void> toggleCompletion(int id, bool isCompleted) async {
    await _dao.toggleTaskCompletion(id, isCompleted);
    await refresh();
    await ProductivitySyncService.syncToNative();
  }

  Future<void> deleteTask(int id) async {
    await _dao.deleteTask(id);
    await refresh();
    await ProductivitySyncService.syncToNative();
  }

  Future<void> clearCompleted() async {
    await _dao.clearCompletedTasks();
    await refresh();
    await ProductivitySyncService.syncToNative();
  }
}
