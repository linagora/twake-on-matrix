import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:matrix/matrix.dart' hide CallParticipant;
import 'package:twake_chat/data/datasource/call/matrix_rtc_datasource.dart';
import 'package:twake_chat/data/datasource_impl/call/call_membership_extender.dart';
import 'package:twake_chat/data/datasource_impl/call/call_people.dart';
import 'package:twake_chat/data/datasource_impl/call/call_ring_tracker.dart';
import 'package:twake_chat/data/datasource_impl/call/matrix_rtc_media_keys.dart';
import 'package:twake_chat/data/datasource_impl/call/outgoing_calls.dart';
import 'package:twake_chat/data/model/call/call_member_content.dart';
import 'package:twake_chat/domain/model/room/room_extension.dart';
import 'package:twake_chat/data/model/call/sfu_token_request.dart';
import 'package:twake_chat/domain/exception/call/call_exception.dart';
import 'package:twake_chat/domain/matrix_events/call_event_types.dart';
import 'package:twake_chat/domain/model/call/call_media_key.dart';
import 'package:twake_chat/domain/model/call/call_models.dart';
import 'package:twake_chat/domain/model/call/call_participant.dart';
import 'package:twake_chat/domain/model/call/call_person.dart';
import 'package:twake_chat/domain/model/call/call_ring.dart';

/// The own membership event of a call: its room and its state key.
typedef _Slot = ({String roomId, String stateKey});

/// An underride push rule for a call notification (MSC4075): the ring rings,
/// a call started without ringing notifies like a message.
class _CallPushRule {
  _CallPushRule(this.id, String type, String typeKey, String value)
    : conditions = [
        PushCondition(kind: 'event_match', key: 'type', pattern: type),
        PushCondition(
          kind: 'event_match',
          key: 'content.$typeKey',
          pattern: value,
        ),
      ],
      actions = [
        'notify',
        {'set_tweak': 'sound', 'value': value == 'ring' ? 'ring' : 'default'},
      ];

  final String id;
  final List<PushCondition> conditions;
  final List<Object?> actions;
}

final _callPushRules = [
  _CallPushRule(
    'app.twake.chat.call_ring',
    RtcNotificationContent.eventType,
    'notification_type',
    'ring',
  ),
  _CallPushRule(
    'app.twake.chat.call_ring_legacy',
    CallEventTypes.callNotify,
    'notify_type',
    'ring',
  ),
  _CallPushRule(
    'app.twake.chat.call_quiet',
    RtcNotificationContent.eventType,
    'notification_type',
    'notification',
  ),
  _CallPushRule(
    'app.twake.chat.call_quiet_legacy',
    CallEventTypes.callNotify,
    'notify_type',
    'notify',
  ),
];

/// MatrixRTC (MSC4143) session memberships with a LiveKit focus: one
/// `org.matrix.msc3401.call.member` state event per device (DECISION.md D14).
class MatrixRtcDatasourceImpl implements MatrixRtcDatasource {
  MatrixRtcDatasourceImpl(this._maybeClient);

  static const memberEventType = CallEventTypes.callMember;
  static const _delayedLeave = Duration(seconds: 8);
  static const _delayedLeaveRestart = Duration(seconds: 5);
  static final _unprefixedRoomVersion = RegExp(
    r'^org\.matrix\.msc(3757|3779)\b',
  );

  final Client? _maybeClient;
  String? _delayId;
  String? _joinedRoomId;
  Future<void> Function()? _resendMembership;
  Future<void>? _restarting;
  final _leaving = <String, Future<void>>{};
  var _session = 0;
  Timer? _restartTimer;
  CallMembershipExtender? _extender;
  final _trackers = <CallRingTracker>{};
  final _disposed = Completer<void>();
  final _outgoing = OutgoingCalls();
  StreamSubscription<SyncUpdate>? _answerWatch;

  Client get _client => _maybeClient ?? (throw const CallNoClientException());

  CallDevice get _device => CallDevice(
    userId: _client.userID ?? (throw const CallNoClientException()),
    deviceId: _client.deviceID ?? (throw const CallNoClientException()),
  );

  Room _room(CallRoom call) {
    final room = _client.getRoomById(call.id);
    if (room == null || room.membership != Membership.join) {
      throw const CallRoomNotFoundException();
    }
    return room;
  }

  @visibleForTesting
  static String stateKeyFor(CallDevice device, {required String? roomVersion}) {
    final stateKey = '${device.userId}_${device.deviceId}_m.call';
    final isUnprefixed =
        roomVersion != null && _unprefixedRoomVersion.hasMatch(roomVersion);
    return isUnprefixed ? stateKey : '_$stateKey';
  }

  _Slot _ownSlot(Room room) => (
    roomId: room.id,
    stateKey: stateKeyFor(_device, roomVersion: room.roomVersion),
  );

  @override
  Future<void> waitForRooms() async {
    await _maybeClient?.roomsLoading?.then((_) {}, onError: (_) {});
    try {
      await _maybeClient?.accountDataLoading;
    } catch (error) {
      throw CallAccountDataNotLoadedException(cause: error);
    }
  }

  @override
  CallRoomInfo getRoomInfo(CallRoom call) {
    final room = _room(call);
    return CallRoomInfo(
      isEncrypted: room.encrypted,
      isDirect: room.isDirectChat,
      canJoin: room.canChangeStateEvent(memberEventType),
      isVoiceRoom: room.isVoiceRoom,
    );
  }

  @override
  ({String? displayName, Uri? avatarUrl}) getMemberProfile(
    CallRoom call,
    CallParticipant participant,
  ) {
    final user = _maybeClient
        ?.getRoomById(call.id)
        ?.unsafeGetUserFromMemoryOrFallback(participant.userId);
    return (displayName: user?.calcDisplayname(), avatarUrl: user?.avatarUrl);
  }

  @override
  Future<SfuTokenRequest> createTokenRequest(CallRoom call) async {
    final client = _client;
    _room(call);
    final device = _device;
    try {
      final openIdToken = await client.requestOpenIdToken(device.userId, {});
      return SfuTokenRequest(
        room: call.id,
        openidToken: openIdToken.toJson(),
        deviceId: device.deviceId,
      );
    } on Exception catch (error) {
      throw CallTokenFailedException(cause: error);
    }
  }

  @override
  Future<void> endStaleOwnMembership(CallRoom call) async {
    final room = _room(call);
    try {
      await room.postLoad();
    } on Exception catch (error) {
      throw CallMembershipFailedException(cause: error);
    }
    final slot = _ownSlot(room);
    final content = room.getState(memberEventType, slot.stateKey)?.content;
    if (content == null) return;
    if (CallMemberContent.fromJson(content).deviceId == null) return;
    try {
      await _write(slot, {});
    } on Exception catch (error, stackTrace) {
      Logs().w('MatrixRtcDatasource: stale membership kept', error, stackTrace);
    }
  }

  @override
  Future<String> joinMembership(CallJoin join) async {
    final room = _room(join.room);
    if (!room.canChangeStateEvent(memberEventType)) {
      throw const CallNoPermissionException();
    }
    final slot = _ownSlot(room);
    final device = _device;
    _joinedRoomId = join.room.id;
    // A ring of an earlier call that left no line must not end this one.
    _outgoing.forget(join.room);
    // A leave already sent may land after this membership otherwise.
    await _leaving[join.room.id];
    await _scheduleDelayedLeave(slot);
    final String eventId;
    try {
      eventId = await _write(
        slot,
        CallMemberContent.forJoin(device, join).toJson(),
      );
    } on Exception catch (error) {
      _endSession().extended.ignore();
      throw CallMembershipFailedException(cause: error);
    }
    _resendMembership = () =>
        _write(slot, CallMemberContent.forJoin(device, join).toJson());
    _extender = CallMembershipExtender((content) => _write(slot, content))
      ..start(
        (expiry) => CallMemberContent.forJoin(device, join, expiry).toJson(),
        createdTs: _serverTimeOf(slot.roomId, eventId),
      );
    return eventId;
  }

  /// The others count the expiry from it, not from the clock of this device.
  Future<int> _serverTimeOf(String roomId, String eventId) async {
    try {
      final event = await _client.getOneRoomEvent(roomId, eventId);
      return event.originServerTs.millisecondsSinceEpoch;
    } on Exception catch (error, stackTrace) {
      Logs().w('MatrixRtcDatasource: no server time', error, stackTrace);
      return DateTime.now().millisecondsSinceEpoch;
    }
  }

  Future<String> _write(_Slot slot, Map<String, Object?> content) =>
      _client.setRoomStateWithKey(
        slot.roomId,
        memberEventType,
        slot.stateKey,
        content,
      );

  /// The homeserver ends the membership itself if this device vanishes
  /// (MSC4140); without delayed events the membership expires instead.
  Future<void> _scheduleDelayedLeave(_Slot slot) async {
    final session = _session;
    final String delayId;
    try {
      delayId = await _client.setRoomStateWithKeyWithDelay(
        slot.roomId,
        memberEventType,
        slot.stateKey,
        _delayedLeave.inMilliseconds,
        {},
      );
    } on Exception catch (error, stackTrace) {
      Logs().w('MatrixRtcDatasource: no delayed leave', error, stackTrace);
      return;
    }
    if (session != _session) {
      unawaited(_cancelDelayedLeave(delayId));
      return;
    }
    _delayId = delayId;
    _restartTimer?.cancel();
    _restartTimer = Timer.periodic(_delayedLeaveRestart, (_) {
      if (_restarting != null) return;
      _restarting = _restartDelayedLeave(
        slot,
      ).whenComplete(() => _restarting = null);
    });
  }

  Future<void> _cancelDelayedLeave(String delayId) async {
    try {
      await _client.manageDelayedEvent(delayId, DelayedEventAction.cancel);
    } on Exception catch (error, stackTrace) {
      Logs().w(
        'MatrixRtcDatasource: delayed leave not cancelled',
        error,
        stackTrace,
      );
    }
  }

  Future<void> _restartDelayedLeave(_Slot slot) async {
    final delayId = _delayId;
    if (delayId == null) return;
    final session = _session;
    try {
      await _client.manageDelayedEvent(delayId, DelayedEventAction.restart);
    } on MatrixException catch (error) {
      // Left meanwhile: the leave consumed the delayed event.
      if (error.error != MatrixError.M_NOT_FOUND || _delayId != delayId) return;
      // Paused too long: the homeserver ended the membership.
      await _scheduleDelayedLeave(slot);
      if (session != _session) return;
      await _resendMembership?.call().catchError((
        Object error,
        StackTrace stackTrace,
      ) {
        Logs().w('MatrixRtcDatasource: not sent again', error, stackTrace);
      });
    } on Exception catch (error, stackTrace) {
      Logs().w('MatrixRtcDatasource: restart failed', error, stackTrace);
    }
  }

  ({String? delayId, Future<void> extended}) _endSession() {
    _session++;
    _resendMembership = null;
    final extended = _extender?.stop() ?? Future<void>.value();
    _extender = null;
    _restartTimer?.cancel();
    _restartTimer = null;
    _joinedRoomId = null;
    final delayId = _delayId;
    _delayId = null;
    return (delayId: delayId, extended: extended);
  }

  @override
  Future<void> leaveMembership(CallRoom call) async {
    _outgoing.close(call, DateTime.now());
    final (:delayId, :extended) = _endSession();
    // A write still in flight would otherwise land after the leave.
    final restarting = _restarting;
    await extended;
    await restarting;
    // A call joined since in this room has the same state key.
    if (_joinedRoomId == call.id) {
      if (delayId != null) await _cancelDelayedLeave(delayId);
      return;
    }
    if (delayId != null) {
      try {
        await _sendingLeave(
          call,
          _client.manageDelayedEvent(delayId, DelayedEventAction.send),
        );
        return;
      } on Exception catch (error, stackTrace) {
        Logs().w('MatrixRtcDatasource: delayed leave', error, stackTrace);
      }
    }
    if (_joinedRoomId == call.id) return;
    final room = _room(call);
    try {
      await _sendingLeave(call, _write(_ownSlot(room), {}));
    } on Exception catch (error) {
      throw CallMembershipFailedException(cause: error);
    }
  }

  Future<T> _sendingLeave<T>(CallRoom call, Future<T> request) {
    final leaving = _leaving[call.id] = request.then<void>(
      (_) {},
      onError: (_) {},
    );
    leaving.whenComplete(() {
      if (_leaving[call.id] == leaving) _leaving.remove(call.id);
    }).ignore();
    return request;
  }

  @override
  bool hasOtherMembers(CallRoom call) =>
      CallPeople(_client, _room(call)).othersIn().isNotEmpty;

  @override
  Stream<List<CallPerson>> watchPeople(CallRoom call) {
    final client = _maybeClient;
    final room = client?.getRoomById(call.id);
    if (client == null || room == null) return const Stream.empty();
    return CallPeople(client, room).watch();
  }

  /// DECISION.md D21: the whole room rings, direct chats and groups alike.
  /// No room mention: `.m.rule.is_room_mention` would take the push of a
  /// caller allowed to mention the room, without the ring sound.
  @override
  Future<void> sendRing(
    CallJoin join, {
    required String membershipEventId,
  }) async {
    final sentAt = DateTime.now();
    final outgoing = _outgoing.start(
      join.room,
      isVideo: join.isVideo,
      startedAt: sentAt,
    );
    _answerWatch ??= _client.onSync.stream.listen((_) => _watchAnswers());
    late final String ringId;
    await _logged('ring not sent', () async {
      ringId = await _sendNotification(
        join,
        type: 'ring',
        membershipEventId: membershipEventId,
        sentAt: sentAt,
      );
    }, onError: () => _outgoing.dropRing(join.room, outgoing));
    // The caller hung up while the ring was being sent.
    await _publishLine(join.room, _outgoing.rang(outgoing, ringId));
  }

  @override
  Future<void> sendCallStarted(
    CallJoin join, {
    required String membershipEventId,
  }) => _logged(
    'call notification not sent',
    () => _sendNotification(
      join,
      type: 'notification',
      membershipEventId: membershipEventId,
      sentAt: DateTime.now(),
    ),
  );

  Future<String> _sendNotification(
    CallJoin join, {
    required String type,
    required String membershipEventId,
    required DateTime sentAt,
  }) => _send(join.room, RtcNotificationContent.eventType, {
    'slot_id': 'm.call#ROOM',
    'notification_type': type,
    'sender_ts': sentAt.millisecondsSinceEpoch,
    'lifetime': CallRingTracker.defaultLifetime.inMilliseconds,
    'm.mentions': <String, Object?>{},
    'm.relates_to': {'rel_type': 'm.reference', 'event_id': membershipEventId},
    'm.call.intent': join.isVideo ? 'video' : 'audio',
  });

  void _watchAnswers() {
    final now = DateTime.now();
    for (final room in _outgoing.rooms.toList()) {
      final members = _client.getRoomById(room.id)?.states[memberEventType];
      final answered = members?.values.any(
        (member) =>
            member.senderId != _client.userID &&
            CallRingTracker.isLiveMembership(member),
      );
      if (answered ?? false) _outgoing.answer(room, now);
    }
  }

  @override
  void closeCall(CallRoom call, {required DateTime endedAt}) =>
      _outgoing.close(call, endedAt);

  @override
  Future<void> sendCallLine(CallRoom call) async {
    await _publishLine(call, _outgoing.end(call));
  }

  Future<void> _publishLine(
    CallRoom call,
    Map<String, Object?>? content,
  ) async {
    if (content == null) return;
    await _logged(
      'call line not sent',
      () => _send(call, CallEventTypes.callLine, content),
    );
  }

  @override
  Stream<void> watchRingDeclined(CallRoom call) {
    final client = _maybeClient;
    if (client == null) return const Stream.empty();
    return client.onTimelineEvent.stream
        .where(
          (event) =>
              event.roomId == call.id &&
              event.senderId != client.userID &&
              CallRingTracker.isDecline(event) &&
              _isLiveRing(call, CallRingTracker.ringIdOf(event)),
        )
        .map((_) {});
  }

  bool _isLiveRing(CallRoom call, String? ringId) =>
      ringId != null && ringId == _outgoing.ringIdOf(call);

  Future<void> _logged(
    String what,
    Future<void> Function() action, {
    void Function()? onError,
  }) async {
    try {
      await action();
    } on Exception catch (error, stackTrace) {
      onError?.call();
      Logs().w('MatrixRtcDatasource: $what', error, stackTrace);
      rethrow;
    }
  }

  @override
  Future<void> declineRing(CallRing ring) async {
    await _send(
      ring.room,
      CallEventTypes.callDecline,
      declineContentOf(ring.eventId),
    );
    for (final tracker in _trackers) {
      tracker.dismiss(ring.eventId);
    }
  }

  /// The decline (MSC4310) of the ring [ringId].
  static Map<String, Object?> declineContentOf(String ringId) => {
    'm.relates_to': {'rel_type': 'm.reference', 'event_id': ringId},
  };

  /// In the clear, as `Room.sendEvent` would encrypt it: the push gateway and
  /// the other devices read a ring without the keys of the room.
  Future<String> _send(
    CallRoom call,
    String type,
    Map<String, Object?> content,
  ) async {
    final client = _client;
    try {
      return await client.sendMessage(
        _room(call).id,
        type,
        client.generateUniqueTransactionId(),
        content,
      );
    } on Exception catch (error) {
      throw CallMembershipFailedException(cause: error);
    }
  }

  /// One tracker per listener, alive as long as it listens.
  Stream<T> _watch<T>(Stream<T> Function(CallRingTracker tracker) of) async* {
    final client = _maybeClient;
    if (client == null) return;
    final tracker = CallRingTracker(client);
    _trackers.add(tracker);
    try {
      yield* of(tracker);
    } finally {
      _trackers.remove(tracker);
      tracker.dispose();
    }
  }

  /// Empty first: the tracker emits only on a change.
  @override
  Stream<List<CallRing>> watchRings() async* {
    yield const [];
    yield* _watch((tracker) => tracker.rings);
  }

  @override
  Stream<MissedCall> watchMissedCalls() =>
      _watch((tracker) => tracker.missedCalls);

  @override
  Future<void> ensureCallRingPushRules() =>
      _logged('push rules not set', () async {
        final client = _client;
        // Unknown before the first sync, however late: a rule of its owner
        // would be written over.
        await _untilPushRulesKnown(client);
        // Disposed before any sync.
        final rules = client.globalPushRules;
        if (rules == null) return;
        final underride = rules.underride ?? const [];
        for (final rule in _callPushRules) {
          // Only when absent: a rule that differs is left to its owner.
          if (underride.any((r) => r.ruleId == rule.id)) continue;
          await client.setPushRule(
            PushRuleKind.underride,
            rule.id,
            rule.actions,
            conditions: rule.conditions,
          );
        }
      });

  /// A disposed client sends no more syncs: its datasource ends the wait.
  Future<void> _untilPushRulesKnown(Client client) async {
    if (client.globalPushRules != null) return;
    final known = Completer<void>();
    final syncs = client.onSync.stream.listen((_) {
      if (client.globalPushRules != null && !known.isCompleted) {
        known.complete();
      }
    });
    await Future.any([known.future, _disposed.future]);
    unawaited(syncs.cancel());
  }

  @override
  Stream<void> watchRoomEncrypted(CallRoom call) async* {
    final client = _maybeClient;
    if (client == null) return;
    // Encrypted during the join, before this listened.
    var isEncrypted = _isEncryptedJoined(client, call);
    if (isEncrypted) yield null;
    // The state block of a limited sync never reaches onTimelineEvent. Watches
    // on once encrypted: the call of an encrypted room still ends with it.
    await for (final _ in client.onSync.stream) {
      if (!_isEncryptedJoined(client, call) || isEncrypted) continue;
      isEncrypted = true;
      yield null;
    }
  }

  /// Throws once this account left the room or was removed from it.
  static bool _isEncryptedJoined(Client client, CallRoom call) {
    final room = client.getRoomById(call.id);
    if (room == null || room.membership != Membership.join) {
      throw const CallRoomNotFoundException();
    }
    return room.encrypted;
  }

  @override
  Stream<CallMediaKey> watchMediaKeys(CallRoom call) {
    _room(call);
    return MatrixRtcMediaKeys(_client, call.id, memberEventType).run();
  }

  void dispose() {
    if (!_disposed.isCompleted) _disposed.complete();
    _endSession().extended.ignore();
    _answerWatch?.cancel().ignore();
    _trackers.toList().forEach((tracker) => tracker.dispose());
  }
}
