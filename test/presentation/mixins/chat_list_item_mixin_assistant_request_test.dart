import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';
import 'package:twake_chat/presentation/mixins/chat_list_item_mixin.dart';

import 'chat_list_item_mixin_assistant_request_test.mocks.dart';

class _Item with ChatListItemMixin {}

class _Me extends Fake implements Client {
  @override
  String? get userID => '@me:example.com';
}

@GenerateNiceMocks([MockSpec<Room>()])
void main() {
  late MockRoom room;
  late Map<String, Map<String, StrippedStateEvent>> states;
  final item = _Item();

  void askFromAnotherMember() {
    states['app.twake.chat.assistant_request'] = {
      '@asker:example.com': Event(
        type: 'app.twake.chat.assistant_request',
        stateKey: '@asker:example.com',
        senderId: '@asker:example.com',
        eventId: r'$request',
        originServerTs: DateTime.fromMillisecondsSinceEpoch(2000),
        content: {'assistant_id': '@hermes:example.com', 'requested': true},
        room: room,
      ),
    };
  }

  setUp(() {
    room = MockRoom();
    states = {};
    when(room.client).thenReturn(_Me());
    when(room.encrypted).thenReturn(true);
    when(room.states).thenAnswer((_) => states);
    when(room.membership).thenReturn(Membership.join);
    when(room.pushRuleState).thenReturn(PushRuleState.notify);
  });

  group('showsMentionMarker', () {
    test('a waiting request shows the marker on a read room', () {
      askFromAnotherMember();

      expect(item.showsMentionMarker(room), isTrue);
    });

    test('no request and no mention shows no marker', () {
      expect(item.showsMentionMarker(room), isFalse);
    });

    test('an unread mention still shows the marker', () {
      when(room.highlightCount).thenReturn(1);
      when(room.notificationCount).thenReturn(1);

      expect(item.showsMentionMarker(room), isTrue);
    });

    test('a mention of an already read room shows no marker', () {
      when(room.highlightCount).thenReturn(1);

      expect(item.showsMentionMarker(room), isFalse);
    });
  });

  group('notificationColor', () {
    Future<Color?> colorOf(WidgetTester tester) async {
      Color? color;
      late ThemeData theme;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) {
              theme = Theme.of(context);
              color = item.notificationColor(context: context, room: room);
              return const SizedBox();
            },
          ),
        ),
      );
      expect(theme, isNotNull);
      return color;
    }

    testWidgets('a waiting request colours the row', (tester) async {
      askFromAnotherMember();

      final color = await colorOf(tester);

      expect(color, isNot(Colors.transparent));
      expect(color, isNotNull);
    });

    testWidgets('a quiet room stays transparent', (tester) async {
      expect(await colorOf(tester), Colors.transparent);
    });
  });
}
