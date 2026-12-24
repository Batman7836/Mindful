/*
 *
 *  * Copyright (c) 2024 Mindful (https://github.com/akaMrNagar/Mindful)
 *  * Author : Pawan Nagar (https://github.com/akaMrNagar)
 *  *
 *  * This source code is licensed under the GPL-2.0 license license found in the
 *  * LICENSE file in the root directory of this source tree.
 *
 */

import 'package:flutter/foundation.dart';
import 'package:mindful/core/extensions/ext_date_time.dart';
import 'package:mindful/core/services/drift_db_service.dart';
import 'package:mindful/core/services/method_channel_service.dart';

/// Reads active Productivity habits & tasks from Drift and syncs their
/// reminder, nag, and app-blocking schedules to native Android.
class ProductivitySyncService {
  ProductivitySyncService._();

  static Future<void> syncToNative() async {
    try {
      final dao = DriftDbService.instance.driftDb.productivityDao;
      final habits = await dao.fetchHabits(isArchived: false);
      final logs = await dao.fetchAllHabitLogs();
      final tasks = await dao.fetchTasks();

      final today = DateTime.now().dateOnly;
      final completedTodayHabitIds = logs
          .where((l) => l.date.dateOnly == today)
          .map((l) => l.habitId)
          .toSet();

      final payload = <String, dynamic>{
        'habits': habits
            .where((h) => h.reminderMinutes != null || h.enforceBlocking)
            .map(
              (h) => {
                'id': h.id,
                'title': h.title,
                'reminderMinutes': h.reminderMinutes,
                'reminderDays': h.reminderDays,
                'nagEnabled': h.nagEnabled,
                'nagIntervalMins': h.nagIntervalMins,
                'enforceBlocking': h.enforceBlocking,
                'blockedApps': h.blockedApps,
                'completedToday': completedTodayHabitIds.contains(h.id),
              },
            )
            .toList(),
        'tasks': tasks
            .where(
              (t) =>
                  !t.isCompleted &&
                  (t.reminderMinutes != null || t.enforceBlocking),
            )
            .map(
              (t) => {
                'id': t.id,
                'title': t.title,
                'dueDateMs': t.dueDate?.dateOnly.millisecondsSinceEpoch,
                'reminderMinutes': t.reminderMinutes,
                'nagEnabled': t.nagEnabled,
                'nagIntervalMins': t.nagIntervalMins,
                'enforceBlocking': t.enforceBlocking,
                'blockedApps': t.blockedApps,
                'isCompleted': t.isCompleted,
              },
            )
            .toList(),
      };

      await MethodChannelService.instance.updateProductivitySchedules(payload);
    } catch (e) {
      debugPrint("ProductivitySyncService.syncToNative() failed: $e");
    }
  }
}
