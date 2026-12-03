import 'dart:async';

import 'package:matrix/matrix.dart';
import 'package:twake_chat/data/poll/models/poll_event_reader.dart';
import 'package:twake_chat/data/poll/models/poll_event_writer.dart';
import 'package:twake_chat/domain/poll/entities/poll_ref.dart';
import 'package:twake_chat/domain/poll/entities/poll_snapshot.dart';
import 'package:twake_chat/domain/poll/entities/poll_start.dart';
import 'package:twake_chat/domain/poll/exceptions/poll_exception.dart';
import 'package:twake_chat/domain/poll/sources/poll_source.dart';

class PollSourceImpl implements PollSource {
  PollSourceImpl(
    this._client, {
    PollEventReader reader = const PollEventReader(),
    PollEventWriter? writer,
  }) : _reader = reader,
       _writer = writer ?? PollEventWriter();

  static const defaultRedactLevel = 50;

  final Client _client;
  final PollEventReader _reader;
  final PollEventWriter _writer;

  @override
  Stream<PollSnapshot> watchPoll(PollRef poll) {
    final related = <String, Event>{};
    StreamSubscription<Event>? live;
    late final StreamController<PollSnapshot> snapshots;
    ({Room room, PollStart start})? loaded;

    void publish() {
      final current = loaded;
      if (current == null || snapshots.isClosed) return;
      snapshots.add(_snapshot(current.room, current.start, related.values));
    }

    snapshots = StreamController<PollSnapshot>(
      onListen: () async {
        live = _client.onTimelineEvent.stream
            .where((event) => _relatesTo(event, poll))
            .listen((event) {
              _keep(related, event);
              publish();
            });
        try {
          final room = _roomOf(poll);
          final start = await _loadStart(room, poll);
          for (final event in await _loadRelated(room, poll)) {
            related.putIfAbsent(event.eventId, () => event);
          }
          loaded = (room: room, start: start);
          publish();
        } on PollException catch (e) {
          if (!snapshots.isClosed) snapshots.addError(e);
        }
      },
      onCancel: () async {
        await live?.cancel();
        await snapshots.close();
      },
    );
    return snapshots.stream;
  }

  @override
  Future<void> vote(PollRef poll, List<String> optionIds) => _send(
    poll,
    _writer.response(poll.pollEventId, optionIds),
    type: PollEventContent.responseType,
    failure: PollVoteFailed(poll),
  );

  @override
  Future<void> end(PollRef poll) => _send(
    poll,
    _writer.end(poll.pollEventId),
    type: PollEventContent.endType,
    failure: PollEndFailed(poll),
  );

  Future<void> _send(
    PollRef poll,
    Map<String, Object?> content, {
    required String type,
    required PollException failure,
  }) async {
    final room = _client.getRoomById(poll.roomId);
    if (room == null) throw failure;
    String? eventId;
    try {
      eventId = await room.sendEvent(content, type: type);
    } on Exception catch (e, s) {
      Logs().e('PollSourceImpl::_send() $type failed', e, s);
    }
    if (eventId == null) throw failure;
  }

  bool _relatesTo(Event event, PollRef poll) =>
      event.roomId == poll.roomId &&
      event.relationshipType == RelationshipTypes.reference &&
      event.relationshipEventId == poll.pollEventId;

  void _keep(Map<String, Event> related, Event event) {
    final transactionId = event.unsigned?['transaction_id'];
    if (transactionId is String) related.remove(transactionId);
    if (event.status.isError) {
      related.remove(event.eventId);
      return;
    }
    related[event.eventId] = event;
  }

  Room _roomOf(PollRef poll) {
    final room = _client.getRoomById(poll.roomId);
    if (room == null) throw PollNotFound(poll);
    return room;
  }

  Future<PollStart> _loadStart(Room room, PollRef poll) async {
    Event? event;
    try {
      event = await room.getEventById(poll.pollEventId);
    } on Exception catch (e, s) {
      Logs().w('PollSourceImpl::_loadStart() failed', e, s);
    }
    final start = event == null ? null : _reader.readStart(event);
    if (start == null) throw PollNotFound(poll);
    return start;
  }

  Future<List<Event>> _loadRelated(Room room, PollRef poll) async {
    final events = <Event>[];
    String? from;
    try {
      do {
        final page = await _client.getRelatingEventsWithRelType(
          poll.roomId,
          poll.pollEventId,
          RelationshipTypes.reference,
          from: from,
        );
        events.addAll(page.chunk.map((e) => Event.fromMatrixEvent(e, room)));
        from = page.nextBatch;
      } while (from != null);
    } on Exception catch (e, s) {
      Logs().w('PollSourceImpl::_loadRelated() stopped early', e, s);
    }
    return _decrypted(room, events);
  }

  Future<List<Event>> _decrypted(Room room, List<Event> events) async {
    final encryption = _client.encryption;
    if (encryption == null || !_mayDecrypt(room)) return events;
    return [
      for (final event in events)
        event.type == EventTypes.Encrypted
            ? await encryption.decryptRoomEvent(event)
            : event,
    ];
  }

  bool _mayDecrypt(Room room) => room.encrypted && _client.encryptionEnabled;

  PollSnapshot _snapshot(Room room, PollStart start, Iterable<Event> related) =>
      PollSnapshot(
        start: start,
        responses: [for (final event in related) ?_reader.readResponse(event)],
        validEndTimes: [
          for (final event in related)
            if (_reader.isEnd(event) && _mayEnd(room, start, event.senderId))
              event.originServerTs,
        ],
        userId: _client.userID ?? '',
        userMayRespond: room.canSendEvent(PollEventContent.responseType),
      );

  bool _mayEnd(Room room, PollStart start, String senderId) =>
      senderId == start.creatorId ||
      room.getPowerLevelByUserId(senderId).level >= _redactLevel(room);

  int _redactLevel(Room room) =>
      room
          .getState(EventTypes.RoomPowerLevels)
          ?.content
          .tryGet<int>('redact') ??
      defaultRedactLevel;
}
