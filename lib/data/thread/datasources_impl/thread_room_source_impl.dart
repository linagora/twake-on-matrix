import 'dart:async';

import 'package:matrix/matrix.dart';
import 'package:twake_chat/data/thread/datasources/thread_room_source.dart';
import 'package:twake_chat/utils/thread_unread/thread_unread_access.dart';

const _rootLoadLimit = Duration(seconds: 10);

class ThreadRoomSourceImpl implements ThreadRoomSource {
  const ThreadRoomSourceImpl(this._room, this._rootEventId, this._threadUnread);

  final Room _room;
  final String _rootEventId;
  final ThreadUnreadAccess? _threadUnread;

  @override
  Future<Event?> loadRoot() async {
    try {
      return await _room.getEventById(_rootEventId).timeout(_rootLoadLimit);
    } on Exception catch (e, s) {
      Logs().w('Unable to load the root of the thread', e, s);
      return null;
    }
  }

  @override
  Stream<List<Event>> get liveEvents {
    Timeline? timeline;
    var cancelled = false;
    late final StreamController<List<Event>> live;
    void publish() {
      final current = timeline;
      if (current != null) live.add(List.unmodifiable(current.events));
    }

    live = StreamController<List<Event>>(
      onListen: () async {
        final Timeline opened;
        try {
          opened = await _room.getTimeline(onUpdate: publish);
        } on Exception catch (e, s) {
          Logs().w('Unable to open the live timeline of the thread', e, s);
          return;
        }
        if (cancelled) {
          opened.cancelSubscriptions();
          return;
        }
        timeline = opened;
        publish();
      },
      onCancel: () {
        cancelled = true;
        timeline?.cancelSubscriptions();
        timeline = null;
      },
    );
    return live.stream;
  }

  @override
  Stream<Event> get redactions => _room.client.onTimelineEvent.stream.where(
    (e) => e.roomId == _room.id && e.type == EventTypes.Redaction,
  );

  @override
  Stream<String> get sessionKeys => _room.onSessionKeyReceived.stream;

  @override
  Future<Event?> decrypt(Event reply) async {
    final encryption = _room.client.encryption;
    if (encryption == null) return null;
    final decrypted = await encryption.decryptRoomEvent(reply);
    return decrypted.type == EventTypes.Encrypted ? null : decrypted;
  }

  @override
  void rememberReply(Event reply) => _threadUnread?.rememberThreadReply(reply);
}
