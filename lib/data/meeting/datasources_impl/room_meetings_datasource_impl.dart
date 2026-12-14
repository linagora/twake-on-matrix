import 'dart:async';

import 'package:matrix/matrix.dart';
import 'package:twake_chat/data/meeting/datasources/room_meetings_datasource.dart';
import 'package:twake_chat/domain/meeting/entities/meeting.dart';
import 'package:twake_chat/domain/meeting/entities/room_meeting.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/room_meeting_links_extension.dart';

class RoomMeetingsDatasourceImpl implements RoomMeetingsDatasource {
  const RoomMeetingsDatasourceImpl(this._client);

  final Client? _client;

  static const _lookupsAtOnce = 10;

  @override
  Stream<List<RoomMeeting>> watchRoomMeetings(String roomId) {
    final client = _client;
    if (client == null) return const Stream.empty();
    late final StreamController<List<RoomMeeting>> out;
    StreamSubscription<void>? changes;
    var reading = false;
    var changedWhileReading = false;
    Future<void> refresh() async {
      if (reading) {
        changedWhileReading = true;
        return;
      }
      reading = true;
      try {
        do {
          changedWhileReading = false;
          final meetings = await _read(client, roomId);
          if (!out.isClosed) out.add(meetings);
        } while (changedWhileReading && !out.isClosed);
      } finally {
        reading = false;
      }
    }

    Future<void> start() async {
      await _load(client.getRoomById(roomId));
      if (!out.hasListener) return;
      changes = client.onRoomState.stream
          .where(
            (update) =>
                update.roomId == roomId &&
                update.state.type == Meeting.contentKey,
          )
          .listen((_) => unawaited(refresh()));
      await refresh();
    }

    out = StreamController(
      onListen: () => unawaited(start()),
      onCancel: () => changes?.cancel(),
    );
    return out.stream;
  }

  Future<void> _load(Room? room) async {
    try {
      await room?.postLoad();
    } on Exception catch (e, s) {
      Logs().w('RoomMeetingsDatasourceImpl::_load()', e, s);
    }
  }

  Future<List<RoomMeeting>> _read(Client client, String roomId) async {
    final room = client.getRoomById(roomId);
    if (room == null || room.membership != Membership.join) return const [];
    await _load(room);
    final links = room.meetingLinks.entries.toList();
    final meetings = <RoomMeeting>[];
    for (var first = 0; first < links.length; first += _lookupsAtOnce) {
      meetings.addAll(
        await Future.wait([
          for (final link in links.skip(first).take(_lookupsAtOnce))
            _resolve(room, link.key, link.value.content),
        ]),
      );
    }
    return meetings;
  }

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
    if (eventId is! String) return null;
    try {
      final event = await room.getEventById(eventId);
      return event == null ? null : _cardOf(event);
    } on Exception catch (e, s) {
      Logs().w('RoomMeetingsDatasourceImpl::_firstSent()', e, s);
      return null;
    }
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
