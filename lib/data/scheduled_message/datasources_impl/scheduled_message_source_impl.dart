import 'package:matrix/matrix.dart';
import 'package:twake_chat/data/scheduled_message/models/delayed_event_reader.dart';
import 'package:twake_chat/data/scheduled_message/models/scheduled_content_writer.dart';
import 'package:twake_chat/domain/scheduled_message/entities/scheduled_message.dart';
import 'package:twake_chat/domain/scheduled_message/exceptions/scheduled_message_exception.dart';
import 'package:twake_chat/domain/scheduled_message/sources/scheduled_message_source.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/thread/thread_rules.dart';

class ScheduledMessageSourceImpl implements ScheduledMessageSource {
  ScheduledMessageSourceImpl(this._client, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final Client _client;
  final DateTime Function() _clock;
  final _reader = const DelayedEventReader();
  final _writer = const ScheduledContentWriter();

  static const _feature = 'org.matrix.msc4140';
  static const _unstable = '/client/unstable/$_feature';

  @override
  Future<bool> isSupported() => _guard(
    'isSupported',
    () async => _hasDelayedEvents(await _client.getVersions()),
  );

  @override
  Future<List<ScheduledMessage>> list(String roomId) =>
      _guard('list', () async {
        final messages = <ScheduledMessage>[];
        final tokens = <String>{};
        String? from;
        do {
          final page = await _client.request(
            RequestType.GET,
            '$_unstable/delayed_events',
            query: {'from': ?from},
          );
          final events = page['delayed_events'] ?? page['scheduled'];
          if (events is! List) throw const ScheduledMessageRequestFailed();
          messages.addAll(
            events.map((event) => _reader.read(event, roomId: roomId)).nonNulls,
          );
          final next = page['next_batch'];
          from = next is String && tokens.add(next) ? next : null;
        } while (from != null);
        return messages..sort((a, b) => a.sendAt.compareTo(b.sendAt));
      });

  @override
  Future<String> schedule({
    required String roomId,
    required String text,
    required DateTime sendAt,
    String? replyToEventId,
  }) => _guard('schedule', schedulingError: true, () async {
    final room = _clearRoom(roomId);
    final replied = await _repliedEvent(room, replyToEventId);
    if (replied != null && ThreadRules.threadRootOf(replied) != null) {
      throw const ScheduledMessageThreadNotSupported();
    }
    return _put(room, _writer.write(room, text, replied: replied), sendAt);
  });

  @override
  Future<String> scheduleAgain(
    ScheduledMessage message, {
    required DateTime sendAt,
    String? text,
  }) => _guard('scheduleAgain', schedulingError: true, () async {
    final room = _clearRoom(message.roomId);
    if (text == null) return _put(room, message.content, sendAt);
    final relation = message.content.tryGetMap<String, Object?>('m.relates_to');
    final repliedId = relation
        ?.tryGetMap<String, Object?>('m.in_reply_to')
        ?.tryGet<String>('event_id');
    final replied = await _repliedEvent(room, repliedId);
    return _put(room, {
      ..._writer.write(room, text, replied: replied),
      'm.relates_to': ?relation,
    }, sendAt);
  });

  @override
  Future<void> cancel(String id) =>
      _manage('cancel', id, DelayedEventAction.cancel);

  @override
  Future<void> sendNow(ScheduledMessage message) async {
    _clearRoom(message.roomId);
    await _manage('sendNow', message.id, DelayedEventAction.send);
  }

  Future<void> _manage(
    String operation,
    String id,
    DelayedEventAction action,
  ) => _guard(operation, () => _client.manageDelayedEvent(id, action));

  Room _clearRoom(String roomId) {
    final room = _client.getRoomById(roomId);
    if (room == null) throw const ScheduledMessageRoomNotFound();
    if (room.getState(EventTypes.Encryption) != null) {
      throw const ScheduledMessageRoomEncrypted();
    }
    return room;
  }

  Future<Event?> _repliedEvent(Room room, String? eventId) async {
    if (eventId == null) return null;
    final event = await room.getEventById(eventId);
    if (event == null) throw const ScheduledMessageRequestFailed();
    return event;
  }

  bool _hasDelayedEvents(GetVersionsResponse versions) =>
      versions.unstableFeatures?[_feature] == true;

  Future<String> _put(
    Room room,
    Map<String, Object?> content,
    DateTime sendAt,
  ) async {
    _delayUntil(sendAt);
    final versions = await _client.getVersions(cacheLifetime: Duration.zero);
    if (!_hasDelayedEvents(versions)) {
      throw const ScheduledMessagesUnsupported();
    }
    _clearRoom(room.id);
    final roomPath = Uri.encodeComponent(room.id);
    final event =
        '${EventTypes.Message}/'
        '${Uri.encodeComponent(_client.generateUniqueTransactionId())}';
    Map<String, Object?> response;
    try {
      response = await _client.request(
        RequestType.PUT,
        '$_unstable/rooms/$roomPath/delayed_event/$event',
        data: {'delay_ms': _delayUntil(sendAt), 'content': content},
      );
    } on MatrixException catch (exception) {
      if (exception.error != MatrixError.M_UNRECOGNIZED) rethrow;
      _clearRoom(room.id);
      response = await _client.request(
        RequestType.PUT,
        '/client/v3/rooms/$roomPath/send/$event',
        query: {'$_feature.delay': '${_delayUntil(sendAt)}'},
        data: content,
      );
    }
    final delayId = response['delay_id'];
    if (delayId is! String) throw const ScheduledMessageRequestFailed();
    return delayId;
  }

  int _delayUntil(DateTime sendAt) {
    final delay = sendAt.difference(_clock()).inMilliseconds;
    if (delay <= 0) throw const ScheduledMessageTimeInPast();
    return delay;
  }

  Future<T> _guard<T>(
    String operation,
    Future<T> Function() run, {
    bool schedulingError = false,
  }) async {
    try {
      return await run();
    } on ScheduledMessageException {
      rethrow;
    } on MatrixException catch (error, stackTrace) {
      Logs().w('ScheduledMessageSource::$operation failed', error, stackTrace);
      throw schedulingError ? _refusedSchedule(error) : _refused(error);
    } on Exception catch (error, stackTrace) {
      Logs().w('ScheduledMessageSource::$operation failed', error, stackTrace);
      throw const ScheduledMessageRequestFailed();
    }
  }

  ScheduledMessageException _refused(MatrixException error) =>
      error.error == MatrixError.M_NOT_FOUND
      ? const ScheduledMessageNotFound()
      : const ScheduledMessageRequestFailed();

  ScheduledMessageException _refusedSchedule(MatrixException error) {
    final isTooLong =
        error.errcode == 'M_DELAY_TOO_LARGE' ||
        error.errcode == 'ORG.MATRIX.MSC4140_DELAY_TOO_LARGE' ||
        error.raw['$_feature.errcode'] == 'M_MAX_DELAY_EXCEEDED';
    if (isTooLong) {
      final maxDelay = error.raw['$_feature.max_delay'];
      return ScheduledMessageDelayTooLong(
        maxDelay: maxDelay is int ? Duration(milliseconds: maxDelay) : null,
      );
    }
    return error.error == MatrixError.M_LIMIT_EXCEEDED
        ? const ScheduledMessageLimitReached()
        : const ScheduledMessageRequestFailed();
  }
}
