import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';
import 'package:twake_chat/presentation/mixins/chat_list_item_mixin.dart';

import 'chat_list_item_mixin_assistant_request_test.mocks.dart';

class _Item with ChatListItemMixin {}

@GenerateNiceMocks([MockSpec<Room>()])
void main() {
  late MockRoom room;
  final item = _Item();

  setUp(() {
    room = MockRoom();
    when(room.membership).thenReturn(Membership.join);
    when(room.pushRuleState).thenReturn(PushRuleState.notify);
  });

  group('showsMentionMarker', () {
    test('a waiting request shows the marker on a read room', () {
      expect(
        item.showsMentionMarker(room, waitingAssistantRequests: 1),
        isTrue,
      );
    });

    test('no request and no mention shows no marker', () {
      expect(
        item.showsMentionMarker(room, waitingAssistantRequests: 0),
        isFalse,
      );
    });

    test('an unread mention still shows the marker', () {
      when(room.highlightCount).thenReturn(1);
      when(room.notificationCount).thenReturn(1);

      expect(
        item.showsMentionMarker(room, waitingAssistantRequests: 0),
        isTrue,
      );
    });

    test('a mention of an already read room shows no marker', () {
      when(room.highlightCount).thenReturn(1);

      expect(
        item.showsMentionMarker(room, waitingAssistantRequests: 0),
        isFalse,
      );
    });
  });

  group('showsUnreadBadge', () {
    test('a waiting request shows the badge on a read room', () {
      expect(item.showsUnreadBadge(room, waitingAssistantRequests: 1), isTrue);
    });

    test('a quiet room shows no badge', () {
      expect(item.showsUnreadBadge(room), isFalse);
    });
  });
}
