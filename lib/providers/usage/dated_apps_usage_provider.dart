import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:mindful/core/services/drift_db_service.dart';
import 'package:mindful/core/utils/date_time_utils.dart';
import 'package:mindful/models/usage_model.dart';
import 'package:mindful/providers/shared_unique_data_provider.dart';
import 'package:mindful/providers/usage/todays_apps_usage_provider.dart';

/// A future provider that manages a map of Package and its usage for the selected day.
/// Filters out [excludedApps] for both today and historical dates (#225).
final appsUsageProvider =
    FutureProvider.family<Map<String, UsageModel>, DateTime>(
  (ref, selectedDay) async {
    final excludedApps = ref.watch(
      sharedUniqueDataProvider.select((v) => v.excludedApps),
    );
    if (selectedDay == dateToday) {
      return ref.watch(todaysAppsUsageProvider).value ?? {};
    }
    final datedUsage = await DriftDbService
        .instance.driftDb.dynamicRecordsDao
        .fetchDatedAppsUsage(selectedDay: selectedDay);
    datedUsage.removeWhere((pkg, _) => excludedApps.contains(pkg));
    return datedUsage;
  },
);
