import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/domain/thread/entities/movable_message.dart';
import 'package:twake_chat/pages/chat/chat.dart';
import 'package:twake_chat/pages/chat/chat_event_list_item.dart';

import '../../lenient_database.dart';

class _FakeTimeline extends Fake implements Timeline {
  @override
  final List<Event> events = [];

  @override
  final Map<String, Map<String, Set<Event>>> aggregatedEvents = {};
}

class _MoveRecordingController extends Fake implements ChatController {
  final List<(MovableMessage, Map<String, Object?> Function())> moves = [];

  @override
  final Timeline timeline = _FakeTimeline();

  @override
  bool get isThread => false;

  @override
  bool canMoveToThread(MovableMessage message) => true;

  @override
  Future<void> moveToThreadAction(
    MovableMessage message, {
    required Map<String, Object?> Function() content,
  }) async => moves.add((message, content));

  @override
  String toString({DiagnosticLevel minLevel = DiagnosticLevel.info}) =>
      '_MoveRecordingController';
}

void main() {
  late Room room;

  setUpAll(() async => room = await getLenientRoom('!album:example.com'));

  Event imageOf(String id, String body) => Event(
    senderId: room.client.userID!,
    type: EventTypes.Message,
    room: room,
    eventId: id,
    status: EventStatus.synced,
    content: {'msgtype': MessageTypes.Image, 'body': body},
    originServerTs: DateTime.utc(2026, 12, 5),
  );

  ChatEventListItem itemOf(
    ChatController controller,
    Event event, {
    List<Event>? albumMembers,
  }) => ChatEventListItem(
    controller: controller,
    event: event,
    index: 0,
    constraints: const BoxConstraints(),
    albumMembers: albumMembers,
  );

  test('moveToThread_onAnAlbum_isNotOffered', () {
    final leader = imageOf(r'$a', 'a.png');
    final item = itemOf(
      _MoveRecordingController(),
      leader,
      albumMembers: [leader, imageOf(r'$b', 'b.png')],
    );

    expect(item.moveToThread(startsThread: false), isNull);
  });

  test('moveToThread_givenAnotherEvent_copiesAndRemovesItsOwnEvent', () async {
    final controller = _MoveRecordingController();
    final item = itemOf(controller, imageOf(r'$a', 'a.png'));

    item.moveToThread(startsThread: false)!(imageOf(r'$b', 'b.png'));
    await Future<void>.delayed(Duration.zero);

    final (message, content) = controller.moves.single;
    expect(message.eventId, r'$a');
    expect(content()['body'], 'a.png');
  });
}
