import 'package:twake_chat/domain/presence/entities/own_status.dart';

abstract interface class OwnStatusDatasource {
  Stream<void> watchOwnStatusChanges();

  Stream<bool> watchDoNotDisturb();

  bool get isDoNotDisturbOn;

  Future<String?> readStatusMessage();

  Future<void> setDoNotDisturb(bool isOn);

  Future<OwnStatusPublishResult> publishStatus(OwnStatus status);
}
