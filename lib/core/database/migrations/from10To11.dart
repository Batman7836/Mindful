// ignore_for_file: file_names

import 'package:drift/drift.dart';
import 'package:mindful/core/database/schemas/schema_versions.dart';
import 'package:mindful/core/utils/db_utils.dart';

Future<void> from10To11(Migrator m, Schema11 schema) async => await runSafe(
      "Migration(10 to 11)",
      () async {
        /// Add reminder, nag, and app-blocking enforcement columns to [HabitsTable]
        await m.addColumn(
          schema.habitsTable,
          schema.habitsTable.reminderMinutes,
        );
        await m.addColumn(
          schema.habitsTable,
          schema.habitsTable.reminderDays,
        );
        await m.addColumn(
          schema.habitsTable,
          schema.habitsTable.nagEnabled,
        );
        await m.addColumn(
          schema.habitsTable,
          schema.habitsTable.nagIntervalMins,
        );
        await m.addColumn(
          schema.habitsTable,
          schema.habitsTable.enforceBlocking,
        );
        await m.addColumn(
          schema.habitsTable,
          schema.habitsTable.blockedApps,
        );

        /// Add reminder, nag, and app-blocking enforcement columns to [TasksTable]
        await m.addColumn(
          schema.tasksTable,
          schema.tasksTable.reminderMinutes,
        );
        await m.addColumn(
          schema.tasksTable,
          schema.tasksTable.nagEnabled,
        );
        await m.addColumn(
          schema.tasksTable,
          schema.tasksTable.nagIntervalMins,
        );
        await m.addColumn(
          schema.tasksTable,
          schema.tasksTable.enforceBlocking,
        );
        await m.addColumn(
          schema.tasksTable,
          schema.tasksTable.blockedApps,
        );
      },
    );
