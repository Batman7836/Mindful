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
import 'package:mindful/core/database/tables/habits_table.dart';

@DataClassName("HabitLog")
class HabitLogsTable extends Table {
  /// Composite primary key ensuring at most one log per habit per calendar day
  @override
  Set<Column> get primaryKey => {habitId, date};

  /// Foreign key referencing [HabitsTable.id]
  IntColumn get habitId => integer().references(HabitsTable, #id)();

  /// Date-only calendar day (normalized via [DateTime.dateOnly])
  DateTimeColumn get date => dateTime()();

  /// Timestamp when the habit was checked off
  DateTimeColumn get completedAt =>
      dateTime().withDefault(currentDateAndTime)();
}
