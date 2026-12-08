import 'package:matrix/matrix.dart';
import 'package:twake_chat/data/room_notifications/datasources/mobile_notifications_datasource.dart';
import 'package:twake_chat/domain/room_notifications/exceptions/mobile_notifications_exception.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/push_off_rule_extension.dart';

class MobileNotificationsDatasourceImpl
    implements MobileNotificationsDatasource {
  const MobileNotificationsDatasourceImpl(this._client);

  final Client? _client;

  @override
  Stream<bool> watchMobileNotifications(String roomId) async* {
    final client = _client;
    if (client == null) return;
    yield !client.hasEnabledPushOffRule(roomId);
    yield* client.onSync.stream
        .where(
          (sync) =>
              sync.accountData?.any(
                (event) => event.type == EventTypes.PushRules,
              ) ??
              false,
        )
        .map((_) => !client.hasEnabledPushOffRule(roomId));
  }

  @override
  Future<void> setMobileNotifications(
    String roomId, {
    required bool isEnabled,
  }) async {
    final client = _client;
    if (client == null) {
      throw const MobileNotificationsSaveFailedException(cause: 'No account');
    }
    try {
      isEnabled
          ? await _removePushOffRule(client, roomId)
          : await _addPushOffRule(client, roomId);
    } on Exception catch (e, s) {
      Logs().e(
        'MobileNotificationsDatasourceImpl::setMobileNotifications()',
        e,
        s,
      );
      throw MobileNotificationsSaveFailedException(cause: e);
    }
  }

  Future<void> _addPushOffRule(Client client, String roomId) async {
    final ruleId = pushOffRuleId(roomId);
    await client.setPushRule(
      PushRuleKind.override,
      ruleId,
      const [],
      conditions: [
        PushCondition(kind: 'event_match', key: 'room_id', pattern: roomId),
        PushCondition(kind: 'event_match', key: 'type', pattern: 'm.room.*'),
      ],
    );
    await client.setPushRuleEnabled(PushRuleKind.override, ruleId, true);
  }

  Future<void> _removePushOffRule(Client client, String roomId) async {
    try {
      await client.deletePushRule(PushRuleKind.override, pushOffRuleId(roomId));
    } on MatrixException catch (e) {
      if (e.error != MatrixError.M_NOT_FOUND) rethrow;
    }
  }
}
