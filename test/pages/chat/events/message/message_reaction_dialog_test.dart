import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:pull_down_button/pull_down_button.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat/events/message/message_context_menu_action.dart';
import 'package:twake_chat/pages/chat/events/message/message_reaction_dialog.dart';

import 'message_reaction_dialog_test.mocks.dart';

@GenerateNiceMocks([
  MockSpec<Client>(),
  MockSpec<Room>(),
  MockSpec<Event>(),
  MockSpec<Timeline>(),
])
void main() {
  const myUserId = '@me:localhost';
  late List<String> calls;
  late MockEvent event;
  late MockEvent myReaction;
  late MockTimeline timeline;

  setUp(() {
    calls = [];
    final client = MockClient();
    final room = MockRoom();
    event = MockEvent();
    myReaction = MockEvent();
    timeline = MockTimeline();

    when(client.userID).thenReturn(myUserId);
    when(room.client).thenReturn(client);
    when(event.room).thenReturn(room);
    when(event.senderId).thenReturn('@other:localhost');
    when(myReaction.room).thenReturn(room);
    when(myReaction.senderId).thenReturn(myUserId);
    when(myReaction.type).thenReturn(EventTypes.Reaction);
    when(myReaction.content).thenReturn({
      'm.relates_to': {
        'rel_type': RelationshipTypes.reaction,
        'event_id': r'$message',
        'key': '👍',
      },
    });
    when(myReaction.redactEvent()).thenAnswer((_) async {
      calls.add('redact');
      return null;
    });
    when(
      event.aggregatedEvents(timeline, RelationshipTypes.reaction),
    ).thenReturn({myReaction});
  });

  Future<void> pumpDialog(WidgetTester tester, {List<Event>? albumEvents}) =>
      tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MessageReactionDialog(
              event: event,
              timeline: timeline,
              displayEmojiPicker: ValueNotifier(false),
              messageWidget: const SizedBox(),
              emojiPickerBuilder:
                  ({
                    required emojiData,
                    required myReaction,
                    required event,
                    required relatesTo,
                  }) => const SizedBox(),
              messageContextMenu: (_) => [],
              themeContextMenu: (_) => const PullDownMenuItemTheme(),
              iconContextMenu: (_, _) => null,
              dialogSafeAreaKey: GlobalKey(),
              albumEvents: albumEvents,
              onToggleEmojiReaction: (emoji, targetEvent) async {
                expect(targetEvent, same(event));
                calls.add('toggle $emoji');
              },
            ),
          ),
        ),
      );

  testWidgets('hands another reaction to the toggle callback', (tester) async {
    await pumpDialog(tester);

    await tester.tap(find.text('😂'));
    await tester.pump();

    expect(calls, ['toggle 😂']);
  });

  testWidgets('hands the current reaction to the toggle callback', (
    tester,
  ) async {
    await pumpDialog(tester);

    await tester.tap(find.text('👍'));
    await tester.pump();

    expect(calls, ['toggle 👍']);
  });

  testWidgets('marks my reaction on any image of an album', (tester) async {
    final second = MockEvent();
    when(
      event.aggregatedEvents(timeline, RelationshipTypes.reaction),
    ).thenReturn({});
    when(
      second.aggregatedEvents(timeline, RelationshipTypes.reaction),
    ).thenReturn({myReaction});

    await pumpDialog(tester, albumEvents: [event, second]);

    final row = tester.widget<ReactionsDialogWidget>(
      find.byType(ReactionsDialogWidget),
    );
    expect(row.myEmojiReacted, '👍');
  });

  group('on an iPhone with a home indicator', () {
    const screen = Size(393, 852);
    const topInset = 47.0;
    const bottomInset = 34.0;
    const dialogKey = Key('dialog-safe-area');

    Future<void> pumpLongMenu(WidgetTester tester) async {
      final view = tester.view;
      view.physicalSize = screen * 3;
      view.devicePixelRatio = 3;
      view.padding = const FakeViewPadding(
        top: topInset * 3,
        bottom: bottomInset * 3,
      );
      view.viewPadding = const FakeViewPadding(
        top: topInset * 3,
        bottom: bottomInset * 3,
      );
      addTearDown(view.reset);

      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: L10n.localizationsDelegates,
          supportedLocales: L10n.supportedLocales,
          home: Scaffold(
            body: MessageReactionDialog(
              event: event,
              timeline: timeline,
              displayEmojiPicker: ValueNotifier(false),
              messageWidget: const SizedBox(height: 300),
              emojiPickerBuilder:
                  ({
                    required emojiData,
                    required myReaction,
                    required event,
                    required relatesTo,
                  }) => const SizedBox(),
              // Message + reactions + this menu are taller than the screen.
              messageContextMenu: (_) => const [
                MessageContextMenuAction.reply,
                MessageContextMenuAction.startThread,
                MessageContextMenuAction.forward,
                MessageContextMenuAction.copy,
                MessageContextMenuAction.copyLink,
                MessageContextMenuAction.report,
                MessageContextMenuAction.edit,
                MessageContextMenuAction.select,
                MessageContextMenuAction.saveToDownload,
                MessageContextMenuAction.saveToGallery,
                MessageContextMenuAction.trySendAgain,
                MessageContextMenuAction.delete,
              ],
              themeContextMenu: (_) => const PullDownMenuItemTheme(),
              iconContextMenu: (_, _) => null,
              dialogSafeAreaKey: dialogKey,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    // The scroll view holding the whole dialog (message, reactions, menu).
    Finder dialogScrollable() => find
        .ancestor(
          of: find.byType(ReactionsDialogWidget),
          matching: find.byType(Scrollable),
        )
        .first;

    testWidgets('the menu scrolls down to the bottom edge of the screen', (
      tester,
    ) async {
      await pumpLongMenu(tester);

      expect(find.byKey(dialogKey), findsOneWidget);
      expect(tester.getRect(dialogScrollable()).bottom, screen.height);
    });

    testWidgets('the last menu item is reachable above the home indicator', (
      tester,
    ) async {
      await pumpLongMenu(tester);

      await tester.drag(dialogScrollable(), const Offset(0, -3000));
      await tester.pumpAndSettle();

      final lastItem = tester.getRect(find.text('Delete'));
      expect(lastItem.top, greaterThanOrEqualTo(topInset));
      expect(lastItem.bottom, lessThanOrEqualTo(screen.height - bottomInset));
    });
  });
}
