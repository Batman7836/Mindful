import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mindful/core/database/app_database.dart';
import 'package:mindful/core/database/daos/unique_records_dao.dart';
import 'package:mindful/core/services/drift_db_service.dart';
import 'package:mindful/core/services/method_channel_service.dart';
import 'package:mindful/models/advanced_config_model.dart';

final advancedConfigProvider =
    StateNotifierProvider<AdvancedConfigNotifier, AdvancedConfigModel>(
  (ref) => AdvancedConfigNotifier(),
);

class AdvancedConfigNotifier extends StateNotifier<AdvancedConfigModel> {
  UniqueRecordsDao? _dao;

  AdvancedConfigNotifier() : super(const AdvancedConfigModel()) {
    _init();
  }

  Future<void> _init() async {
    _dao = DriftDbService.instance.driftDb.uniqueRecordsDao;
    final rec = await _dao!.loadAdvancedConfigRecord();
    state = AdvancedConfigModel.fromJsonString(rec.payloadJson);
    await MethodChannelService.instance.syncAdvancedConfig(state.toJsonString());
  }

  Future<void> updateConfig(
    AdvancedConfigModel Function(AdvancedConfigModel current) updater,
  ) async {
    final updated = updater(state);
    state = updated;
    final json = updated.toJsonString();
    await _dao?.saveAdvancedConfigRecord(
      AdvancedConfigRecord(
        id: 0,
        payloadJson: json,
        updatedAt: DateTime.now(),
      ),
    );
    await MethodChannelService.instance.syncAdvancedConfig(json);
  }
}
