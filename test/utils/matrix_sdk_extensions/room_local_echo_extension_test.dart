import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
// ignore: implementation_imports
import 'package:matrix/src/utils/cached_stream_controller.dart';
import 'package:mockito/mockito.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/room_local_echo_extension.dart';

import 'client_pending_sends_extension_test.mocks.dart';

class _TimelineEvents extends CachedStreamController<Event> {
  final StreamController<Event> _events = StreamController.broadcast();

  bool get hasListener => _events.hasListener;

  @override
  Stream<Event> get stream => _events.stream;
}

void main() {
  late MockClient client;
  late MockRoom room;
  late _TimelineEvents timelineEvents;

  setUp(() {
    client = MockClient();
    room = MockRoom();
    timelineEvents = _TimelineEvents();
    when(client.onTimelineEvent).thenReturn(timelineEvents);
    when(client.userID).thenReturn('@alice:example.org');
    when(room.id).thenReturn('!room:example.org');
    when(room.client).thenReturn(client);
  });

  test('should stop listening to the timeline and rethrow when the send '
      'throws before it starts', () async {
    // Arrange
    final Exception refused = Exception('refused');

    // Act
    final Future<({Future<String?> done})> started = room.startSend<String?>(
      () => throw refused,
    );

    // Assert
    await expectLater(started, throwsA(same(refused)));
    expect(timelineEvents.hasListener, isFalse);
  });
}
