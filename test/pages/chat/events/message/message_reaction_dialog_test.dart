import 'package:flutter/material.dart';
import 'package:flutter_emoji_mart/flutter_emoji_mart.dart';
import 'package:flutter_keyboard_visibility/flutter_keyboard_visibility.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:linagora_design_flutter/reaction/reaction_picker.dart';
import 'package:pull_down_button/pull_down_button.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat/events/message/message_context_menu_action.dart';
import 'package:twake_chat/pages/chat/events/message/message_reaction_dialog.dart';
import 'package:twake_chat/providers/emoji_data_provider.dart';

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
  late ValueNotifier<bool> emojiPicker;
  const pickerKey = ValueKey('EmojiPicker');

  setUp(() {
    calls = [];
    emojiPicker = ValueNotifier(false);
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

  Future<void> pumpDialog(
    WidgetTester tester, {
    List<Event>? albumEvents,
    List<MessageContextMenuAction> actions = const [],
    Widget messageWidget = const SizedBox(),
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          emojiDataProvider.overrideWith(
            (ref) => const EmojiData(categories: [], emojis: {}),
          ),
        ],
        child: const MaterialApp(
          locale: Locale('en'),
          localizationsDelegates: [
            L10n.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
          ],
          supportedLocales: L10n.supportedLocales,
          home: Scaffold(),
        ),
      ),
    );
    final dialogRoute = PageRouteBuilder<void>(
      opaque: false,
      pageBuilder: (_, _, _) => Scaffold(
        body: MessageReactionDialog(
          event: event,
          timeline: timeline,
          displayEmojiPicker: emojiPicker,
          messageWidget: messageWidget,
          emojiPickerBuilder:
              ({
                required emojiData,
                required myReaction,
                required event,
                required relatesTo,
              }) => const SizedBox(key: pickerKey, width: 326, height: 360),
          messageContextMenu: (_) => actions,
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
    );
    tester.state<NavigatorState>(find.byType(Navigator)).push(dialogRoute);
    await tester.pumpAndSettle();
  }

  Finder menuItem(WidgetTester tester, MessageContextMenuAction action) {
    final context = tester.element(find.byType(MessageReactionDialog));
    return find.widgetWithText(
      PullDownMenuItem,
      action.getTitle(context, event),
    );
  }

  final moreItem = find.widgetWithText(PullDownMenuItem, 'More');

  void expectMenuShows(
    WidgetTester tester, {
    required List<MessageContextMenuAction> shown,
    required List<MessageContextMenuAction> hidden,
  }) {
    for (final action in shown) {
      expect(menuItem(tester, action), findsOneWidget, reason: '$action');
    }
    for (final action in hidden) {
      expect(menuItem(tester, action), findsNothing, reason: '$action');
    }
  }

  const firstPageActions = [
    MessageContextMenuAction.reply,
    MessageContextMenuAction.startThread,
    MessageContextMenuAction.forward,
    MessageContextMenuAction.copy,
    MessageContextMenuAction.edit,
  ];

  const morePageActions = [
    MessageContextMenuAction.copyLink,
    MessageContextMenuAction.report,
    MessageContextMenuAction.editHistory,
    MessageContextMenuAction.select,
    MessageContextMenuAction.pin,
    MessageContextMenuAction.saveToGallery,
  ];

  const fullMenu = [
    MessageContextMenuAction.reply,
    MessageContextMenuAction.startThread,
    MessageContextMenuAction.forward,
    MessageContextMenuAction.copy,
    MessageContextMenuAction.copyLink,
    MessageContextMenuAction.report,
    MessageContextMenuAction.edit,
    MessageContextMenuAction.editHistory,
    MessageContextMenuAction.select,
    MessageContextMenuAction.pin,
    MessageContextMenuAction.saveToGallery,
    MessageContextMenuAction.delete,
  ];

  Future<void> pumpTallMessageOnPhone(
    WidgetTester tester, {
    Size size = const Size(390, 844),
    FakeViewPadding padding = const FakeViewPadding(top: 47, bottom: 34),
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    tester.view.padding = padding;
    addTearDown(tester.view.reset);
    await pumpDialog(
      tester,
      actions: fullMenu,
      messageWidget: Column(
        children: [for (var line = 0; line < 80; line++) Text('Line $line')],
      ),
    );
  }

  void expectInsideSafeArea(WidgetTester tester, Finder finder) {
    final view = tester.view;
    final safeArea = Rect.fromLTRB(
      view.padding.left,
      view.padding.top,
      view.physicalSize.width - view.padding.right,
      view.physicalSize.height - view.padding.bottom,
    );
    final rect = tester.getRect(finder);
    expect(safeArea.expandToInclude(rect), safeArea, reason: '$rect');
  }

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

  testWidgets('a full menu opens on the first page with Delete and More', (
    tester,
  ) async {
    await pumpDialog(tester, actions: fullMenu);

    expectMenuShows(
      tester,
      shown: [...firstPageActions, MessageContextMenuAction.delete],
      hidden: morePageActions,
    );
    expect(moreItem, findsOneWidget);
  });

  testWidgets('More switches between the two pages and keeps the dialog', (
    tester,
  ) async {
    await pumpDialog(tester, actions: fullMenu);

    await tester.tap(moreItem);
    await tester.pumpAndSettle();

    expect(find.byType(MessageReactionDialog), findsOneWidget);
    expectMenuShows(
      tester,
      shown: [...morePageActions, MessageContextMenuAction.delete],
      hidden: firstPageActions,
    );
    expect(moreItem, findsOneWidget);

    await tester.tap(moreItem);
    await tester.pumpAndSettle();

    expectMenuShows(
      tester,
      shown: [...firstPageActions, MessageContextMenuAction.delete],
      hidden: morePageActions,
    );
  });

  testWidgets('a menu without second-page actions has no More', (tester) async {
    const errorMenu = [
      MessageContextMenuAction.trySendAgain,
      MessageContextMenuAction.copy,
      MessageContextMenuAction.delete,
    ];
    await pumpDialog(tester, actions: errorMenu);

    expectMenuShows(tester, shown: errorMenu, hidden: const []);
    expect(moreItem, findsNothing);
    expect(find.byType(PullDownMenuDivider), findsNothing);
  });

  testWidgets('a tall message keeps the reactions and Delete on screen', (
    tester,
  ) async {
    await pumpTallMessageOnPhone(tester);

    expect(tester.takeException(), isNull);
    expectInsideSafeArea(tester, find.byType(ReactionsPicker));
    expectInsideSafeArea(
      tester,
      menuItem(tester, MessageContextMenuAction.delete),
    );
    expectInsideSafeArea(tester, moreItem);
  });

  testWidgets('a short screen keeps both menu pages inside the safe area', (
    tester,
  ) async {
    await pumpTallMessageOnPhone(
      tester,
      size: const Size(844, 390),
      padding: const FakeViewPadding(left: 47, right: 47, bottom: 21),
    );

    expect(tester.takeException(), isNull);
    expectInsideSafeArea(tester, find.byType(PullDownMenu));
    expect(
      tester
          .getSize(find.byKey(const ValueKey('MessagePreviewBubbleClip')))
          .height,
      greaterThanOrEqualTo(80),
    );

    await tester.ensureVisible(moreItem);
    await tester.pumpAndSettle();
    await tester.tap(moreItem);
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expectMenuShows(
      tester,
      shown: [...morePageActions, MessageContextMenuAction.delete],
      hidden: firstPageActions,
    );
    expectInsideSafeArea(tester, find.byType(PullDownMenu));
  });

  testWidgets('the emoji picker fits a short safe area', (tester) async {
    await pumpTallMessageOnPhone(
      tester,
      size: const Size(390, 320),
      padding: FakeViewPadding.zero,
    );

    emojiPicker.value = true;
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expectInsideSafeArea(tester, find.byKey(pickerKey));
  });

  testWidgets('a tall message lays out while the keyboard is open', (
    tester,
  ) async {
    KeyboardVisibilityTesting.setVisibilityForTesting(true);
    addTearDown(() => KeyboardVisibilityTesting.setVisibilityForTesting(false));

    await pumpTallMessageOnPhone(tester);

    expect(tester.takeException(), isNull);
    expectInsideSafeArea(
      tester,
      menuItem(tester, MessageContextMenuAction.delete),
    );
  });

  ClipRRect previewClip(WidgetTester tester) => tester.widget<ClipRRect>(
    find.byKey(const ValueKey('MessagePreviewBubbleClip')),
  );

  double previewScrollOffset(WidgetTester tester) => tester
      .state<ScrollableState>(
        find
            .descendant(
              of: find.byKey(const ValueKey('MessagePreviewBubbleClip')),
              matching: find.byType(Scrollable),
            )
            .first,
      )
      .position
      .pixels;

  testWidgets('a short message preview is not clipped', (tester) async {
    await pumpDialog(tester, actions: fullMenu);

    expect(previewClip(tester).clipBehavior, Clip.none);
  });

  testWidgets('a tall message scrolls inside the bubble corners', (
    tester,
  ) async {
    await pumpTallMessageOnPhone(tester);

    expect(previewClip(tester).borderRadius, BubbleRadius.all);
    expect(previewClip(tester).clipBehavior, Clip.antiAlias);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('MessagePreviewBubbleClip')),
        matching: find.byType(ShaderMask),
      ),
      findsNothing,
    );

    final before = previewScrollOffset(tester);
    await tester.drag(
      find.byKey(const ValueKey('MessagePreviewBubbleClip')),
      const Offset(0, -10000),
    );
    await tester.pumpAndSettle();

    expect(previewScrollOffset(tester), greaterThan(before));
    expect(previewClip(tester).borderRadius, BubbleRadius.all);
  });

  group('the button opening the full emoji picker', () {
    testWidgets('is named for screen readers and activates the picker', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await pumpDialog(tester);

      final more = find.bySemanticsLabel('More reactions');
      expect(more, findsOneWidget);
      expect(
        tester.getSemantics(more),
        isSemantics(
          label: 'More reactions',
          isButton: true,
          hasTapAction: true,
        ),
      );

      await tester.tap(more);
      await tester.pumpAndSettle();

      expect(emojiPicker.value, isTrue);
      expect(find.byKey(pickerKey), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('is at least 48 by 48', (tester) async {
      final semantics = tester.ensureSemantics();
      await pumpDialog(tester);

      final size = tester.getSize(find.bySemanticsLabel('More reactions'));
      expect(size.width, greaterThanOrEqualTo(48));
      expect(size.height, greaterThanOrEqualTo(48));
      semantics.dispose();
    });
  });
}
