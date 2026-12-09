import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/domain/matrix_events/call_event_types.dart';
import 'package:twake_chat/domain/model/call/call_person.dart';

/// The people in the call of [_room], this device left out.
class CallPeople {
  const CallPeople(this._client, this._room);

  final Client _client;
  final Room _room;

  static const _defaultExpiry = Duration(hours: 4);

  Iterable<StrippedStateEvent> othersIn() {
    final now = DateTime.now().millisecondsSinceEpoch;
    return (_room.states[CallEventTypes.callMember]?.values ?? const []).where(
      (member) =>
          !(member.senderId == _client.userID &&
              member.content['device_id'] == _client.deviceID) &&
          _isInCall(member, now),
    );
  }

  bool _isInCall(StrippedStateEvent member, int now) {
    final content = member.content;
    if (content.tryGet<String>('device_id') == null) return false;
    if ((content.tryGet<String>('application') ?? 'm.call') != 'm.call') {
      return false;
    }
    if (_hasLeftTheRoom(member.senderId)) return false;
    final createdTs =
        content.tryGet<int>('created_ts') ??
        (member is Event ? member.originServerTs.millisecondsSinceEpoch : now);
    final expires =
        content.tryGet<int>('expires') ?? _defaultExpiry.inMilliseconds;
    return createdTs + expires > now;
  }

  // Members are lazy loaded: only a known membership other than join excludes.
  bool _hasLeftTheRoom(String userId) {
    final membership = _room.states[EventTypes.RoomMember]?[userId]?.content
        .tryGet<String>('membership');
    return membership != null && membership != Membership.join.name;
  }

  /// On each change, after the room is loaded.
  Stream<List<CallPerson>> watch() {
    StreamSubscription<SyncUpdate>? syncs;
    late final StreamController<List<CallPerson>> people;
    List<CallPerson>? last;
    void emit() {
      final next = _people();
      if (last != null && listEquals(next, last)) return;
      last = next;
      people.add(next);
    }

    people = StreamController(
      onListen: () async {
        try {
          // A partial room keeps no call member in its states.
          await _room.postLoad();
        } on Exception catch (error, stackTrace) {
          Logs().w('CallPeople: room not loaded', error, stackTrace);
        }
        if (people.isClosed) return;
        emit();
        syncs = _client.onSync.stream.listen((_) => emit());
      },
      onCancel: () async {
        await syncs?.cancel();
        await people.close();
      },
    );
    return people.stream;
  }

  List<CallPerson> _people() => [
    for (final userId in {for (final member in othersIn()) member.senderId})
      _personOf(_room.unsafeGetUserFromMemoryOrFallback(userId)),
  ];

  static CallPerson _personOf(User user) => CallPerson(
    userId: user.id,
    displayName: user.calcDisplayname(),
    avatarUrl: user.avatarUrl,
  );
}
