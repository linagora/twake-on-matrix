import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/domain/app_state/room/timeline_search_event_state.dart';

import '../../usecase/room/send_text_message_interactor_test.mocks.dart';

void main() {
  final room = MockRoom();

  Event image(String id) => Event(
    content: {'msgtype': MessageTypes.Image, 'body': '$id.png'},
    type: EventTypes.Message,
    eventId: id,
    senderId: '@bob:localhost',
    originServerTs: DateTime(2026),
    room: room,
  );

  List<String?> ids(TimelineSearchEventSuccess success) =>
      success.events.map((event) => event.eventId).toList();

  group('TimelineSearchEventSuccess.concat', () {
    test('appends the next page after the current one', () {
      final first = TimelineSearchEventSuccess(
        events: [image('\$4'), image('\$3')],
      );
      final next = TimelineSearchEventSuccess(
        events: [image('\$2'), image('\$1')],
      );

      expect(ids(first.concat(next)), ['\$4', '\$3', '\$2', '\$1']);
    });

    test('drops events of the next page that are already loaded', () {
      final first = TimelineSearchEventSuccess(
        events: [image('\$5'), image('\$4'), image('\$3')],
      );
      final next = TimelineSearchEventSuccess(
        events: [image('\$4'), image('\$3'), image('\$2'), image('\$1')],
      );

      expect(ids(first.concat(next)), ['\$5', '\$4', '\$3', '\$2', '\$1']);
    });
  });
}
