import 'dart:async';

import 'package:matrix/matrix.dart';
import 'package:twake_chat/data/poll/datasources_impl/poll_relations_loader.dart';
import 'package:twake_chat/data/poll/datasources_impl/poll_votes_loading.dart';
import 'package:twake_chat/data/poll/models/poll_edit_resolver.dart';
import 'package:twake_chat/data/poll/models/poll_event_reader.dart';
import 'package:twake_chat/data/poll/models/poll_event_writer.dart';
import 'package:twake_chat/data/poll/models/poll_related_events.dart';
import 'package:twake_chat/domain/poll/entities/poll_ref.dart';
import 'package:twake_chat/domain/poll/entities/poll_snapshot.dart';
import 'package:twake_chat/domain/poll/entities/poll_start.dart';
import 'package:twake_chat/domain/poll/entities/poll_votes_load.dart';
import 'package:twake_chat/domain/poll/exceptions/poll_exception.dart';
import 'package:twake_chat/domain/poll/sources/poll_source.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/room_local_echo_extension.dart';

class PollSourceImpl implements PollSource {
  PollSourceImpl(
    this._client, {
    PollEventReader reader = const PollEventReader(),
    PollEventWriter? writer,
    PollEditResolver? edits,
  }) : _reader = reader,
       _writer = writer ?? PollEventWriter(),
       _edits = edits ?? PollEditResolver(reader: reader),
       _loader = PollRelationsLoader(_client);

  static const defaultRedactLevel = 50;
  static const _relTypes = [
    RelationshipTypes.reference,
    RelationshipTypes.edit,
  ];

  final Client _client;
  final PollEventReader _reader;
  final PollEventWriter _writer;
  final PollEditResolver _edits;
  final PollRelationsLoader _loader;

  @override
  Stream<PollSnapshot> watchPoll(PollRef poll) {
    final related = PollRelatedEvents();
    final subscriptions = <StreamSubscription<Object?>>[];
    late final StreamController<PollSnapshot> snapshots;
    ({Room room, PollStart start})? loaded;
    late final PollVotesLoading votes;

    void publish() {
      final current = loaded;
      if (current == null || snapshots.isClosed) return;
      snapshots.add(
        _snapshot(
          current.room,
          current.start,
          related.values,
          votesLoad: votes.state,
        ),
      );
    }

    votes = PollVotesLoading(
      load: (room) => _loadRelations(room, poll, related),
      onLoaded: publish,
    );

    void apply(Event event) {
      if (_applyLive(related, poll, event)) publish();
    }

    snapshots = StreamController<PollSnapshot>(
      onListen: () async {
        subscriptions
          ..add(_client.onTimelineEvent.stream.listen(apply))
          ..add(_client.onHistoryEvent.stream.listen(apply));
        try {
          final room = _roomOf(poll);
          subscriptions.add(
            room.onSessionKeyReceived.stream.listen((sessionId) async {
              if (await _redecrypt(room, related, sessionId)) publish();
            }),
          );
          subscriptions.add(
            _client.onSync.stream.listen(
              (sync) => votes.afterSync(room, hasGap: _hasGap(sync, poll)),
            ),
          );
          loaded = (room: room, start: await _loadStart(room, poll));
          publish();
          await votes.run(room);
        } on PollException catch (e) {
          if (!snapshots.isClosed) snapshots.addError(e);
        }
      },
      onCancel: () async {
        await _cancelAll(subscriptions);
        await snapshots.close();
      },
    );
    return snapshots.stream;
  }

  Future<PollVotesLoad> _loadRelations(
    Room room,
    PollRef poll,
    PollRelatedEvents related,
  ) async {
    related.startLoad();
    final loadedIds = <String>{};
    var complete = true;
    for (final relType in _relTypes) {
      final page = await _loader.load(room, poll, relType);
      related.addLoaded(page.events);
      loadedIds.addAll(page.events.map((event) => event.eventId));
      complete = complete && page.complete;
    }
    if (complete) related.dropAbsentFrom(loadedIds);
    related.replaceDecrypted(
      await _loader.decrypt(room, related.stillEncrypted),
    );
    return complete ? PollVotesLoad.complete : PollVotesLoad.incomplete;
  }

  bool _hasGap(SyncUpdate sync, PollRef poll) =>
      sync.rooms?.join?[poll.roomId]?.timeline?.limited ?? false;

  Future<void> _cancelAll(
    List<StreamSubscription<Object?>> subscriptions,
  ) async {
    for (final subscription in subscriptions) {
      await subscription.cancel();
    }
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
    if (room == null || room.isAbandonedDMRoom) throw failure;
    final txid = _client.generateUniqueTransactionId();
    var ended = false;
    String? eventId;
    // Offline, the vote stays pending like a typed text.
    final send = await room.startSend(() async {
      try {
        return eventId = await room.sendEvent(content, type: type, txid: txid);
      } finally {
        ended = true;
      }
    }, txid: txid);
    unawaited(_logFailure(send.done, type));
    if (ended && eventId == null) throw failure;
  }

  Future<void> _logFailure(Future<String?> done, String type) async {
    try {
      if (await done == null) {
        Logs().w('PollSourceImpl::_send() $type: not sent');
      }
    } on Exception catch (e, s) {
      Logs().e('PollSourceImpl::_send() $type failed', e, s);
    }
  }

  bool _applyLive(PollRelatedEvents related, PollRef poll, Event event) {
    if (event.roomId != poll.roomId) return false;
    if (event.type == EventTypes.RoomPowerLevels ||
        event.type == EventTypes.RoomMember) {
      return true;
    }
    if (event.type == EventTypes.Redaction) {
      return related.remove(
        event.redacts ?? event.content.tryGet<String>('redacts'),
      );
    }
    if (!_relatesTo(event, poll)) return false;
    related.keep(event);
    return true;
  }

  bool _relatesTo(Event event, PollRef poll) =>
      _relTypes.contains(event.relationshipType) &&
      event.relationshipEventId == poll.pollEventId;

  Future<bool> _redecrypt(
    Room room,
    PollRelatedEvents related,
    String sessionId,
  ) async {
    final pending = related.encryptedWith(sessionId);
    if (pending.isEmpty) return false;
    return related.replaceDecrypted(await _loader.decrypt(room, pending));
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

  PollSnapshot _snapshot(
    Room room,
    PollStart original,
    Iterable<Event> related, {
    required PollVotesLoad votesLoad,
  }) {
    final references = related.where(
      (event) => event.relationshipType == RelationshipTypes.reference,
    );
    return PollSnapshot(
      start: _edits.current(original, related),
      responses: [for (final event in references) ?_reader.readResponse(event)],
      validEndTimes: [
        for (final event in references)
          if (_reader.isEnd(event) && _mayEnd(room, original, event.senderId))
            event.originServerTs,
      ],
      userId: _client.userID ?? '',
      userMayRespond: _maySend(room, PollEventContent.responseType),
      userMayEnd: _maySend(room, PollEventContent.endType),
      votesLoad: votesLoad,
    );
  }

  bool _maySend(Room room, String type) =>
      !room.isAbandonedDMRoom &&
      room.canSendEvent(
        room.encrypted && _client.encryptionEnabled
            ? EventTypes.Encrypted
            : type,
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
