import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:matrix/src/models/timeline_chunk.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/timeline_last_event_extension.dart';

import '../../fake_client.dart';

class _Room extends Room {
  _Room(this._lastEventId)
    : super(
        id: '!r:example.org',
        client: Client('timeline-last-event', database: MockDatabase()),
      );

  final String? _lastEventId;

  @override
  Event? get lastEvent =>
      _lastEventId == null ? null : _message(this, _lastEventId);
}

Event _message(Room room, String id) => Event(
  content: {'body': id, 'msgtype': MessageTypes.Text},
  type: EventTypes.Message,
  eventId: id,
  senderId: '@bob:example.org',
  originServerTs: DateTime(2026, 12, 29),
  room: room,
);

Timeline _timeline({required bool live, String? lastEventId}) {
  final room = _Room(lastEventId);
  return Timeline(
    room: room,
    chunk: TimelineChunk(events: [_message(room, r'$shown')]),
  )..allowNewEvent = live;
}

void main() {
  test('a live timeline without the last event of the room is an anomaly', () {
    expect(
      _timeline(live: true, lastEventId: r'$last').isLiveWithoutLastEvent,
      isTrue,
    );
  });

  test('a live timeline that shows the last event is not', () {
    expect(
      _timeline(live: true, lastEventId: r'$shown').isLiveWithoutLastEvent,
      isFalse,
    );
  });

  test('a timeline opened around an older event is not', () {
    expect(
      _timeline(live: false, lastEventId: r'$last').isLiveWithoutLastEvent,
      isFalse,
    );
  });

  test('a room without a last event is not', () {
    expect(_timeline(live: true).isLiveWithoutLastEvent, isFalse);
  });
}
