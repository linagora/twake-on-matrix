import 'dart:async';
import 'dart:convert';

import 'package:matrix/matrix.dart';

const String _markedUnreadType = 'm.marked_unread';
const String _tagType = 'm.tag';

String suppressRoomMentionRuleId(String roomId) =>
    'app.twake.chat.suppress_room_mention.$roomId';

List<Object?> suppressRoomMentionActions(PushRuleState state) =>
    state == PushRuleState.notify
    ? const [
        'notify',
        {'set_tweak': 'sound', 'value': 'default'},
      ]
    : const [];

extension SyncedPushRules on Client {
  BasicEvent? get syncedPushRules {
    final rules = accountData[EventTypes.PushRules];
    if (rules == null) return null;
    final echo = RoomLocalEcho._pushRuleEchoes[rules];
    return echo == null ? rules : echo.copiedFrom;
  }
}

/// Shows a change before the server sends it back, as `Room.markUnread` does.
extension RoomLocalEcho on Room {
  static final _pushRuleEchoes = Expando<({BasicEvent? copiedFrom})>();

  Future<void> echoFavourite(bool favourite) {
    final tags = Map<String, Object?>.from(
      roomAccountData[_tagType]?.content.tryGetMap<String, Object?>('tags') ??
          const {},
    );
    if (favourite) {
      tags[TagType.favourite] = <String, Object?>{};
    } else {
      tags.remove(TagType.favourite);
    }
    return _echo(
      JoinedRoomUpdate(
        accountData: [
          BasicEvent(type: _tagType, content: {'tags': tags}),
        ],
      ),
    );
  }

  Future<void> echoMarkedUnread(bool unread) => _echo(
    JoinedRoomUpdate(
      accountData: [
        BasicEvent(type: _markedUnreadType, content: {'unread': unread}),
      ],
    ),
  );

  Future<void> echoNotificationCounts({
    required int notificationCount,
    required int highlightCount,
  }) => _echo(
    JoinedRoomUpdate(
      unreadNotifications: UnreadNotificationCounts(
        notificationCount: notificationCount,
        highlightCount: highlightCount,
      ),
    ),
  );

  Future<void> echoPushRuleState(PushRuleState state) async {
    final copiedFrom = client.syncedPushRules;
    final rules =
        jsonDecode(
              jsonEncode(
                client.accountData[EventTypes.PushRules]?.content ?? const {},
              ),
            )
            as Map<String, dynamic>;
    final global = (rules['global'] as Map<String, dynamic>?) ?? {};
    bool isThisRoom(Object? rule) => rule is Map && rule['rule_id'] == id;
    final override = List<Object?>.from(global['override'] as List? ?? [])
      ..removeWhere(isThisRoom);
    final room = List<Object?>.from(global['room'] as List? ?? [])
      ..removeWhere(isThisRoom);
    final rule = {
      'rule_id': id,
      'actions': <Object?>[],
      'default': false,
      'enabled': true,
    };
    switch (state) {
      case PushRuleState.notify:
        break;
      case PushRuleState.mentionsOnly:
        room.add(rule);
      case PushRuleState.dontNotify:
        override.add({
          ...rule,
          'conditions': [_roomCondition.toJson()],
        });
    }
    rules['global'] = global
      ..['override'] = override
      ..['room'] = room;
    final echo = BasicEvent(type: EventTypes.PushRules, content: rules);
    _pushRuleEchoes[echo] = (copiedFrom: copiedFrom);
    await client.database.transaction(
      () => client.handleSync(SyncUpdate(nextBatch: '', accountData: [echo])),
    );
  }

  Future<void> sendMarkedUnread(bool unread) => client.setAccountDataPerRoom(
    client.userID!,
    id,
    _markedUnreadType,
    {'unread': unread},
  );

  Future<void> sendPushRuleState(
    PushRuleState state, {
    required PushRuleState from,
  }) async {
    if (state == from) return sendSuppressRoomMentionActions(state);
    switch (state) {
      case PushRuleState.notify:
        break;
      case PushRuleState.mentionsOnly:
        await client.setPushRule(PushRuleKind.room, id, []);
      case PushRuleState.dontNotify:
        await client.setPushRule(
          PushRuleKind.override,
          id,
          [],
          conditions: [_roomCondition],
        );
    }
    // Written before the old rule goes, so a refused write changes nothing.
    if (from == PushRuleState.dontNotify) {
      await _deletePushRule(PushRuleKind.override);
    }
    if (from == PushRuleState.mentionsOnly) {
      await _deletePushRule(PushRuleKind.room);
    }
    await sendSuppressRoomMentionActions(state);
  }

  Future<void> changePushRuleState(PushRuleState state) async {
    await setPushRuleState(state);
    await sendSuppressRoomMentionActions(state);
  }

  Future<void> sendSuppressRoomMentionActions(PushRuleState state) async {
    final ruleId = suppressRoomMentionRuleId(id);
    final exists =
        client.globalPushRules?.override?.any(
          (rule) => rule.ruleId == ruleId,
        ) ??
        false;
    if (!exists) return;
    await client.setPushRuleActions(
      PushRuleKind.override,
      ruleId,
      suppressRoomMentionActions(state),
    );
  }

  // A retry after a half-done change finds the rule already deleted.
  Future<void> _deletePushRule(PushRuleKind kind) async {
    try {
      await client.deletePushRule(kind, id);
    } on MatrixException catch (e) {
      if (e.error != MatrixError.M_NOT_FOUND) rethrow;
    }
  }

  PushCondition get _roomCondition => PushCondition(
    kind: PushRuleConditions.eventMatch.name,
    key: 'room_id',
    pattern: id,
  );

  /// Starts [send] and completes once the SDK shows its message in the
  /// timeline, or once [send] ends. The send itself goes on in [done]: offline,
  /// it waits for the server, and the next message must not wait with it.
  Future<({Future<T> done})> startSend<T>(Future<T> Function() send) async {
    final Completer<void> shown = Completer<void>();
    final StreamSubscription<Event> echoes = client.onTimelineEvent.stream
        .where(
          (event) =>
              event.roomId == id &&
              event.senderId == client.userID &&
              event.status.isSending,
        )
        .listen((_) {
          if (!shown.isCompleted) shown.complete();
        });
    try {
      final Future<T> done = send();
      await Future.any([shown.future, done.then((_) {}, onError: (_) {})]);
      return (done: done);
    } finally {
      await echoes.cancel();
    }
  }

  // A joined-room update would turn an invite into a joined room.
  Future<void> _echo(JoinedRoomUpdate update) async {
    if (membership != Membership.join) return;
    await client.database.transaction(
      () => client.handleSync(
        SyncUpdate(
          nextBatch: '',
          rooms: RoomsUpdate(join: {id: update}),
        ),
      ),
    );
  }
}
