// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'productivity_dao.dart';

// ignore_for_file: type=lint
mixin _$ProductivityDaoMixin on DatabaseAccessor<AppDatabase> {
  $HabitsTableTable get habitsTable => attachedDatabase.habitsTable;
  $HabitLogsTableTable get habitLogsTable => attachedDatabase.habitLogsTable;
  $TasksTableTable get tasksTable => attachedDatabase.tasksTable;
  $NotesTableTable get notesTable => attachedDatabase.notesTable;
  ProductivityDaoManager get managers => ProductivityDaoManager(this);
}

class ProductivityDaoManager {
  final _$ProductivityDaoMixin _db;
  ProductivityDaoManager(this._db);
  $$HabitsTableTableTableManager get habitsTable =>
      $$HabitsTableTableTableManager(_db.attachedDatabase, _db.habitsTable);
  $$HabitLogsTableTableTableManager get habitLogsTable =>
      $$HabitLogsTableTableTableManager(
          _db.attachedDatabase, _db.habitLogsTable);
  $$TasksTableTableTableManager get tasksTable =>
      $$TasksTableTableTableManager(_db.attachedDatabase, _db.tasksTable);
  $$NotesTableTableTableManager get notesTable =>
      $$NotesTableTableTableManager(_db.attachedDatabase, _db.notesTable);
}
