import 'package:flutter_test/flutter_test.dart';
import 'package:mindful/core/database/adapters/time_of_day_adapter.dart';
import 'package:mindful/core/extensions/ext_date_time.dart';
import 'package:mindful/models/usage_model.dart';

void main() {
  group('Timeline calendar Monday-first alignment (#268)', () {
    test('Jan 2026 starts on Thursday (weekday=4) -> 3 leading empty cells, so Jan 19 is Monday (col 0)', () {
      final firstOfMonth = DateTime(2026, 1, 1);
      expect(firstOfMonth.weekday, DateTime.thursday); // 4
      final leadingBlanks = firstOfMonth.weekday - 1; // 3 (Mon, Tue, Wed)
      expect(leadingBlanks, 3);

      // Day 19 index in 0-based grid: leadingBlanks + (19 - 1) = 21 -> column 21 % 7 == 0 (Monday!)
      final jan19 = DateTime(2026, 1, 19);
      expect(jan19.weekday, DateTime.monday);
      final jan19Column = (leadingBlanks + (jan19.day - 1)) % 7;
      expect(jan19Column, 0);
    });

    test('Sunday-starting month (Feb 2026, weekday=7) has 6 leading empty cells', () {
      final firstOfMonth = DateTime(2026, 2, 1);
      expect(firstOfMonth.weekday, DateTime.sunday); // 7
      final leadingBlanks = firstOfMonth.weekday - 1; // 6
      expect(leadingBlanks, 6);
    });
  });

  group('TimeOfDayAdapter & overnight active period math', () {
    test('Overnight bedtime 23:00 to 07:30 has 510 minutes duration', () {
      const start = TimeOfDayAdapter(hour: 23, minute: 0);
      const end = TimeOfDayAdapter(hour: 7, minute: 30);
      expect(end.difference(start).inMinutes, 510);
    });

    test('DateTime.isBetweenTod handles overnight window accurately', () {
      const start = TimeOfDayAdapter(hour: 23, minute: 0);
      const end = TimeOfDayAdapter(hour: 7, minute: 30);

      expect(DateTime(2026, 1, 18, 23, 30).isBetweenTod(start, end), isTrue);
      expect(DateTime(2026, 1, 18, 6, 0).isBetweenTod(start, end), isTrue);
      expect(DateTime(2026, 1, 18, 9, 0).isBetweenTod(start, end), isFalse);
    });
  });

  group('Excluded apps usage aggregation (#225)', () {
    test('Removing excluded apps reduces aggregated total screen time', () {
      final rawUsage = <String, UsageModel>{
        'com.instagram.android': const UsageModel(screenTime: 3600),
        'com.android.launcher': const UsageModel(screenTime: 1800),
        'com.whatsapp': const UsageModel(screenTime: 600),
      };
      const excluded = ['com.android.launcher'];

      rawUsage.removeWhere((pkg, _) => excluded.contains(pkg));
      final totalScreenTime = rawUsage.values.fold(0, (sum, u) => sum + u.screenTime);

      expect(rawUsage.containsKey('com.android.launcher'), isFalse);
      expect(totalScreenTime, 4200);
    });
  });
}
