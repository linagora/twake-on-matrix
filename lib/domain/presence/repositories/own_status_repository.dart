import 'package:twake_chat/domain/presence/entities/own_status.dart';
import 'package:twake_chat/domain/presence/entities/status_preset.dart';

abstract interface class OwnStatusRepository {
  Stream<void> watchChanges();

  Stream<bool> watchDoNotDisturb();

  bool get isDoNotDisturbOn;

  Future<String?> readStatusMessage();

  Future<StatusPreset> readPreset();

  Future<void> savePreset(StatusPreset preset);

  Future<void> setDoNotDisturb(bool isOn);

  Future<OwnStatusPublishResult> publish(OwnStatus status);
}
