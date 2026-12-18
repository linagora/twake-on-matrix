import 'package:twake_chat/config/localizations/localization_service.dart';
import 'package:twake_chat/config/feed_config.dart';
import 'package:twake_chat/config/themes.dart';
import 'package:twake_chat/domain/model/room/room_preview_result.dart';
import 'package:twake_chat/generated/assets.gen.dart';
import 'package:twake_chat/pages/chat/seen_by_row.dart';
import 'package:twake_chat/pages/chat_list/chat_list_item.dart';
import 'package:twake_chat/pages/chat_list/chat_list_item_style.dart';
import 'package:twake_chat/pages/chat_list/chat_list_row_divider.dart';
import 'package:twake_chat/presentation/model/chat_list/room_list_row.dart';
import 'package:twake_chat/presentation/model/chat_list/space_row_data.dart';
import 'package:twake_chat/utils/custom_scroll_behaviour.dart';
import 'package:twake_chat/utils/date_time_extension.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:twake_chat/widgets/avatar/avatar_with_kind_badge.dart';
import 'package:twake_chat/widgets/avatar/avatar.dart';
import 'package:twake_chat/widgets/avatar/ghost_avatar.dart';
import 'package:twake_chat/widgets/avatar/person_presence_badge.dart';
import 'package:twake_chat/domain/presence/entities/person_presence.dart';
import 'package:twake_chat/providers/person_presence_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:twake_chat/widgets/theme_builder.dart';
import 'package:twake_chat/widgets/twake_components/unread_count_badge.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_localized_locales/flutter_localized_locales.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart'
    show LinagoraTextThemeExtension, TwakeUiColors;
import 'package:matrix/matrix.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';

import '../../utils/app_theme.dart';
import 'chat_list_item_test.mocks.dart';

MockRoom buildRoom({required String name, String id = '!room:server.tld'}) {
  final room = MockRoom();
  final client = MockClient();
  when(client.userID).thenReturn('@me:server.tld');
  when(room.client).thenReturn(client);
  when(room.id).thenReturn(id);
  when(room.name).thenReturn(name);
  when(room.membership).thenReturn(Membership.join);
  when(room.isDirectChat).thenReturn(true);
  when(room.encrypted).thenReturn(false);
  when(room.isFavourite).thenReturn(false);
  when(room.pushRuleState).thenReturn(PushRuleState.notify);
  when(room.isUnreadOrInvited).thenReturn(false);
  when(room.hasNewMessages).thenReturn(false);
  when(room.notificationCount).thenReturn(0);
  when(room.lastEvent).thenReturn(null);
  when(room.latestEventReceivedTime).thenReturn(DateTime(2020, 1, 1));
  when(
    room.getLocalizedDisplayname(any),
  ).thenReturn(name.isEmpty ? 'Resolved Hero Name' : name);
  when(room.summary).thenReturn(RoomSummary.fromJson({}));
  when(room.loadHeroUsers()).thenAnswer((_) async => <User>[]);
  return room;
}

class _FakeUser extends Fake implements User {}

/// [child] in the app's theme, under a provider scope (the display
/// preferences of the device are read through Riverpod).
Widget wrap(Widget child, {Brightness brightness = Brightness.light}) {
  return ProviderScope(child: _themed(child, brightness));
}

Widget _themed(Widget child, [Brightness brightness = Brightness.light]) {
  return ThemeBuilder(
    builder: (context, themeMode) => MaterialApp(
      locale: const Locale('en'),
      scrollBehavior: CustomScrollBehavior(),
      localizationsDelegates: const [
        LocaleNamesLocalizationsDelegate(),
        L10n.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ],
      supportedLocales: LocalizationService.supportedLocales,
      theme: TwakeThemes.buildTheme(context, brightness),
      home: Scaffold(body: child),
    ),
  );
}

/// The style [text] is painted with, alone or inside a longer text.
TextStyle? _paintedStyleOf(WidgetTester tester, String text) {
  TextStyle? found;
  for (final rich in tester.widgetList<RichText>(find.byType(RichText))) {
    found = _styleIn(rich.text, null, text) ?? found;
  }
  return found;
}

/// The style of the last span of [span] whose text holds [text].
TextStyle? _styleIn(InlineSpan span, TextStyle? inherited, String text) {
  if (span is! TextSpan) return null;
  final style = inherited?.merge(span.style) ?? span.style;
  final own = (span.text?.contains(text) ?? false) ? style : null;
  final children = span.children ?? const <InlineSpan>[];
  return children
          .map((child) => _styleIn(child, style, text))
          .lastWhere((found) => found != null, orElse: () => null) ??
      own;
}

const _downChevrons = [
  Icons.expand_more,
  Icons.expand_more_rounded,
  Icons.expand_more_outlined,
  Icons.keyboard_arrow_down,
  Icons.keyboard_arrow_down_rounded,
  Icons.keyboard_arrow_down_outlined,
];
const _upChevrons = [
  Icons.expand_less,
  Icons.expand_less_rounded,
  Icons.expand_less_outlined,
  Icons.keyboard_arrow_up,
  Icons.keyboard_arrow_up_rounded,
  Icons.keyboard_arrow_up_outlined,
];
const _sideChevrons = [
  Icons.chevron_right,
  Icons.chevron_left,
  Icons.arrow_drop_down,
  Icons.arrow_drop_up,
  Icons.arrow_right,
];
const _chevrons = [..._downChevrons, ..._upChevrons, ..._sideChevrons];

/// Every chevron on screen.
List<IconData?> _chevronsShown(WidgetTester tester) => tester
    .widgetList<Icon>(find.byType(Icon))
    .map((icon) => icon.icon)
    .where(_chevrons.contains)
    .toList();

@GenerateNiceMocks([MockSpec<Room>(), MockSpec<Client>()])
void main() {
  setUpAll(() {
    final getIt = GetIt.instance;
    if (!getIt.isRegistered<ResponsiveUtils>()) {
      getIt.registerSingleton(ResponsiveUtils());
    }
  });

  testWidgets('loads hero users to resolve the name of a nameless room', (
    tester,
  ) async {
    final room = buildRoom(name: '');

    await tester.pumpWidget(wrap(ChatListItem(room)));
    await tester.pump();

    verify(room.loadHeroUsers()).called(greaterThanOrEqualTo(1));
  });

  testWidgets('does not load hero users when the room already has a name', (
    tester,
  ) async {
    final room = buildRoom(name: 'Project Apollo');

    await tester.pumpWidget(wrap(ChatListItem(room)));
    await tester.pump();

    verifyNever(room.loadHeroUsers());
  });

  testWidgets('loads hero users once when the same row rebuilds', (
    tester,
  ) async {
    final room = buildRoom(name: '');

    await tester.pumpWidget(wrap(ChatListItem(room)));
    await tester.pump();
    await tester.pumpWidget(wrap(ChatListItem(room, activeChat: true)));
    await tester.pump();

    verify(room.loadHeroUsers()).called(1);
  });

  testWidgets('loads hero users again when the heroes of the room change', (
    tester,
  ) async {
    final room = buildRoom(name: '');
    when(room.summary).thenReturn(
      RoomSummary.fromJson({
        'm.heroes': ['@alice:server.tld'],
      }),
    );

    await tester.pumpWidget(wrap(ChatListItem(room)));
    await tester.pump();
    // A sync replaces the summary of the room with a new one.
    when(room.summary).thenReturn(
      RoomSummary.fromJson({
        'm.heroes': ['@bob:server.tld'],
      }),
    );
    await tester.pumpWidget(wrap(ChatListItem(room, activeChat: true)));
    await tester.pump();

    verify(room.loadHeroUsers()).called(2);
  });

  testWidgets('loads hero users again when the membership changes', (
    tester,
  ) async {
    final room = buildRoom(name: '');
    when(room.membership).thenReturn(Membership.invite);

    await tester.pumpWidget(wrap(ChatListItem(room)));
    await tester.pump();
    when(room.membership).thenReturn(Membership.join);
    await tester.pumpWidget(wrap(ChatListItem(room, activeChat: true)));
    await tester.pump();

    verify(room.loadHeroUsers()).called(2);
  });

  testWidgets('loads the peer when the display name adds it to empty heroes', (
    tester,
  ) async {
    final room = buildRoom(name: '');
    final summary = RoomSummary.fromJson({'m.heroes': <String>[]});
    when(room.summary).thenReturn(summary);
    // As the SDK does: an empty hero list gets the DM peer added in place.
    when(room.getLocalizedDisplayname(any)).thenAnswer((_) {
      final heroes = summary.mHeroes!;
      if (heroes.isEmpty) heroes.add('@peer:server.tld');
      return 'Peer';
    });

    await tester.pumpWidget(wrap(ChatListItem(room)));
    await tester.pump();
    await tester.pumpWidget(wrap(ChatListItem(room, activeChat: true)));
    await tester.pump();

    verify(room.loadHeroUsers()).called(2);
  });

  SpaceRowData spaceData({
    SpaceFold fold = SpaceFold.none,
    int roomCount = 0,
    int unreadCount = 0,
    VoidCallback? onToggleFold,
  }) => SpaceRowData(
    fold: fold,
    roomCount: roomCount,
    unreadCount: unreadCount,
    onToggleFold: onToggleFold ?? () {},
  );

  testWidgets('says an invited space is an invitation', (tester) async {
    final room = buildRoom(name: 'Team');
    when(room.membership).thenReturn(Membership.invite);

    await tester.pumpWidget(wrap(ChatListItem(room, space: spaceData())));
    await tester.pump();

    expect(find.text('Invited'), findsOneWidget);
  });

  testWidgets('says nothing of invitation on a joined space', (tester) async {
    final room = buildRoom(name: 'Team');

    await tester.pumpWidget(wrap(ChatListItem(room, space: spaceData())));
    await tester.pump();

    expect(find.text('Invited'), findsNothing);
  });

  for (final (mode, brightness, tokens) in [
    ('light', Brightness.light, TwakeUiColors.light),
    ('dark', Brightness.dark, TwakeUiColors.dark),
  ]) {
    testWidgets('shows the seen status computed with the preview, in $mode '
        'primary', (tester) async {
      final room = buildRoom(name: 'Project Apollo');
      when(room.receiptState).thenReturn(LatestReceiptState.empty());
      when(room.typingUsers).thenReturn([]);
      final event = Event(
        eventId: r'$own',
        senderId: '@me:server.tld',
        type: EventTypes.Message,
        content: {'msgtype': 'm.text', 'body': 'hello'},
        originServerTs: DateTime(2020, 1, 1),
        status: EventStatus.synced,
        room: room,
      );

      await tester.pumpWidget(
        wrap(
          ChatListItem(
            room,
            previewResult: RoomPreviewFound(event, seenByUsers: [_FakeUser()]),
          ),
          brightness: brightness,
        ),
      );
      await tester.pumpAndSettle();

      final icon = tester.widget<Icon>(
        find.descendant(
          of: find.byType(SeenByRow),
          matching: find.byType(Icon),
        ),
      );
      expect(icon.color, tokens.primary.main);
    });
  }

  group('space row', () {
    MockRoom buildSpace({String name = 'Team'}) {
      final room = buildRoom(name: name, id: '!space:server.tld');
      when(room.isDirectChat).thenReturn(false);
      when(room.isSpace).thenReturn(true);
      return room;
    }

    Future<void> pumpSpace(
      WidgetTester tester,
      SpaceRowData space, {
      MockRoom? room,
      Brightness brightness = Brightness.light,
    }) async {
      await tester.pumpWidget(
        wrap(
          ChatListItem(room ?? buildSpace(), space: space),
          brightness: brightness,
        ),
      );
      await tester.pump();
    }

    Finder says(String text) => find.textContaining(text, findRichText: true);

    testWidgets('a space with nothing unread says how many rooms it holds', (
      tester,
    ) async {
      await pumpSpace(tester, spaceData(fold: SpaceFold.folded, roomCount: 4));

      expect(says('4 rooms'), findsOneWidget);
      expect(says('unread'), findsNothing);
      expect(says('·'), findsNothing);
    });

    testWidgets('a space with one room says « 1 room »', (tester) async {
      await pumpSpace(tester, spaceData(fold: SpaceFold.folded, roomCount: 1));

      expect(says('1 room'), findsOneWidget);
      expect(says('1 rooms'), findsNothing);
    });

    testWidgets('a space with unread messages says « 4 rooms · 2 unread »', (
      tester,
    ) async {
      await pumpSpace(
        tester,
        spaceData(fold: SpaceFold.folded, roomCount: 4, unreadCount: 2),
      );

      expect(says('4 rooms'), findsOneWidget);
      expect(says('·'), findsOneWidget);
      expect(says('2 unread'), findsOneWidget);
    });

    for (final (mode, brightness, tokens) in [
      ('light', Brightness.light, TwakeUiColors.light),
      ('dark', Brightness.dark, TwakeUiColors.dark),
    ]) {
      testWidgets('only the unread part is in the $mode primary colour, '
          'same weight', (tester) async {
        await pumpSpace(
          tester,
          spaceData(fold: SpaceFold.folded, roomCount: 4, unreadCount: 2),
          brightness: brightness,
        );

        final primary = tokens.primary.main;
        final unread = _paintedStyleOf(tester, '2 unread');
        final rooms = _paintedStyleOf(tester, '4 rooms');
        expect(rooms, isNotNull);
        expect(unread?.color, primary);
        expect(rooms?.color, isNot(primary));
        expect(unread?.fontWeight, rooms?.fontWeight);
      });
    }

    for (final (mode, brightness, tokens) in [
      ('light', Brightness.light, TwakeUiColors.light),
      ('dark', Brightness.dark, TwakeUiColors.dark),
    ]) {
      testWidgets('the summary is in the secondary text colour of the $mode '
          'theme, in the body size of the other rows', (tester) async {
        final theme = await appThemeOf(tester, brightness);
        await pumpSpace(
          tester,
          spaceData(fold: SpaceFold.folded, roomCount: 4),
          brightness: brightness,
        );

        final rooms = _paintedStyleOf(tester, '4 rooms');
        expect(rooms?.color, tokens.text.secondary);
        expect(rooms?.fontWeight, theme.textTheme.bodyMedium?.fontWeight);
        expect(rooms?.fontSize, theme.textTheme.bodyMedium?.fontSize);
      });

      testWidgets('the name of a space is in the primary text colour of the '
          '$mode theme, in the title size of the other rows', (tester) async {
        final theme = await appThemeOf(tester, brightness);
        await pumpSpace(
          tester,
          spaceData(fold: SpaceFold.folded, roomCount: 4),
          brightness: brightness,
        );

        final title = theme
            .extension<LinagoraTextThemeExtension>()!
            .bodyMedium2;
        final name = _paintedStyleOf(tester, 'Team');
        expect(name?.color, tokens.text.primary);
        expect(name?.fontWeight, title.fontWeight);
        expect(name?.fontSize, title.fontSize);
      });
    }

    testWidgets('a pinned space shows its pin just after its name, with the '
        'gap of the read icon', (tester) async {
      final room = buildSpace();
      when(room.isFavourite).thenReturn(true);

      await pumpSpace(tester, spaceData(roomCount: 4), room: room);

      final pin = find.byIcon(Icons.push_pin_outlined);
      expect(pin, findsOneWidget);
      expect(
        tester.getTopLeft(pin).dx - tester.getTopRight(find.text('Team')).dx,
        ChatListItemStyle.readIconGap,
      );
    });

    testWidgets('a sub-space row is lower than a top space row', (
      tester,
    ) async {
      await tester.pumpWidget(
        wrap(
          Column(
            children: [
              ChatListItem(buildSpace(), space: spaceData()),
              ChatListItem(
                buildSpace(name: 'Sub'),
                space: spaceData(),
                depth: 1,
              ),
            ],
          ),
        ),
      );
      await tester.pump();

      final rows = find.byType(ChatListItem);
      final top = tester.getSize(rows.at(0)).height;
      final sub = tester.getSize(rows.at(1)).height;
      expect(sub, lessThan(top));
    });

    testWidgets('the summary sits under the name', (tester) async {
      await pumpSpace(tester, spaceData(fold: SpaceFold.folded, roomCount: 4));

      expect(says('4 rooms'), findsOneWidget);
      expect(
        tester.getTopLeft(says('4 rooms')).dy,
        greaterThan(tester.getTopLeft(find.text('Team')).dy),
      );
    });

    testWidgets('a space shows no date', (tester) async {
      await pumpSpace(tester, spaceData(fold: SpaceFold.folded, roomCount: 4));

      final date = DateTime(
        2020,
        1,
        1,
      ).localizedTimeShort(tester.element(find.byType(ChatListItem)));
      expect(date, isNotEmpty);
      expect(says(date), findsNothing);
    });

    testWidgets('a muted space shows no mute icon', (tester) async {
      final room = buildSpace();
      when(room.pushRuleState).thenReturn(PushRuleState.dontNotify);

      await pumpSpace(
        tester,
        spaceData(fold: SpaceFold.folded, roomCount: 4),
        room: room,
      );

      expect(find.byIcon(Icons.volume_off_outlined), findsNothing);
      expect(find.byIcon(Icons.volume_off), findsNothing);
      expect(find.byIcon(Icons.notifications_off_outlined), findsNothing);
    });

    testWidgets('a space with unread messages shows no badge', (tester) async {
      await pumpSpace(
        tester,
        spaceData(fold: SpaceFold.folded, roomCount: 4, unreadCount: 28),
      );

      expect(find.byType(UnreadCountBadge), findsNothing);
      expect(find.text('28'), findsNothing);
      expect(find.text('@'), findsNothing);
      expect(
        find.byWidgetPredicate(
          (widget) =>
              widget is Semantics &&
              widget.properties.label == 'You were mentioned',
        ),
        findsNothing,
      );
    });

    testWidgets('a space row holds no « + » button', (tester) async {
      await pumpSpace(tester, spaceData(fold: SpaceFold.open, roomCount: 4));

      expect(find.byIcon(Icons.add), findsNothing);
      expect(find.byTooltip('Add subspace to Team'), findsNothing);
    });

    testWidgets('a closed space ends with one chevron down that shows its '
        'rooms', (tester) async {
      await pumpSpace(
        tester,
        spaceData(fold: SpaceFold.folded, roomCount: 4, unreadCount: 2),
      );

      expect(find.byTooltip('Show the rooms of Team'), findsOneWidget);
      final chevrons = _chevronsShown(tester);
      expect(chevrons, hasLength(1));
      expect(_downChevrons, contains(chevrons.single));
      expect(
        tester.getCenter(find.byTooltip('Show the rooms of Team')).dx,
        greaterThan(tester.getTopRight(says('4 rooms')).dx),
      );
    });

    testWidgets('an open space ends with one chevron up that hides its '
        'rooms', (tester) async {
      await pumpSpace(tester, spaceData(fold: SpaceFold.open, roomCount: 4));

      expect(find.byTooltip('Hide the rooms of Team'), findsOneWidget);
      final chevrons = _chevronsShown(tester);
      expect(chevrons, hasLength(1));
      expect(_upChevrons, contains(chevrons.single));
    });

    for (final (fold, tooltip) in [
      (SpaceFold.folded, 'Show the rooms of Team'),
      (SpaceFold.open, 'Hide the rooms of Team'),
    ]) {
      testWidgets('a tap on the chevron of a ${fold.name} space toggles the '
          'fold', (tester) async {
        var toggled = 0;
        await pumpSpace(
          tester,
          spaceData(fold: fold, roomCount: 4, onToggleFold: () => toggled++),
        );

        await tester.tap(find.byTooltip(tooltip));

        expect(toggled, 1);
      });
    }

    testWidgets('the avatar of a space carries the space kind badge', (
      tester,
    ) async {
      await pumpSpace(tester, spaceData(roomCount: 4));

      final avatar = tester.widget<AvatarWithKindBadge>(
        find.byType(AvatarWithKindBadge),
      );
      expect(avatar.badge, AvatarKindBadge.space);
    });
  });

  group('mention badge', () {
    MockRoom unreadRoomWithMention({
      PushRuleState pushRuleState = PushRuleState.notify,
    }) {
      final room = buildRoom(name: 'Project Apollo');
      when(room.isDirectChat).thenReturn(false);
      when(room.receiptState).thenReturn(LatestReceiptState.empty());
      when(room.typingUsers).thenReturn([]);
      when(room.pushRuleState).thenReturn(pushRuleState);
      when(room.isUnreadOrInvited).thenReturn(true);
      when(room.hasNewMessages).thenReturn(true);
      when(room.highlightCount).thenReturn(1);
      when(room.notificationCount).thenReturn(3);
      return room;
    }

    Event plainMessageFromOther(Room room) => Event(
      eventId: r'$other',
      senderId: '@bob:server.tld',
      type: EventTypes.Message,
      content: {'msgtype': 'm.text', 'body': 'not a mention'},
      originServerTs: DateTime(2020, 1, 1),
      status: EventStatus.synced,
      room: room,
    );

    Color? badgeColor(WidgetTester tester, Finder child) {
      final box = tester.widget<DecoratedBox>(
        find.ancestor(of: child, matching: find.byType(DecoratedBox)).first,
      );
      return (box.decoration as BoxDecoration).color;
    }

    testWidgets('build_whenMentionIsNotTheLastMessage_showsTheAt', (
      tester,
    ) async {
      // Arrange
      final room = unreadRoomWithMention();

      // Act
      await tester.pumpWidget(
        wrap(
          ChatListItem(
            room,
            previewResult: RoomPreviewFound(plainMessageFromOther(room)),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Assert
      expect(find.text('@'), findsOneWidget);
      expect(find.text('3'), findsOneWidget);
    });

    for (final brightness in Brightness.values) {
      final mode = brightness.name;

      testWidgets('build_whenMention_paintsTheAtAndTheCounterRed_$mode', (
        tester,
      ) async {
        // Arrange
        final room = unreadRoomWithMention();

        // Act
        await tester.pumpWidget(
          wrap(
            ChatListItem(
              room,
              previewResult: RoomPreviewFound(plainMessageFromOther(room)),
            ),
            brightness: brightness,
          ),
        );
        await tester.pumpAndSettle();

        // Assert
        final scheme = Theme.of(tester.element(find.text('@'))).colorScheme;
        expect(badgeColor(tester, find.text('@')), scheme.error);
        expect(badgeColor(tester, find.text('3')), scheme.error);
        expect(_paintedStyleOf(tester, '@')?.color, scheme.onError);
      });

      testWidgets('build_whenPlainUnreadCount_paintsTheCounterPrimary_$mode', (
        tester,
      ) async {
        // Arrange
        final room = unreadRoomWithMention();
        when(room.highlightCount).thenReturn(0);
        when(room.notificationCount).thenReturn(3);

        // Act
        await tester.pumpWidget(
          wrap(
            ChatListItem(
              room,
              previewResult: RoomPreviewFound(plainMessageFromOther(room)),
            ),
            brightness: brightness,
          ),
        );
        await tester.pumpAndSettle();

        // Assert
        final scheme = Theme.of(tester.element(find.text('3'))).colorScheme;
        expect(badgeColor(tester, find.text('3')), scheme.primary);
        expect(_paintedStyleOf(tester, '3')?.color, scheme.onPrimary);
      });
    }

    for (final (mode, brightness, tokens) in [
      ('light', Brightness.light, TwakeUiColors.light),
      ('dark', Brightness.dark, TwakeUiColors.dark),
    ]) {
      testWidgets('build_whenMutedWithMention_greysTheAtAndTheCounter_$mode', (
        tester,
      ) async {
        // Arrange
        final room = unreadRoomWithMention(
          pushRuleState: PushRuleState.mentionsOnly,
        );

        // Act
        await tester.pumpWidget(
          wrap(
            ChatListItem(
              room,
              previewResult: RoomPreviewFound(plainMessageFromOther(room)),
            ),
            brightness: brightness,
          ),
        );
        await tester.pumpAndSettle();

        // Assert
        final grey = tokens.action.disabledBackground;
        expect(badgeColor(tester, find.text('@')), grey);
        expect(badgeColor(tester, find.text('3')), grey);
      });
    }
  });

  group('kind badge', () {
    void makeFeed(MockRoom room, {String type = FeedConfig.roomType}) {
      when(room.getState(EventTypes.RoomCreate)).thenReturn(
        StrippedStateEvent(
          type: EventTypes.RoomCreate,
          content: {'type': type},
          senderId: '@owner:server.tld',
          stateKey: '',
        ),
      );
    }

    AvatarKindBadge? shownBadge(WidgetTester tester) {
      final finder = find.byType(AvatarWithKindBadge);
      if (finder.evaluate().isEmpty) return null;
      return tester.widget<AvatarWithKindBadge>(finder).badge;
    }

    testWidgets('build_whenDirectChat_showsNoBadge', (tester) async {
      // Arrange
      final room = buildRoom(name: 'Alice');

      // Act
      await tester.pumpWidget(wrap(ChatListItem(room)));
      await tester.pump();

      // Assert
      expect(shownBadge(tester), isNull);
    });

    testWidgets('build_whenSpace_keepsTheBadgeAboveTheDivider', (tester) async {
      // Arrange
      final room = buildRoom(name: 'Team');
      when(room.isDirectChat).thenReturn(false);
      when(room.isSpace).thenReturn(true);

      // Act
      await tester.pumpWidget(wrap(ChatListItem(room, space: spaceData())));
      await tester.pump();

      // Assert
      final line = tester.getRect(
        find.descendant(
          of: find.byType(ChatListRowDivider),
          matching: find.byType(ColoredBox),
        ),
      );
      final badge = tester.getRect(
        find.descendant(
          of: find.byType(AvatarWithKindBadge),
          matching: find.byType(Icon),
        ),
      );
      expect(badge.bottom, lessThanOrEqualTo(line.top));
    });

    testWidgets('build_whenSpace_matchesTheRoomAvatarAndRowSize', (
      tester,
    ) async {
      // Arrange
      final space = buildRoom(name: 'Team', id: '!space:server.tld');
      when(space.isDirectChat).thenReturn(false);
      when(space.isSpace).thenReturn(true);
      final room = buildRoom(name: 'General');
      when(room.isDirectChat).thenReturn(false);

      // Act
      await tester.pumpWidget(
        wrap(
          Column(
            children: [
              ChatListItem(space, space: spaceData()),
              ChatListItem(room),
            ],
          ),
        ),
      );
      await tester.pump();

      // Assert
      final avatars = find.byType(AvatarWithKindBadge);
      final rows = find.byType(ChatListItem);
      expect(tester.getSize(avatars.at(0)), tester.getSize(avatars.at(1)));
      expect(
        tester.getSize(rows.at(0)).height,
        tester.getSize(rows.at(1)).height,
      );
    });

    testWidgets('build_whenSpace_alignsTheTitleWithTheRooms', (tester) async {
      // Arrange
      final space = buildRoom(name: 'Team', id: '!space:server.tld');
      when(space.isDirectChat).thenReturn(false);
      when(space.isSpace).thenReturn(true);
      final room = buildRoom(name: 'General');
      when(room.isDirectChat).thenReturn(false);

      // Act
      await tester.pumpWidget(
        wrap(
          Column(
            children: [
              ChatListItem(space, space: spaceData()),
              ChatListItem(room),
            ],
          ),
        ),
      );
      await tester.pump();

      // Assert
      expect(
        tester.getTopLeft(find.text('Team')).dx,
        tester.getTopLeft(find.text('General')).dx,
      );
    });

    for (final (description, joinRules, isFeed, badge) in [
      ('UnknownJoinRule', null, false, AvatarKindBadge.people),
      ('InviteOnlyGroup', JoinRules.invite, false, AvatarKindBadge.people),
      ('PublicGroup', JoinRules.public, false, AvatarKindBadge.public),
      ('PublicFeed', JoinRules.public, true, AvatarKindBadge.broadcast),
      ('PrivateFeed', JoinRules.invite, true, AvatarKindBadge.broadcast),
    ]) {
      testWidgets('build_when${description}_shows${badge.name}Badge', (
        tester,
      ) async {
        // Arrange
        final room = buildRoom(name: 'Team');
        when(room.isDirectChat).thenReturn(false);
        when(room.joinRules).thenReturn(joinRules);
        if (isFeed) makeFeed(room);

        // Act
        await tester.pumpWidget(wrap(ChatListItem(room)));
        await tester.pump();

        // Assert
        expect(shownBadge(tester), badge);
      });
    }

    testWidgets('build_whenWebBroadcast_showsBroadcastBadge', (tester) async {
      final room = buildRoom(name: 'Team');
      when(room.isDirectChat).thenReturn(false);
      makeFeed(room, type: 'app.twake.chat.page');

      await tester.pumpWidget(wrap(ChatListItem(room)));
      await tester.pump();

      expect(shownBadge(tester), AvatarKindBadge.broadcast);
    });

    testWidgets('build_whenWebVoiceRoom_showsVoiceBadge', (tester) async {
      final room = buildRoom(name: 'Team');
      when(room.isDirectChat).thenReturn(false);
      when(room.joinRules).thenReturn(JoinRules.public);
      makeFeed(room, type: 'app.twake.chat.voice_room');

      await tester.pumpWidget(wrap(ChatListItem(room)));
      await tester.pump();

      expect(shownBadge(tester), AvatarKindBadge.voice);
    });

    testWidgets('build_whenVoiceRoomMarkedAsDirectChat_showsVoiceBadge', (
      tester,
    ) async {
      final room = buildRoom(name: 'Team');
      makeFeed(room, type: 'app.twake.chat.voice_room');

      await tester.pumpWidget(wrap(ChatListItem(room)));
      await tester.pump();

      expect(shownBadge(tester), AvatarKindBadge.voice);
    });
  });

  group('file preview', () {
    const pdfName = 'Contributions.pdf';
    const caption = 'Would this do?';
    final l10n = lookupL10n(const Locale('en'));

    Event pdfFrom(Room room, {String? caption}) => Event(
      eventId: r'$file',
      senderId: '@bob:server.tld',
      type: EventTypes.Message,
      content: {
        'msgtype': MessageTypes.File,
        'body': caption ?? pdfName,
        'filename': pdfName,
        'url': 'mxc://server.tld/pdf',
        'info': {'mimetype': 'application/pdf'},
      },
      originServerTs: DateTime(2020, 1, 1),
      status: EventStatus.synced,
      room: room,
    );

    MockRoom roomWithLastEvent({required bool isDirectChat}) {
      final room = buildRoom(name: 'Project Apollo');
      when(room.isDirectChat).thenReturn(isDirectChat);
      when(room.receiptState).thenReturn(LatestReceiptState.empty());
      when(room.typingUsers).thenReturn([]);
      final bob = User('@bob:server.tld', displayName: 'Bob', room: room);
      when(
        room.requestUser('@bob:server.tld', ignoreErrors: true),
      ).thenAnswer((_) async => bob);
      when(room.unsafeGetUserFromMemoryOrFallback(bob.id)).thenReturn(bob);
      return room;
    }

    Future<void> pumpPreview(
      WidgetTester tester,
      MockRoom room,
      Event event,
    ) async {
      await tester.pumpWidget(
        wrap(ChatListItem(room, previewResult: RoomPreviewFound(event))),
      );
      await tester.pumpAndSettle();
    }

    Finder svgAsset(String assetName) => find.byWidgetPredicate(
      (widget) =>
          widget is SvgPicture &&
          widget.bytesLoader is SvgAssetLoader &&
          (widget.bytesLoader as SvgAssetLoader).assetName == assetName,
    );

    for (final (chat, isDirectChat, withCaption, text) in [
      ('DirectChat', true, false, pdfName),
      ('DirectChat', true, true, caption),
      ('GroupChat', false, false, 'Bob: $pdfName'),
      ('GroupChat', false, true, 'Bob: $caption'),
    ]) {
      final sent = withCaption ? 'APdfWithCaption' : 'APdf';

      testWidgets('build_when${chat}LastEventIs${sent}_showsPdfIconAndText', (
        tester,
      ) async {
        final room = roomWithLastEvent(isDirectChat: isDirectChat);
        final event = pdfFrom(room, caption: withCaption ? caption : null);

        await pumpPreview(tester, room, event);

        expect(svgAsset(Assets.images.icFilePdf.path), findsOneWidget);
        expect(find.text(text), findsOneWidget);
        expect(find.text(l10n.sentAFile('Bob')), findsNothing);
      });

      testWidgets('build_when${chat}LastEventIs${sent}_keepsTwoLinesOfText', (
        tester,
      ) async {
        final room = roomWithLastEvent(isDirectChat: isDirectChat);
        final event = pdfFrom(room, caption: withCaption ? caption : null);

        await pumpPreview(tester, room, event);

        expect(tester.widget<Text>(find.text(text)).maxLines, 2);
      });
    }

    testWidgets('build_whenDirectChatFileCaptionIsMultiLine_showsItOnOneLine', (
      tester,
    ) async {
      final room = roomWithLastEvent(isDirectChat: true);
      final event = pdfFrom(room, caption: 'Would this\ndo?');

      await pumpPreview(tester, room, event);

      expect(find.text('Would this do?'), findsOneWidget);
    });

    testWidgets(
      'build_whenInvitedToDirectChatWhoseLastEventIsAPdf_saysItIsAnInvitation',
      (tester) async {
        final room = roomWithLastEvent(isDirectChat: true);
        when(room.membership).thenReturn(Membership.invite);
        final event = pdfFrom(room);

        await pumpPreview(tester, room, event);

        expect(find.text(l10n.youAreInvitedToThisChat), findsOneWidget);
        expect(svgAsset(Assets.images.icFilePdf.path), findsNothing);
      },
    );
  });

  group('presence dot', () {
    const peer = '@alice:server.tld';

    Widget withPresence(Widget child) => UncontrolledProviderScope(
      container: ProviderContainer.test(
        retry: (_, _) => null,
        overrides: [
          syncedPersonPresenceProvider(peer).overrideWith(
            (ref) => Stream.value(
              const PersonPresence(status: PresenceStatus.online),
            ),
          ),
        ],
      ),
      child: wrap(child),
    );

    testWidgets('build_whenDirectChat_showsThePresenceOfThePeer', (
      tester,
    ) async {
      // Arrange
      final room = buildRoom(name: 'Alice');
      when(room.directChatMatrixID).thenReturn(peer);

      // Act
      await tester.pumpWidget(withPresence(ChatListItem(room)));
      await tester.pump();
      await tester.pump();

      // Assert
      final badge = tester.widget<PersonPresenceBadge>(
        find.byType(PersonPresenceBadge),
      );
      expect(badge.userId, peer);
      expect(find.byKey(const ValueKey('linagora-presence-dot')), findsOne);
    });

    testWidgets('build_whenThePeerLeft_showsAGhostWithoutPresence', (
      tester,
    ) async {
      // Arrange
      final room = buildRoom(name: 'Discussion with Alice');
      when(room.directChatMatrixID).thenReturn(peer);
      when(room.isAbandonedDMRoom).thenReturn(true);

      // Act
      await tester.pumpWidget(withPresence(ChatListItem(room)));
      await tester.pump();
      await tester.pump();

      // Assert
      expect(find.byType(GhostAvatar), findsOneWidget);
      expect(find.byType(Avatar), findsNothing);
      expect(find.byType(PersonPresenceBadge), findsNothing);
      expect(find.text('Discussion with Alice'), findsOneWidget);
    });

    testWidgets('build_whenGroup_showsNoPresence', (tester) async {
      // Arrange
      final room = buildRoom(name: 'Team');
      when(room.isDirectChat).thenReturn(false);
      when(room.directChatMatrixID).thenReturn(peer);

      // Act
      await tester.pumpWidget(withPresence(ChatListItem(room)));
      await tester.pump();
      await tester.pump();

      // Assert
      expect(find.byType(PersonPresenceBadge), findsNothing);
    });
  });
}
