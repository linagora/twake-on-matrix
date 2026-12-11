import 'package:twake_chat/config/app_config.dart';
import 'package:twake_chat/presentation/mixins/chat_list_item_mixin.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/push_off_rule_extension.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';

import '../../domain/usecase/room/send_text_message_interactor_test.mocks.dart'
    show MockClient;
import 'chat_list_item_mixin_test.mocks.dart';

class ChatListItemMixinTest with ChatListItemMixin {}

@GenerateNiceMocks([MockSpec<Room>()])
void main() {
  // This level is gated by the flag (off by default until #3609).
  late bool threadsFlagBefore;
  setUp(() {
    threadsFlagBefore = AppConfig.threadsEnabled;
    AppConfig.threadsEnabled = true;
  });
  tearDown(() => AppConfig.threadsEnabled = threadsFlagBefore);

  group('showsUnreadBadge Test', () {
    late Room room;
    late ChatListItemMixinTest chatListItemMixinTest;

    setUp(() {
      room = MockRoom();
      chatListItemMixinTest = ChatListItemMixinTest();
    });

    DateTime at(int minute) => DateTime.utc(2026, 11, 6, 10, minute);

    /// Bob's last message at 10:05; the user read the main timeline at
    /// [readAtMinute] (a threaded `main` receipt, as the app sends them).
    MockClient lastMessageFromBob({required int readAtMinute}) {
      final client = MockClient();
      when(client.userID).thenReturn('@me:example.com');
      when(
        client.roomPreviewLastEvents,
      ).thenReturn({EventTypes.Message, EventTypes.Encrypted});
      when(room.client).thenReturn(client);
      when(room.lastEvent).thenReturn(
        Event(
          type: EventTypes.Message,
          content: {'msgtype': 'm.text', 'body': 'hello'},
          eventId: r'$last',
          senderId: '@bob:example.com',
          originServerTs: at(5),
          room: room,
        ),
      );
      final read = LatestReceiptStateData(
        r'$read',
        at(readAtMinute).millisecondsSinceEpoch,
      );
      when(room.receiptState).thenReturn(
        LatestReceiptState(
          global: LatestReceiptStateForTimeline.empty(),
          mainThread: LatestReceiptStateForTimeline(
            ownPrivate: null,
            ownPublic: read,
            latestOwnReceipt: read,
            otherUsers: {},
          ),
        ),
      );
      return client;
    }

    void mobileNotificationsOff(MockClient client) {
      when(room.id).thenReturn('!room:example.com');
      when(client.globalPushRules).thenReturn(
        PushRuleSet(
          override: [
            PushRule(
              ruleId: pushOffRuleId('!room:example.com'),
              actions: [],
              default$: false,
              enabled: true,
            ),
          ],
        ),
      );
    }

    group('Test highlight message and invitation', () {
      testWidgets('WHEN group is invite\n'
          'THEN the badge should be shown\n', (WidgetTester tester) async {
        when(room.membership).thenReturn(Membership.invite);

        final shown = chatListItemMixinTest.showsUnreadBadge(room);

        expect(shown, isTrue);
      });

      testWidgets('WHEN has new message with mention\n'
          'AND highlight count is greater than zero\n'
          'AND pushRuleState is notify\n'
          'THEN the badge should be shown\n', (WidgetTester tester) async {
        when(room.pushRuleState).thenReturn(PushRuleState.notify);
        when(room.highlightCount).thenReturn(1);

        final shown = chatListItemMixinTest.showsUnreadBadge(room);

        expect(shown, isTrue);
      });

      testWidgets('WHEN has new message with mention\n'
          'AND highlight count is greater than zero\n'
          'AND pushRuleState is mentionsOnly\n'
          'THEN the badge should be shown\n', (WidgetTester tester) async {
        when(room.pushRuleState).thenReturn(PushRuleState.mentionsOnly);
        when(room.highlightCount).thenReturn(1);
        when(room.notificationCount).thenReturn(1);

        final shown = chatListItemMixinTest.showsUnreadBadge(room);

        expect(shown, isTrue);
      });
    });

    group('Test room has new message', () {
      testWidgets('WHEN notification count is zero\n'
          'AND pushRuleState is notify\n'
          'THEN the badge should be hidden\n', (WidgetTester tester) async {
        when(room.notificationCount).thenReturn(0);
        when(room.pushRuleState).thenReturn(PushRuleState.notify);

        final shown = chatListItemMixinTest.showsUnreadBadge(room);

        expect(shown, isFalse);
      });

      testWidgets('WHEN notification count is greater than zero\n'
          'AND pushRuleState is notify\n'
          'THEN the badge should be shown\n', (WidgetTester tester) async {
        when(room.notificationCount).thenReturn(5);
        when(room.pushRuleState).thenReturn(PushRuleState.notify);

        final shown = chatListItemMixinTest.showsUnreadBadge(room);

        expect(shown, isTrue);
      });

      testWidgets('WHEN notification count is greater than zero\n'
          'AND pushRuleState is mentionsOnly\n'
          'THEN the badge should be shown\n', (WidgetTester tester) async {
        when(room.notificationCount).thenReturn(5);
        when(room.pushRuleState).thenReturn(PushRuleState.mentionsOnly);

        final shown = chatListItemMixinTest.showsUnreadBadge(room);

        expect(shown, isTrue);
      });

      testWidgets('WHEN has new message \n'
          'AND pushRuleState is mentionsOnly\n'
          'THEN the badge should be shown\n', (WidgetTester tester) async {
        when(room.pushRuleState).thenReturn(PushRuleState.mentionsOnly);
        lastMessageFromBob(readAtMinute: 1);
        when(room.notificationCount).thenReturn(0);
        when(room.highlightCount).thenReturn(0);
        when(room.markedUnread).thenReturn(false);
        when(room.membership).thenReturn(Membership.join);

        final shown = chatListItemMixinTest.showsUnreadBadge(room);

        expect(shown, isTrue);
      });

      testWidgets('WHEN the last message is already read\n'
          'AND pushRuleState is mentionsOnly\n'
          'THEN the badge should be hidden\n', (WidgetTester tester) async {
        when(room.pushRuleState).thenReturn(PushRuleState.mentionsOnly);
        lastMessageFromBob(readAtMinute: 6);
        when(room.notificationCount).thenReturn(0);
        when(room.highlightCount).thenReturn(0);
        when(room.markedUnread).thenReturn(false);
        when(room.membership).thenReturn(Membership.join);

        final shown = chatListItemMixinTest.showsUnreadBadge(room);

        expect(shown, isFalse);
      });

      testWidgets('WHEN has new message but no notification count\n'
          'AND pushRuleState is notify\n'
          'THEN the badge should be hidden\n', (WidgetTester tester) async {
        when(room.pushRuleState).thenReturn(PushRuleState.notify);
        lastMessageFromBob(readAtMinute: 1);
        when(room.notificationCount).thenReturn(0);
        when(room.highlightCount).thenReturn(0);
        when(room.markedUnread).thenReturn(false);
        when(room.membership).thenReturn(Membership.join);

        final shown = chatListItemMixinTest.showsUnreadBadge(room);

        expect(shown, isFalse);
      });

      testWidgets('WHEN mobile notifications are off\n'
          'AND has new message without notification count\n'
          'AND pushRuleState is notify\n'
          'THEN the badge should be shown\n', (WidgetTester tester) async {
        when(room.pushRuleState).thenReturn(PushRuleState.notify);
        mobileNotificationsOff(lastMessageFromBob(readAtMinute: 1));
        when(room.notificationCount).thenReturn(0);
        when(room.highlightCount).thenReturn(0);
        when(room.markedUnread).thenReturn(false);
        when(room.membership).thenReturn(Membership.join);

        final shown = chatListItemMixinTest.showsUnreadBadge(room);

        expect(shown, isTrue);
      });

      testWidgets('WHEN mobile notifications are off\n'
          'AND the last message is already read\n'
          'THEN the badge should be hidden\n', (WidgetTester tester) async {
        when(room.pushRuleState).thenReturn(PushRuleState.notify);
        mobileNotificationsOff(lastMessageFromBob(readAtMinute: 6));
        when(room.notificationCount).thenReturn(0);
        when(room.highlightCount).thenReturn(0);
        when(room.markedUnread).thenReturn(false);
        when(room.membership).thenReturn(Membership.join);

        final shown = chatListItemMixinTest.showsUnreadBadge(room);

        expect(shown, isFalse);
      });

      testWidgets('WHEN mobile notifications are off\n'
          'AND has new message without notification count\n'
          'AND pushRuleState is dontNotify\n'
          'THEN the badge should be hidden\n', (WidgetTester tester) async {
        when(room.pushRuleState).thenReturn(PushRuleState.dontNotify);
        mobileNotificationsOff(lastMessageFromBob(readAtMinute: 1));
        when(room.notificationCount).thenReturn(0);
        when(room.highlightCount).thenReturn(0);
        when(room.markedUnread).thenReturn(false);
        when(room.membership).thenReturn(Membership.join);

        final shown = chatListItemMixinTest.showsUnreadBadge(room);

        expect(shown, isFalse);
      });
    });

    group('Test room is mark as unread', () {
      testWidgets('WHEN marked unread for room\n'
          'AND pushRuleState is notify\n'
          'THEN the badge should be shown\n', (WidgetTester tester) async {
        when(room.markedUnread).thenReturn(true);

        final shown = chatListItemMixinTest.showsUnreadBadge(room);

        expect(shown, isTrue);
      });

      testWidgets('WHEN marked unread for room\n'
          'AND pushRuleState is mentionsOnly\n'
          'THEN the badge should be shown\n', (WidgetTester tester) async {
        when(room.markedUnread).thenReturn(true);
        when(room.pushRuleState).thenReturn(PushRuleState.mentionsOnly);

        final shown = chatListItemMixinTest.showsUnreadBadge(room);

        expect(shown, isTrue);
      });
    });
  });
}
