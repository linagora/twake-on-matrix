import 'dart:async';

import 'package:matrix/matrix.dart';
import 'package:twake_chat/domain/meeting/entities/meeting.dart';
import 'package:twake_chat/domain/meeting/entities/room_meeting.dart';
import 'package:twake_chat/domain/meeting/repositories/room_meetings_repository.dart';
import 'package:twake_chat/utils/activity/activity_event_extension.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/room_meeting_links_extension.dart';

class RoomMeetingsDatasourceImpl implements RoomMeetingsRepository {
  const RoomMeetingsDatasourceImpl(
    this._client, {
    DateTime Function() clock = DateTime.now,
  }) : _clock = clock;

  final Client? _client;
  final DateTime Function() _clock;

  @override
  Stream<List<RoomMeeting>> watchRoomMeetings(String roomId) {
    final client = _client;
    if (client == null) return const Stream.empty();
    return _RoomMeetingsWatch(client, roomId, _clock).stream;
  }
}

class _RoomMeetingsWatch {
  _RoomMeetingsWatch(this._client, this._roomId, this._clock);

  final Client _client;
  final String _roomId;
  final DateTime Function() _clock;

  static const _lookupsAtOnce = 10;
  static const _retryDelay = Duration(seconds: 30);

  final _subscriptions = <StreamSubscription<Object?>>[];
  final _firstSentCards = <String, Meeting?>{};
  final _undecrypted = <String, Event>{};
  final _retryAt = <String, DateTime>{};
  final _redacted = <String>{};
  late final StreamController<List<RoomMeeting>> _out = StreamController(
    onListen: () => unawaited(_start()),
    onCancel: _cancel,
  );
  var _reading = false;
  var _changedWhileReading = false;
  var _missingDetails = false;

  Stream<List<RoomMeeting>> get stream => _out.stream;

  Future<void> _start() async {
    final room = _client.getRoomById(_roomId);
    await _load(room);
    if (!_out.hasListener) return;
    _listenForLinks();
    _listenForRedactions();
    _listenForLeave();
    if (room != null) _listenForKeys(room);
    await _refresh();
  }

  void _listenForLinks() => _subscriptions.add(
    _client.onRoomState.stream
        .where(
          (update) =>
              update.roomId == _roomId &&
              update.state.type == Meeting.contentKey,
        )
        .listen((_) => unawaited(_refresh())),
  );

  void _listenForRedactions() => _subscriptions.add(
    _client.onTimelineEvent.stream
        .where(
          (event) =>
              event.roomId == _roomId && event.type == EventTypes.Redaction,
        )
        .listen(_forget),
  );

  void _forget(Event redaction) {
    final target =
        redaction.redacts ?? redaction.content.tryGet<String>('redacts');
    if (target == null) return;
    _redacted.add(target);
    if (_reading || _firstSentCards.containsKey(target)) unawaited(_refresh());
  }

  void _listenForLeave() => _subscriptions.add(
    _client.onSync.stream
        .where((sync) => sync.rooms?.leave?.containsKey(_roomId) ?? false)
        .listen((_) => unawaited(_refresh())),
  );

  void _listenForKeys(Room room) => _subscriptions.add(
    room.onSessionKeyReceived.stream
        .where((_) => _reading || _missingDetails)
        .listen((_) => unawaited(_refresh())),
  );

  Future<void> _cancel() async {
    for (final subscription in _subscriptions) {
      await subscription.cancel();
    }
  }

  Future<void> _refresh() async {
    if (_reading) {
      _changedWhileReading = true;
      return;
    }
    _reading = true;
    try {
      do {
        _changedWhileReading = false;
        final meetings = await _read();
        _missingDetails = meetings.any((item) => item.meeting == null);
        if (_out.hasListener) _out.add(meetings);
      } while (_changedWhileReading && _out.hasListener);
    } finally {
      _reading = false;
    }
  }

  Future<void> _load(Room? room) async {
    try {
      await room?.postLoad();
    } on Exception catch (e, s) {
      Logs().w('RoomMeetingsDatasourceImpl::_load()', e, s);
    }
  }

  Future<List<RoomMeeting>> _read() async {
    final room = _client.getRoomById(_roomId);
    if (room == null || room.membership != Membership.join) return const [];
    await _load(room);
    final links = room.meetingLinks.entries.toList();
    final meetings = <RoomMeeting>[];
    for (
      var first = 0;
      first < links.length && _out.hasListener;
      first += _lookupsAtOnce
    ) {
      meetings.addAll(
        await Future.wait([
          for (final link in links.skip(first).take(_lookupsAtOnce))
            _resolve(room, link.key, link.value.content),
        ]),
      );
    }
    return [
      for (final (index, item) in meetings.indexed)
        _redactedWhileRead(room, links[index].value.content)
            ? RoomMeeting(id: item.id)
            : item,
    ];
  }

  bool _redactedWhileRead(Room room, Map<String, Object?> content) =>
      room.encrypted && _redacted.contains(content['event_id']);

  Future<RoomMeeting> _resolve(
    Room room,
    String id,
    Map<String, Object?> content,
  ) async => RoomMeeting(
    id: id,
    meeting: room.encrypted
        ? await _firstSent(room, content['event_id'])
        : Meeting.fromContent(content),
  );

  Future<Meeting?> _firstSent(Room room, Object? eventId) async {
    if (eventId is! String || _redacted.contains(eventId)) return null;
    if (_firstSentCards.containsKey(eventId)) return _firstSentCards[eventId];
    final stored = _undecrypted[eventId] ?? await _lookUp(room, eventId);
    if (stored == null) return null;
    final event = await stored.decryptedBy(_client);
    if (_redacted.contains(eventId)) return null;
    if (event.type == EventTypes.Encrypted) {
      _undecrypted[eventId] = stored;
      return null;
    }
    _undecrypted.remove(eventId);
    return _firstSentCards[eventId] = _cardOf(event);
  }

  Future<Event?> _lookUp(Room room, String eventId) async {
    final retryAt = _retryAt[eventId];
    if (retryAt != null && _clock().isBefore(retryAt)) return null;
    try {
      final event = await room.getEventById(eventId);
      if (event == null) _retryLater(eventId, _retryDelay);
      return event;
    } on Exception catch (e, s) {
      Logs().w('RoomMeetingsDatasourceImpl::_lookUp()', e, s);
      final serverDelay = e is MatrixException ? e.retryAfterMs : null;
      _retryLater(
        eventId,
        serverDelay == null ? _retryDelay : Duration(milliseconds: serverDelay),
      );
      return null;
    }
  }

  void _retryLater(String eventId, Duration delay) =>
      _retryAt[eventId] = _clock().add(delay);

  Meeting? _cardOf(Event event) => _isFirstSentText(event)
      ? Meeting.fromContent(event.content[Meeting.contentKey])
      : null;

  bool _isFirstSentText(Event event) =>
      !event.redacted &&
      event.type == EventTypes.Message &&
      event.relationshipType != RelationshipTypes.edit &&
      _isText(event.content.tryGet<String>('msgtype'));

  bool _isText(String? msgtype) =>
      msgtype == null || msgtype == MessageTypes.Text;
}
