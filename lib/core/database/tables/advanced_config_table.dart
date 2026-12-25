import 'package:drift/drift.dart';

@DataClassName("AdvancedConfigRecord")
class AdvancedConfigTable extends Table {
  /// Singleton record ID (always 0)
  IntColumn get id => integer().withDefault(const Constant(0))();

  @override
  Set<Column<Object>>? get primaryKey => {id};

  /// Modular JSON payload storing all Phase 5 advanced settings & rules
  /// without breaking existing schema tables or migrations.
  TextColumn get payloadJson => text().withDefault(const Constant("{}"))();

  /// Last modification timestamp
  DateTimeColumn get updatedAt =>
      dateTime().withDefault(Constant(DateTime(0)))();
}
