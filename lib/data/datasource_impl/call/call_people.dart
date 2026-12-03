import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/data/datasource_impl/call/call_ring_tracker.dart';
import 'package:twake_chat/domain/matrix_events/call_event_types.dart';
import 'package:twake_chat/domain/model/call/call_person.dart';

/// The people in the call of [_room], this device left out.
class CallPeople {
  const CallPeople(this._client, this._room);

  final Client _client;
  final Room _room;

  Iterable<StrippedStateEvent> othersIn() =>
      (_room.states[CallEventTypes.callMember]?.values ?? const []).where(
        (member) =>
            !(member.senderId == _client.userID &&
                member.content['device_id'] == _client.deviceID) &&
            CallRingTracker.isLiveMembership(member),
      );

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
