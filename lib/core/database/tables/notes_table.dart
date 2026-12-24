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
import 'package:mindful/core/database/converters/note_checklist_converter.dart';
import 'package:mindful/core/enums/note_type.dart';

@DataClassName("NoteItem")
class NotesTable extends Table {
  /// Unique ID for each note or list
  IntColumn get id => integer().autoIncrement()();

  /// Title of the note or list
  TextColumn get title => text().withDefault(const Constant(""))();

  /// Plain-text body for text notes
  TextColumn get content => text().withDefault(const Constant(""))();

  /// Kind of note [NoteType] (default: text = 0)
  IntColumn get type => intEnum<NoteType>().withDefault(const Constant(0))();

  /// Interactive checklist items stored as JSON
  TextColumn get checklistItems => text()
      .map(const NoteChecklistConverter())
      .withDefault(const Constant("[]"))();

  /// Whether the note is pinned to the top
  BoolColumn get isPinned => boolean().withDefault(const Constant(false))();

  /// Timestamp when the note was created
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();

  /// Timestamp when the note was last updated
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();
}
