import 'dart:async';
import 'dart:math';

import 'package:matrix/matrix.dart';
import 'package:twake_chat/data/meeting/datasources/room_meetings_datasource.dart';
import 'package:twake_chat/domain/meeting/entities/meeting.dart';
import 'package:twake_chat/domain/meeting/entities/room_meeting.dart';
import 'package:twake_chat/domain/meeting/exceptions/room_meetings_exception.dart';
import 'package:twake_chat/utils/activity/activity_event_extension.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/room_meeting_links_extension.dart';

class RoomMeetingsDatasourceImpl implements RoomMeetingsDatasource {
  const RoomMeetingsDatasourceImpl(
    this._client, {
    DateTime Function() clock = DateTime.now,
    Random? random,
  }) : _clock = clock,
       _random = random;

  final Client? _client;
  final DateTime Function() _clock;
  final Random? _random;

  @override
  Stream<List<RoomMeeting>> watchRoomMeetings(String roomId) {
    final client = _client;
    if (client == null) return const Stream.empty();
    return _RoomMeetingsWatch(
      client,
      roomId,
      _clock,
      _random ?? Random(),
    ).stream;
  }
}

typedef _FailureOfRead = ({Exception error, StackTrace at});

enum _ReadStep { idle, reading, readingThenAgain }

class _RoomMeetingsWatch {
  _RoomMeetingsWatch(this._client, this._roomId, this._clock, this._random);

  final Client _client;
  final String _roomId;
  final DateTime Function() _clock;
  final Random _random;

  static const _lookupsAtOnce = 10;
  static const _lookupsPerEvent = 5;
  static const _firstRetryDelay = Duration(seconds: 30);
  static const _lookupTimeout = Duration(seconds: 35);

  final _subscriptions = <StreamSubscription<Object?>>[];
  final _firstSentCards = <String, Meeting?>{};
  final _readingCards = <String, Future<Meeting?>>{};
  final _undecrypted = <String, Event>{};
  final _failedLookups = <String, ({int count, DateTime retryAt})>{};
  final _redacted = <String>{};
  DateTime? _rateLimitedUntil;
  Timer? _nextLookUpTimer;
  late final StreamController<List<RoomMeeting>> _out = StreamController(
    onListen: () => unawaited(_start()),
    onCancel: _cancel,
  );
  var _readStep = _ReadStep.idle;
  var _missingDetails = false;
  _FailureOfRead? _failureOfRead;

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

  void _moveReadStep(_ReadStep step) => _readStep = step;

  void _moveFailureOfRead(
    _FailureOfRead? Function(_FailureOfRead? current) transition,
  ) => _failureOfRead = transition(_failureOfRead);

  void _showMeetings(List<RoomMeeting> meetings) {
    _missingDetails = meetings.any((item) => item.meeting == null);
    if (_out.hasListener) _out.add(meetings);
  }

  void _reportFailureOfRead() {
    final failure = _failureOfRead;
    _moveFailureOfRead((_) => null);
    if (failure == null) return;
    if (failure.error is! RoomMeetingsLoggedOutException) {
      Logs().e(
        'RoomMeetingsDatasourceImpl::_read()',
        failure.error,
        failure.at,
      );
    }
    if (_out.hasListener) {
      _out.addError(
        failure.error is RoomMeetingsException
            ? failure.error
            : RoomMeetingsReadException(failure.error),
        failure.at,
      );
    }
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
    if (_readStep != _ReadStep.idle || _firstSentCards.containsKey(target)) {
      unawaited(_refresh());
    }
  }

  void _listenForLeave() => _subscriptions.add(
    _client.onSync.stream
        .where((sync) => sync.rooms?.leave?.containsKey(_roomId) ?? false)
        .listen((_) => unawaited(_refresh())),
  );

  void _listenForKeys(Room room) => _subscriptions.add(
    room.onSessionKeyReceived.stream
        .where((_) => _readStep != _ReadStep.idle || _missingDetails)
        .listen((_) => unawaited(_refresh())),
  );

  Future<void> _cancel() async {
    _nextLookUpTimer?.cancel();
    for (final subscription in _subscriptions) {
      await subscription.cancel();
    }
  }

  Future<void> _refresh() async {
    if (_readStep != _ReadStep.idle) {
      _moveReadStep(_ReadStep.readingThenAgain);
      return;
    }
    try {
      do {
        _moveReadStep(_ReadStep.reading);
        final meetings = await _read();
        if (meetings != null) _showMeetings(meetings);
        _reportFailureOfRead();
      } while (_readStep == _ReadStep.readingThenAgain && _out.hasListener);
      _armNextLookUp();
    } finally {
      _moveReadStep(_ReadStep.idle);
    }
  }

  Future<_FailureOfRead?> _load(Room? room) async {
    try {
      await room?.postLoad();
      return null;
    } on Exception catch (e, s) {
      Logs().w('RoomMeetingsDatasourceImpl::_load()', e, s);
      return (error: e, at: s);
    }
  }

  Room? get _joinedRoom {
    final room = _client.getRoomById(_roomId);
    return room?.membership == Membership.join ? room : null;
  }

  Future<List<RoomMeeting>?> _read() async {
    final room = _joinedRoom;
    if (room == null) return const [];
    final failureOfLoad = await _load(room);
    final links = room.meetingLinks.entries.toList();
    if (failureOfLoad != null && links.isEmpty) {
      _moveFailureOfRead((current) => current ?? failureOfLoad);
      return null;
    }
    final meetings = await _resolveAll(room, links);
    if (_joinedRoom == null) return const [];
    return _withoutRedactedWhileRead(room, links, meetings);
  }

  Future<List<RoomMeeting>> _resolveAll(
    Room room,
    List<MapEntry<String, StrippedStateEvent>> links,
  ) async {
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
    return meetings;
  }

  List<RoomMeeting> _withoutRedactedWhileRead(
    Room room,
    List<MapEntry<String, StrippedStateEvent>> links,
    List<RoomMeeting> meetings,
  ) => [
    for (final (index, item) in meetings.indexed)
      _redactedWhileRead(room, links[index].value.content)
          ? RoomMeeting(id: item.id)
          : item,
  ];

  bool _redactedWhileRead(Room room, Map<String, Object?> content) =>
      room.encrypted && _redacted.contains(content['event_id']);

  Future<RoomMeeting> _resolve(
    Room room,
    String id,
    Map<String, Object?> content,
  ) async {
    try {
      return RoomMeeting(
        id: id,
        meeting: room.encrypted
            ? await _firstSent(room, content['event_id'])
            : Meeting.fromContent(content),
      );
    } on Exception catch (e, s) {
      _moveFailureOfRead((current) => current ?? (error: e, at: s));
      return RoomMeeting(id: id);
    }
  }

  Future<Meeting?> _firstSent(Room room, Object? eventId) async {
    if (eventId is! String) return null;
    return _readingCards[eventId] ??= _firstSentOf(room, eventId).whenComplete(
      () {
        _readingCards.remove(eventId);
      },
    );
  }

  Future<Meeting?> _firstSentOf(Room room, String eventId) async {
    if (_redacted.contains(eventId)) return null;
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
    if (!_mayLookUp(eventId)) return _stored(room, eventId);
    _ensureLoggedIn();
    try {
      final event = await _fetch(room, eventId);
      if (event == null) {
        _lookUpFailed(eventId);
      } else {
        _failedLookups.remove(eventId);
      }
      return event;
    } on Exception catch (e, s) {
      Logs().w('RoomMeetingsDatasourceImpl::_lookUp()', e, s);
      _lookUpFailed(eventId, e);
      return null;
    }
  }

  Future<Event?> _fetch(Room room, String eventId) async {
    final stored = await _client.database.getEventById(eventId, room);
    if (stored != null) return stored;
    try {
      final json = await _client
          .request(
            RequestType.GET,
            '/client/v3/rooms/${Uri.encodeComponent(room.id)}'
            '/event/${Uri.encodeComponent(eventId)}',
          )
          .timeout(_lookupTimeout);
      if (!_isEvent(json)) throw const FormatException('Malformed event');
      return Event.fromMatrixEvent(MatrixEvent.fromJson(json), room);
    } on MatrixException catch (e) {
      if (e.error == MatrixError.M_NOT_FOUND) return null;
      rethrow;
    }
  }

  bool _isEvent(Map<String, Object?> json) =>
      _hasEventFields(json) && _hasEventUnsigned(json['unsigned']);

  bool _hasEventFields(Map<String, Object?> json) =>
      json['type'] is String &&
      json['content'] is Map<String, Object?> &&
      json['event_id'] is String &&
      json['sender'] is String &&
      json['origin_server_ts'] is int &&
      json['room_id'] is String? &&
      json['redacts'] is String?;

  bool _hasEventUnsigned(Object? unsigned) {
    if (unsigned == null) return true;
    if (unsigned is! Map<String, Object?>) return false;
    final redactedBy = unsigned['redacted_because'];
    return redactedBy is! Map<String, Object?> || _isEvent(redactedBy);
  }

  Future<Event?> _stored(Room room, String eventId) async {
    try {
      return await _client.database.getEventById(eventId, room);
    } on Exception catch (e, s) {
      Logs().w('RoomMeetingsDatasourceImpl::_stored()', e, s);
      return null;
    }
  }

  void _ensureLoggedIn() {
    if (!_client.isLogged()) throw const RoomMeetingsLoggedOutException();
  }

  void _armNextLookUp() {
    _nextLookUpTimer?.cancel();
    if (!_out.hasListener) return;
    final now = _clock();
    final waits = [
      for (final eventId in _eventIdsToAskAgain)
        _nextLookUpOf(eventId).difference(now),
    ]..sort();
    if (waits.isEmpty) return;
    _nextLookUpTimer = Timer(
      waits.first.isNegative ? Duration.zero : waits.first,
      () => unawaited(_refresh()),
    );
  }

  Iterable<String> get _eventIdsToAskAgain sync* {
    final room = _joinedRoom;
    if (room == null) return;
    for (final link in room.meetingLinks.values) {
      final eventId = link.content['event_id'];
      final failed = eventId is String ? _failedLookups[eventId] : null;
      if (failed != null &&
          failed.count < _lookupsPerEvent &&
          !_redacted.contains(eventId)) {
        yield eventId as String;
      }
    }
  }

  DateTime _nextLookUpOf(String eventId) {
    final retryAt = _failedLookups[eventId]!.retryAt;
    final rateLimitedUntil = _rateLimitedUntil;
    return rateLimitedUntil != null && rateLimitedUntil.isAfter(retryAt)
        ? rateLimitedUntil
        : retryAt;
  }

  bool _mayLookUp(String eventId) {
    final now = _clock();
    final rateLimitedUntil = _rateLimitedUntil;
    if (rateLimitedUntil != null && now.isBefore(rateLimitedUntil)) {
      return false;
    }
    final failed = _failedLookups[eventId];
    return failed == null ||
        (failed.count < _lookupsPerEvent && !now.isBefore(failed.retryAt));
  }

  void _lookUpFailed(String eventId, [Exception? error]) {
    final count = (_failedLookups[eventId]?.count ?? 0) + 1;
    final rateLimit = _rateLimitOf(error);
    final retryAt = _clock().add(
      _longestOf(_backoff(count), _serverDelayOf(rateLimit)),
    );
    _failedLookups[eventId] = (count: count, retryAt: retryAt);
    if (rateLimit != null && _extendsRateLimit(retryAt)) {
      _rateLimitedUntil = retryAt;
    }
  }

  MatrixException? _rateLimitOf(Exception? error) =>
      error is MatrixException && error.error == MatrixError.M_LIMIT_EXCEEDED
      ? error
      : null;

  bool _extendsRateLimit(DateTime retryAt) {
    final rateLimitedUntil = _rateLimitedUntil;
    return rateLimitedUntil == null || retryAt.isAfter(rateLimitedUntil);
  }

  Duration _longestOf(Duration backoff, Duration? serverDelay) =>
      serverDelay != null && serverDelay > backoff ? serverDelay : backoff;

  Duration _backoff(int failures) =>
      _firstRetryDelay *
      (1 << (failures - 1)) *
      (0.5 + _random.nextDouble() / 2);

  Duration? _serverDelayOf(MatrixException? rateLimit) {
    final millis = rateLimit?.retryAfterMs;
    return millis == null ? null : Duration(milliseconds: millis);
  }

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
