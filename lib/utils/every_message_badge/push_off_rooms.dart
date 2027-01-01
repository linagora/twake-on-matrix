import 'package:matrix/matrix.dart';
import 'package:twake_chat/utils/every_message_badge/room_push_rules.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/push_off_rule_extension.dart';

/// The rooms whose pushes are off on this account, and the other push rules.
/// Read again only when the rules were replaced.
class PushOffRooms {
  PushOffRooms(this._client);

  final Client _client;

  Map<String, Object?>? _content;
  Set<String> _ids = const {};
  PushRuleSet _otherRules = PushRuleSet();

  Set<String> get ids {
    _readRules();
    return _ids;
  }

  RoomPushRules? otherRulesOf(Room room) =>
      ids.contains(room.id) ? RoomPushRules(room, _otherRules) : null;

  void _readRules() {
    final content = _client.accountData[EventTypes.PushRules]?.content;
    if (identical(content, _content)) return;
    _content = content;
    final rules = _client.globalPushRules ?? PushRuleSet();
    _ids = rules.pushOffRoomIds;
    _otherRules = rules.withoutPushOff;
  }
}
