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

import 'package:flutter/foundation.dart';

@immutable
class NoteChecklistItem {
  /// Unique identifier for the checklist item within a note
  final String id;

  /// Display text of the checklist item
  final String text;

  /// Whether this checklist item has been checked off
  final bool isCompleted;

  const NoteChecklistItem({
    required this.id,
    required this.text,
    this.isCompleted = false,
  });

  NoteChecklistItem copyWith({
    String? id,
    String? text,
    bool? isCompleted,
  }) {
    return NoteChecklistItem(
      id: id ?? this.id,
      text: text ?? this.text,
      isCompleted: isCompleted ?? this.isCompleted,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'text': text,
      'isCompleted': isCompleted,
    };
  }

  factory NoteChecklistItem.fromMap(Map<String, dynamic> map) {
    return NoteChecklistItem(
      id: map['id']?.toString() ?? '',
      text: map['text']?.toString() ?? '',
      isCompleted: map['isCompleted'] == true,
    );
  }

  String toJson() => json.encode(toMap());

  factory NoteChecklistItem.fromJson(String source) =>
      NoteChecklistItem.fromMap(json.decode(source) as Map<String, dynamic>);

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is NoteChecklistItem &&
        other.id == id &&
        other.text == text &&
        other.isCompleted == isCompleted;
  }

  @override
  int get hashCode => Object.hash(id, text, isCompleted);

  @override
  String toString() =>
      'NoteChecklistItem(id: $id, text: $text, isCompleted: $isCompleted)';
}
