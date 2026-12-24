/*
 *
 *  * Copyright (c) 2024 Mindful (https://github.com/akaMrNagar/Mindful)
 *  * Author : Pawan Nagar (https://github.com/akaMrNagar)
 *  *
 *  * This source code is licensed under the GPL-2.0 license license found in the
 *  * LICENSE file in the root directory of this source tree.
 *
 */

import 'package:drift/drift.dart';
import 'package:mindful/core/database/converters/string_list_converter.dart';
import 'package:mindful/core/enums/task_priority.dart';

@DataClassName("TaskItem")
class TasksTable extends Table {
  /// Unique ID for each task
  IntColumn get id => integer().autoIncrement()();

  /// Title of the task
  TextColumn get title => text()();

  /// Optional notes or details for the task
  TextColumn get description => text().withDefault(const Constant(""))();

  /// Whether the task has been completed
  BoolColumn get isCompleted => boolean().withDefault(const Constant(false))();

  /// Priority level of the task [TaskPriority] (default: medium = 1)
  IntColumn get priority =>
      intEnum<TaskPriority>().withDefault(const Constant(1))();

  /// Optional due date for the task
  DateTimeColumn get dueDate => dateTime().nullable()();

  /// Optional reminder time as minutes from midnight (0..1439)
  IntColumn get reminderMinutes => integer().nullable()();

  /// Whether to keep nudging / showing persistent reminder until completed
  BoolColumn get nagEnabled => boolean().withDefault(const Constant(false))();

  /// Re-notification interval in minutes when [nagEnabled] is true
  IntColumn get nagIntervalMins => integer().withDefault(const Constant(15))();

  /// Whether to block [blockedApps] once due until the task is completed
  BoolColumn get enforceBlocking =>
      boolean().withDefault(const Constant(false))();

  /// Package names locked when [enforceBlocking] is active for this task
  TextColumn get blockedApps => text()
      .map(const StringListConverter())
      .withDefault(const Constant("[]"))();

  /// Timestamp when the task was marked completed
  DateTimeColumn get completedAt => dateTime().nullable()();

  /// Timestamp when the task was created
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();

  /// Timestamp when the task was last updated
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();
}
