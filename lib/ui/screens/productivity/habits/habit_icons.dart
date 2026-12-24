/*
 *
 *  * Copyright (c) 2024 Mindful (https://github.com/akaMrNagar/Mindful)
 *  * Author : Pawan Nagar (https://github.com/akaMrNagar)
 *  *
 *  * This source code is licensed under the GPL-2.0 license license found in the
 *  * LICENSE file in the root directory of this source tree.
 *
 */

import 'package:fluentui_system_icons/fluentui_system_icons.dart';
import 'package:material_ui/material_ui.dart';

/// Curated set of Fluent outline icons available for habits.
const List<IconData> kHabitIcons = [
  FluentIcons.drink_coffee_20_regular,
  FluentIcons.book_open_20_regular,
  FluentIcons.heart_pulse_20_regular,
  FluentIcons.drop_20_regular,
  FluentIcons.dumbbell_20_regular,
  FluentIcons.brain_circuit_20_regular,
  FluentIcons.weather_moon_20_regular,
  FluentIcons.music_note_2_20_regular,
  FluentIcons.leaf_two_20_regular,
  FluentIcons.code_20_regular,
  FluentIcons.pen_20_regular,
  FluentIcons.star_20_regular,
];

IconData habitIconAt(int index) {
  if (index < 0 || index >= kHabitIcons.length) return kHabitIcons.first;
  return kHabitIcons[index];
}
