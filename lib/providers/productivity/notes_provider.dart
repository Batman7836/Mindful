/*
 *
 *  * Copyright (c) 2024 Mindful (https://github.com/akaMrNagar/Mindful)
 *  * Author : Pawan Nagar (https://github.com/akaMrNagar)
 *  *
 *  * This source code is licensed under the GPL-2.0 license license found in the
 *  * LICENSE file in the root directory of this source tree.
 *
 */

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mindful/core/database/app_database.dart';
import 'package:mindful/core/database/daos/productivity_dao.dart';
import 'package:mindful/core/enums/note_type.dart';
import 'package:mindful/core/services/drift_db_service.dart';
import 'package:mindful/models/note_checklist_item.dart';

@immutable
class NotesState {
  final List<NoteItem> notes;
  final NoteType? typeFilter;
  final bool isLoading;

  const NotesState({
    this.notes = const [],
    this.typeFilter,
    this.isLoading = true,
  });

  List<NoteItem> get _filtered => typeFilter == null
      ? notes
      : notes.where((n) => n.type == typeFilter).toList(growable: false);

  List<NoteItem> get pinnedNotes =>
      _filtered.where((n) => n.isPinned).toList(growable: false);

  List<NoteItem> get otherNotes =>
      _filtered.where((n) => !n.isPinned).toList(growable: false);

  NotesState copyWith({
    List<NoteItem>? notes,
    NoteType? Function()? typeFilter,
    bool? isLoading,
  }) {
    return NotesState(
      notes: notes ?? this.notes,
      typeFilter: typeFilter != null ? typeFilter() : this.typeFilter,
      isLoading: isLoading ?? this.isLoading,
    );
  }
}

final notesProvider = StateNotifierProvider<NotesNotifier, NotesState>(
  (ref) => NotesNotifier(),
);

class NotesNotifier extends StateNotifier<NotesState> {
  late final ProductivityDao _dao;

  NotesNotifier() : super(const NotesState()) {
    _dao = DriftDbService.instance.driftDb.productivityDao;
    refresh();
  }

  Future<void> refresh() async {
    final notes = await _dao.fetchNotes();
    if (!mounted) return;
    state = state.copyWith(notes: notes, isLoading: false);
  }

  void setTypeFilter(NoteType? type) {
    state = state.copyWith(typeFilter: () => type);
  }

  Future<NoteItem> createNote({
    required String title,
    String content = "",
    NoteType type = NoteType.text,
    List<NoteChecklistItem> checklistItems = const [],
    bool isPinned = false,
  }) async {
    final created = await _dao.insertNote(
      title: title.trim(),
      content: content.trim(),
      type: type,
      checklistItems: checklistItems,
      isPinned: isPinned,
    );
    await refresh();
    return created;
  }

  Future<void> updateNote(NoteItem note) async {
    await _dao.updateNote(
      note.copyWith(
        title: note.title.trim(),
        content: note.content.trim(),
      ),
    );
    await refresh();
  }

  Future<void> togglePinned(int id, bool isPinned) async {
    await _dao.toggleNotePinned(id, isPinned);
    await refresh();
  }

  Future<void> toggleChecklistItem(NoteItem note, String itemId) async {
    final updatedItems = note.checklistItems
        .map(
          (item) => item.id == itemId
              ? item.copyWith(isCompleted: !item.isCompleted)
              : item,
        )
        .toList();
    await _dao.updateNote(note.copyWith(checklistItems: updatedItems));
    await refresh();
  }

  Future<void> deleteNote(int id) async {
    await _dao.deleteNote(id);
    await refresh();
  }
}
