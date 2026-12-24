/*
 *
 *  * Copyright (c) 2024 Mindful (https://github.com/akaMrNagar/Mindful)
 *  * Author : Pawan Nagar (https://github.com/akaMrNagar)
 *  *
 *  * This source code is licensed under the GPL-2.0 license license found in the
 *  * LICENSE file in the root directory of this source tree.
 *
 */

import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:mindful/models/note_checklist_item.dart';

class NoteChecklistConverter
    extends TypeConverter<List<NoteChecklistItem>, String> {
  const NoteChecklistConverter();

  @override
  List<NoteChecklistItem> fromSql(String fromDb) {
    if (fromDb.isEmpty) return [];
    final List<dynamic> jsonList = json.decode(fromDb) as List<dynamic>;
    return jsonList
        .whereType<Map<String, dynamic>>()
        .map(NoteChecklistItem.fromMap)
        .toList();
  }

  @override
  String toSql(List<NoteChecklistItem> value) =>
      jsonEncode(value.map((e) => e.toMap()).toList());
}
