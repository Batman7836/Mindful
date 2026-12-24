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
import 'package:mindful/core/database/app_database.dart';
import 'package:mindful/core/database/tables/habit_logs_table.dart';
import 'package:mindful/core/database/tables/habits_table.dart';
import 'package:mindful/core/database/tables/notes_table.dart';
import 'package:mindful/core/database/tables/tasks_table.dart';
import 'package:mindful/core/enums/note_type.dart';
import 'package:mindful/core/enums/task_priority.dart';
import 'package:mindful/core/extensions/ext_date_time.dart';
import 'package:mindful/models/note_checklist_item.dart';

part 'productivity_dao.g.dart';

@DriftAccessor(
  tables: [
    HabitsTable,
    HabitLogsTable,
    TasksTable,
    NotesTable,
  ],
)
class ProductivityDao extends DatabaseAccessor<AppDatabase>
    with _$ProductivityDaoMixin {
  ProductivityDao(super.db);

  // ==================================================================================================================
  // ===================================== HABITS =====================================================================
  // ==================================================================================================================

  /// Loads habits optionally filtered by [isArchived], ordered newest first.
  Future<List<Habit>> fetchHabits({bool? isArchived}) {
    final query = select(habitsTable);
    if (isArchived != null) {
      query.where((t) => t.isArchived.equals(isArchived));
    }
    query.orderBy([
      (t) => OrderingTerm.asc(t.isArchived),
      (t) => OrderingTerm.desc(t.createdAt),
    ]);
    return query.get();
  }

  /// Inserts a new [Habit] and returns the created record.
  Future<Habit> insertHabit({
    required String title,
    String description = "",
    int iconIndex = 0,
    int? reminderMinutes,
    List<bool> reminderDays = const [true, true, true, true, true, true, true],
    bool nagEnabled = false,
    int nagIntervalMins = 15,
    bool enforceBlocking = false,
    List<String> blockedApps = const [],
  }) {
    final now = DateTime.now();
    return into(habitsTable).insertReturning(
      HabitsTableCompanion.insert(
        title: title,
        description: Value(description),
        iconIndex: Value(iconIndex),
        isArchived: const Value(false),
        reminderMinutes: Value(reminderMinutes),
        reminderDays: Value(reminderDays),
        nagEnabled: Value(nagEnabled),
        nagIntervalMins: Value(nagIntervalMins),
        enforceBlocking: Value(enforceBlocking),
        blockedApps: Value(blockedApps),
        createdAt: Value(now),
        updatedAt: Value(now),
      ),
    );
  }

  /// Updates an existing [Habit] by ID.
  Future<void> updateHabit(Habit habit) async {
    await (update(habitsTable)..where((t) => t.id.equals(habit.id))).write(
      HabitsTableCompanion(
        title: Value(habit.title),
        description: Value(habit.description),
        iconIndex: Value(habit.iconIndex),
        isArchived: Value(habit.isArchived),
        reminderMinutes: Value(habit.reminderMinutes),
        reminderDays: Value(habit.reminderDays),
        nagEnabled: Value(habit.nagEnabled),
        nagIntervalMins: Value(habit.nagIntervalMins),
        enforceBlocking: Value(habit.enforceBlocking),
        blockedApps: Value(habit.blockedApps),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  /// Archives or unarchives a [Habit] by ID.
  Future<void> setHabitArchived(int id, bool isArchived) async {
    await (update(habitsTable)..where((t) => t.id.equals(id))).write(
      HabitsTableCompanion(
        isArchived: Value(isArchived),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  /// Deletes a [Habit] and all of its associated [HabitLog] entries atomically.
  Future<void> deleteHabit(int id) async {
    await transaction(() async {
      await (delete(habitLogsTable)..where((t) => t.habitId.equals(id))).go();
      await (delete(habitsTable)..where((t) => t.id.equals(id))).go();
    });
  }

  /// Loads all [HabitLog] records ordered by date descending.
  Future<List<HabitLog>> fetchAllHabitLogs() => (select(habitLogsTable)
        ..orderBy([(t) => OrderingTerm.desc(t.date)]))
      .get();

  /// Loads all [HabitLog] records for a specific [habitId].
  Future<List<HabitLog>> fetchHabitLogsForHabit(int habitId) =>
      (select(habitLogsTable)
            ..where((t) => t.habitId.equals(habitId))
            ..orderBy([(t) => OrderingTerm.desc(t.date)]))
          .get();

  /// Toggles daily completion for [habitId] on [date] (normalized to calendar day).
  /// Returns `true` if now completed, or `false` if unchecked.
  Future<bool> toggleHabitCompletion({
    required int habitId,
    required DateTime date,
  }) async {
    final normalizedDate = date.dateOnly;
    final existing = await (select(habitLogsTable)
          ..where(
            (t) => t.habitId.equals(habitId) & t.date.equals(normalizedDate),
          ))
        .getSingleOrNull();

    if (existing != null) {
      await (delete(habitLogsTable)
            ..where(
              (t) => t.habitId.equals(habitId) & t.date.equals(normalizedDate),
            ))
          .go();
      return false;
    } else {
      await into(habitLogsTable).insert(
        HabitLogsTableCompanion.insert(
          habitId: habitId,
          date: normalizedDate,
          completedAt: Value(DateTime.now()),
        ),
        mode: InsertMode.insertOrReplace,
      );
      return true;
    }
  }

  // ==================================================================================================================
  // ===================================== TASKS ======================================================================
  // ==================================================================================================================

  /// Loads all [TaskItem] records: pending first, highest priority first,
  /// earliest due date first (null due dates last), then newest created.
  Future<List<TaskItem>> fetchTasks() => (select(tasksTable)
        ..orderBy([
          (t) => OrderingTerm.asc(t.isCompleted),
          (t) => OrderingTerm.desc(t.priority),
          (t) => OrderingTerm.asc(t.dueDate.isNull()),
          (t) => OrderingTerm.asc(t.dueDate),
          (t) => OrderingTerm.desc(t.createdAt),
        ]))
      .get();

  /// Inserts a new [TaskItem] and returns the created record.
  Future<TaskItem> insertTask({
    required String title,
    String description = "",
    TaskPriority priority = TaskPriority.medium,
    DateTime? dueDate,
    int? reminderMinutes,
    bool nagEnabled = false,
    int nagIntervalMins = 15,
    bool enforceBlocking = false,
    List<String> blockedApps = const [],
  }) {
    final now = DateTime.now();
    return into(tasksTable).insertReturning(
      TasksTableCompanion.insert(
        title: title,
        description: Value(description),
        isCompleted: const Value(false),
        priority: Value(priority),
        dueDate: Value(dueDate?.dateOnly),
        reminderMinutes: Value(reminderMinutes),
        nagEnabled: Value(nagEnabled),
        nagIntervalMins: Value(nagIntervalMins),
        enforceBlocking: Value(enforceBlocking),
        blockedApps: Value(blockedApps),
        completedAt: const Value(null),
        createdAt: Value(now),
        updatedAt: Value(now),
      ),
    );
  }

  /// Updates an existing [TaskItem] by ID.
  Future<void> updateTask(TaskItem task) async {
    await (update(tasksTable)..where((t) => t.id.equals(task.id))).write(
      TasksTableCompanion(
        title: Value(task.title),
        description: Value(task.description),
        isCompleted: Value(task.isCompleted),
        priority: Value(task.priority),
        dueDate: Value(task.dueDate?.dateOnly),
        reminderMinutes: Value(task.reminderMinutes),
        nagEnabled: Value(task.nagEnabled),
        nagIntervalMins: Value(task.nagIntervalMins),
        enforceBlocking: Value(task.enforceBlocking),
        blockedApps: Value(task.blockedApps),
        completedAt: Value(task.completedAt),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  /// Marks a [TaskItem] as completed or pending.
  Future<void> toggleTaskCompletion(int id, bool isCompleted) async {
    final now = DateTime.now();
    await (update(tasksTable)..where((t) => t.id.equals(id))).write(
      TasksTableCompanion(
        isCompleted: Value(isCompleted),
        completedAt: Value(isCompleted ? now : null),
        updatedAt: Value(now),
      ),
    );
  }

  /// Deletes a [TaskItem] by ID.
  Future<void> deleteTask(int id) async {
    await (delete(tasksTable)..where((t) => t.id.equals(id))).go();
  }

  /// Deletes all completed [TaskItem] records.
  Future<void> clearCompletedTasks() async {
    await (delete(tasksTable)..where((t) => t.isCompleted.equals(true))).go();
  }

  // ==================================================================================================================
  // ===================================== NOTES & LISTS ==============================================================
  // ==================================================================================================================

  /// Loads all [NoteItem] records: pinned first, then most recently updated.
  Future<List<NoteItem>> fetchNotes() => (select(notesTable)
        ..orderBy([
          (t) => OrderingTerm.desc(t.isPinned),
          (t) => OrderingTerm.desc(t.updatedAt),
        ]))
      .get();

  /// Inserts a new [NoteItem] and returns the created record.
  Future<NoteItem> insertNote({
    required String title,
    String content = "",
    NoteType type = NoteType.text,
    List<NoteChecklistItem> checklistItems = const [],
    bool isPinned = false,
  }) {
    final now = DateTime.now();
    return into(notesTable).insertReturning(
      NotesTableCompanion.insert(
        title: Value(title),
        content: Value(content),
        type: Value(type),
        checklistItems: Value(checklistItems),
        isPinned: Value(isPinned),
        createdAt: Value(now),
        updatedAt: Value(now),
      ),
    );
  }

  /// Updates an existing [NoteItem] by ID.
  Future<void> updateNote(NoteItem note) async {
    await (update(notesTable)..where((t) => t.id.equals(note.id))).write(
      NotesTableCompanion(
        title: Value(note.title),
        content: Value(note.content),
        type: Value(note.type),
        checklistItems: Value(note.checklistItems),
        isPinned: Value(note.isPinned),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  /// Pins or unpins a [NoteItem] by ID.
  Future<void> toggleNotePinned(int id, bool isPinned) async {
    await (update(notesTable)..where((t) => t.id.equals(id))).write(
      NotesTableCompanion(
        isPinned: Value(isPinned),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  /// Deletes a [NoteItem] by ID.
  Future<void> deleteNote(int id) async {
    await (delete(notesTable)..where((t) => t.id.equals(id))).go();
  }
}
