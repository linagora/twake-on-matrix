import 'package:twake_chat/data/presence/datasources/own_status_datasource.dart';
import 'package:twake_chat/data/presence/datasources_impl/status_preset_store.dart';
import 'package:twake_chat/domain/presence/entities/own_status.dart';
import 'package:twake_chat/domain/presence/entities/status_preset.dart';
import 'package:twake_chat/domain/presence/repositories/own_status_repository.dart';

class OwnStatusRepositoryImpl implements OwnStatusRepository {
  const OwnStatusRepositoryImpl(this._datasource, this._presets, this._userId);

  final OwnStatusDatasource _datasource;
  final StatusPresetStore _presets;
  final String _userId;

  @override
  Stream<void> watchChanges() => _datasource.watchOwnStatusChanges();

  @override
  Stream<bool> watchDoNotDisturb() => _datasource.watchDoNotDisturb();

  @override
  bool get isDoNotDisturbOn => _datasource.isDoNotDisturbOn;

  @override
  Future<String?> readStatusMessage() => _datasource.readStatusMessage();

  @override
  Future<StatusPreset> readPreset() =>
      _presets.read(StatusPresetOwner(_userId));

  @override
  Future<void> savePreset(StatusPreset preset) =>
      _presets.save(StatusPresetOwner(_userId), preset);

  @override
  Future<void> setDoNotDisturb(bool isOn) => _datasource.setDoNotDisturb(isOn);

  @override
  Future<OwnStatusPublishResult> publish(OwnStatus status) =>
      _datasource.publishStatus(status);
}
