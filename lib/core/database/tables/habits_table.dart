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

@DataClassName("Habit")
class HabitsTable extends Table {
  /// Unique ID for each habit
  IntColumn get id => integer().autoIncrement()();

  /// Title of the habit
  TextColumn get title => text()();

  /// Optional description or cue for the habit
  TextColumn get description => text().withDefault(const Constant(""))();

  /// Index into the curated habit icon palette
  IntColumn get iconIndex => integer().withDefault(const Constant(0))();

  /// Whether this habit is archived
  BoolColumn get isArchived => boolean().withDefault(const Constant(false))();

  /// Timestamp when the habit was created
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();

  /// Timestamp when the habit was last updated
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();
}
