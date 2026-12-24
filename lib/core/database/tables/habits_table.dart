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
import 'package:mindful/core/database/converters/bool_list_converter.dart';
import 'package:mindful/core/database/converters/string_list_converter.dart';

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

  /// Optional daily reminder time as minutes from midnight (0..1439)
  IntColumn get reminderMinutes => integer().nullable()();

  /// Days of week (Mon..Sun, 7 booleans) when the reminder & enforcement apply
  TextColumn get reminderDays => text()
      .map(const BoolListConverter())
      .withDefault(const Constant("[true,true,true,true,true,true,true]"))();

  /// Whether to keep nudging / showing persistent reminder until checked off
  BoolColumn get nagEnabled => boolean().withDefault(const Constant(false))();

  /// Re-notification interval in minutes when [nagEnabled] is true
  IntColumn get nagIntervalMins => integer().withDefault(const Constant(15))();

  /// Whether to block [blockedApps] once due until checked off today
  BoolColumn get enforceBlocking =>
      boolean().withDefault(const Constant(false))();

  /// Package names locked when [enforceBlocking] is active for this habit
  TextColumn get blockedApps => text()
      .map(const StringListConverter())
      .withDefault(const Constant("[]"))();

  /// Timestamp when the habit was created
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();

  /// Timestamp when the habit was last updated
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();
}
