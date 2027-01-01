import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:go_router/go_router.dart';
import 'package:twake_chat/domain/archived_rooms/entities/archive_entry.dart';
import 'package:twake_chat/domain/archived_rooms/exceptions/archived_rooms_exception.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/archive/archive.dart';
import 'package:twake_chat/pages/archive/widgets/archived_room_row.dart';
import 'package:twake_chat/pages/chat_list/chat_list_item_style.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:twake_chat/widgets/app_bars/twake_app_bar.dart';
import 'package:twake_chat/widgets/avatar/avatar.dart';
import 'package:twake_chat/widgets/twake_components/twake_loading/center_loading_indicator.dart';

import '../../fixtures/archived_rooms_overrides.dart';
import '../../fixtures/fake_archived_rooms_source.dart';

const _longName =
    'A very long room name that goes on and on and would push the actions away';
const _failed = ArchivedRoomActionFailedException(cause: _Failure());
const _somethingWentWrong = 'Oops, something went wrong…';

class _Failure implements Exception {
  const _Failure();
}

class _Page {
  _Page(this.tester) {
    source.records = const [ArchiveEntry(roomId: '!a', name: _longName)];
  }

  final WidgetTester tester;
  final source = FakeArchivedRoomsSource();
  late final GoRouter router;

  Future<void> open({Locale? locale, double textScale = 1}) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    addTearDown(tester.view.reset);
    router = GoRouter(
      initialLocation: '/rooms/archive',
      routes: [
        GoRoute(
          path: '/rooms/archive',
          builder: (_, _) => const Archive(),
          routes: [
            GoRoute(
              path: ':roomid',
              builder: (_, state) =>
                  Text('history ${state.pathParameters['roomid']}'),
            ),
          ],
        ),
        GoRoute(path: '/elsewhere', builder: (_, _) => const Text('elsewhere')),
        GoRoute(
          path: '/rooms/:roomid',
          builder: (_, state) => Text('chat ${state.pathParameters['roomid']}'),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        retry: (_, _) => null,
        overrides: archivedRoomsOverrides(source),
        child: MaterialApp.router(
          routerConfig: router,
          locale: locale,
          localizationsDelegates: L10n.localizationsDelegates,
          supportedLocales: L10n.supportedLocales,
        ),
      ),
    );
  }

  Future<void> openSettled() async {
    await open();
    await tester.pumpAndSettle();
  }

  Future<void> tap(Finder finder) async {
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> tapAndSeeToast(Finder finder) async {
    await tester.tap(finder);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }

  Future<void> confirmForget() async {
    await tap(find.byTooltip('Forget'));
    await tester.tap(find.text('Forget'));
  }

  Future<void> confirmClear() async {
    await tap(find.text('Clear archive'));
    await tester.tap(find.text('Yes'));
  }

  Future<void> letToastsGo() =>
      tester.pumpAndSettle(const Duration(seconds: 10));

  List<Rect> rects(Finder finder) => [
    for (var i = 0; i < finder.evaluate().length; i++)
      tester.getRect(finder.at(i)),
  ];

  List<bool> rowActionsEnabled() => [
    for (final button in tester.widgetList<IconButton>(
      find.widgetWithIcon(IconButton, Icons.delete_outline),
    ))
      button.onPressed != null,
  ];

  bool enabled(String label) => tester
      .widget<ButtonStyleButton>(
        find.ancestor(
          of: find.text(label),
          matching: find.bySubtype<ButtonStyleButton>(),
        ),
      )
      .enabled;
}

void _pageTest(String name, Future<void> Function(_Page page) body) =>
    testWidgets(name, (tester) => body(_Page(tester)));

void _listTests() {
  for (final textScale in [1.0, 2.0]) {
    _pageTest(
      'French header and rows do not overlap at text scale $textScale',
      (page) async {
        await page.open(locale: const Locale('fr'), textScale: textScale);
        await page.tester.pumpAndSettle();

        final back = page.tester.getRect(find.byIcon(Icons.arrow_back_ios));
        final title = page.tester.getRect(find.text('Archiver'));
        final clear = page.tester.getRect(find.text('Effacer les archives'));
        expect(title.width, greaterThan(40));
        expect(title.left, greaterThanOrEqualTo(back.right));
        expect(clear.left, greaterThanOrEqualTo(title.right));
        expect(
          page.tester.getSize(find.text(_longName)).width,
          greaterThan(40),
        );
        expect(page.tester.takeException(), isNull);
      },
    );
  }

  _pageTest('keeps compact, centered avatars apart from row to row', (
    page,
  ) async {
    page.source.records = const [
      ArchiveEntry(roomId: '!a', name: 'Room a'),
      ArchiveEntry(roomId: '!b', name: 'Room b'),
      ArchiveEntry(roomId: '!c', name: _longName),
    ];
    await page.openSettled();

    final rows = page.rects(find.byType(ArchivedRoomRow));
    final avatars = page.rects(find.byType(Avatar));
    expect(rows, hasLength(3));
    expect(avatars, hasLength(3));
    for (final (index, row) in rows.indexed) {
      expect(row.height, ChatListItemStyle.compactChatItemHeight);
      expect(
        avatars[index].size,
        const Size.square(ChatListItemStyle.compactAvatarSize),
      );
      expect(avatars[index].center.dy, row.center.dy);
    }
    const gap =
        ChatListItemStyle.compactChatItemHeight -
        ChatListItemStyle.compactAvatarSize;
    expect(avatars[1].top - avatars[0].bottom, gap);
    expect(avatars[2].top - avatars[1].bottom, gap);

    final titles = page.rects(
      find.descendant(
        of: find.byType(ListTile),
        matching: find.textContaining(RegExp('^(Room|A very)')),
      ),
    );
    final buttons = page.rects(
      find.widgetWithIcon(IconButton, Icons.delete_outline),
    );
    expect(titles, hasLength(3));
    expect(buttons, hasLength(3));
    for (final (index, row) in rows.indexed) {
      expect(titles[index].center.dy, row.center.dy);
      expect(buttons[index].center.dy, row.center.dy);
    }
  });

  _pageTest('has the header of every page, with a back button that leaves', (
    page,
  ) async {
    await page.openSettled();
    page.router.go('/elsewhere');
    await page.tester.pumpAndSettle();
    unawaited(page.router.push('/rooms/archive'));
    await page.tester.pumpAndSettle();

    final header = page.tester.widget<TwakeAppBar>(find.byType(TwakeAppBar));
    expect(header.title, 'Archive');
    expect(find.text('Clear archive'), findsOneWidget);

    await page.tap(find.byIcon(Icons.arrow_back_ios));

    expect(find.text('elsewhere'), findsOneWidget);
  });
}

void _loadTests() {
  _pageTest('shows a spinner, the helper and a long name without overflow', (
    page,
  ) async {
    await page.open();
    expect(find.byType(CenterLoadingIndicator), findsOneWidget);
    await page.tester.pumpAndSettle();

    expect(find.text("Here are the chats you've left."), findsOneWidget);
    expect(find.text(_longName), findsOneWidget);
    expect(find.text('Rejoin'), findsOneWidget);
    expect(find.byTooltip('Forget'), findsOneWidget);
    expect(page.tester.takeException(), isNull);
  });

  _pageTest('says when there is nothing', (page) async {
    page.source.records = const [];
    await page.openSettled();

    expect(find.text('Nothing here.'), findsOneWidget);
    expect(find.text('Clear archive'), findsNothing);
  });

  _pageTest('a failed load offers a retry', (page) async {
    page.source.loadError = _failed;
    await page.openSettled();
    expect(find.text('Nothing here.'), findsNothing);

    page.source.loadError = null;
    await page.tap(find.text('Retry'));

    expect(find.text(_longName), findsOneWidget);
  });

  _pageTest('a row with history opens it without joining', (page) async {
    page.source.left = const [ArchiveEntry(roomId: '!a', hasHistory: true)];
    await page.openSettled();

    await page.tap(find.text(_longName));

    expect(find.text('history !a'), findsOneWidget);
    expect(page.source.calls, isEmpty);
  });

  _pageTest('a row known only by its record opens nothing', (page) async {
    await page.openSettled();

    await page.tap(find.text(_longName));

    expect(find.text('history !a'), findsNothing);
  });
}

void _serverArchiveTests() {
  _pageTest('local rows show with a progress bar until the server answers', (
    page,
  ) async {
    page.source
      ..serverGate = Completer<void>()
      ..server = const [ArchiveEntry(roomId: '!old', name: 'Old')];
    await page.open();
    await page.tester.pump();
    await page.tester.pump();

    expect(find.text(_longName), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);

    page.source.serverGate!.complete();
    await page.tester.pumpAndSettle();

    expect(find.text('Old'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsNothing);
  });

  _pageTest('an empty local list waits for the server before saying so', (
    page,
  ) async {
    page.source
      ..records = const []
      ..serverGate = Completer<void>();
    await page.open();
    await page.tester.pump();
    await page.tester.pump();

    expect(find.text('Nothing here.'), findsNothing);
    expect(find.byType(CenterLoadingIndicator), findsOneWidget);

    page.source.serverGate!.complete();
    await page.tester.pumpAndSettle();

    expect(find.text('Nothing here.'), findsOneWidget);
  });
}

void _serverFailureTests() {
  _pageTest('a failed server archive offers a retry above the list', (
    page,
  ) async {
    page.source.serverError = _failed;
    await page.openSettled();
    expect(find.text(_longName), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);

    page.source
      ..serverError = null
      ..server = const [ArchiveEntry(roomId: '!old', name: 'Old')];
    await page.tap(find.text('Retry'));

    expect(find.text('Old'), findsOneWidget);
    expect(find.text('Retry'), findsNothing);
  });

  _pageTest('an empty list with a failed server archive offers a retry', (
    page,
  ) async {
    page.source
      ..records = const []
      ..serverError = _failed;
    await page.openSettled();

    expect(find.text('Nothing here.'), findsNothing);
    expect(find.text(_somethingWentWrong), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
  });
}

void _inFlightTests() {
  _pageTest('a rejoin still opens the room when the sync drops the row first', (
    page,
  ) async {
    await page.openSettled();
    page.source.gate = Completer();

    await page.tester.tap(find.text('Rejoin'));
    await page.tester.pump();
    page.source.records = const [];
    page.source.changes.add(null);
    await page.tester.pumpAndSettle();
    expect(find.text(_longName), findsNothing);
    page.source.gate!.complete();
    await page.tester.pumpAndSettle();

    expect(find.text('chat !a'), findsOneWidget);
  });

  _pageTest('only the row of a running rejoin loses its actions', (page) async {
    page.source.records = const [
      ArchiveEntry(roomId: '!a', name: 'First'),
      ArchiveEntry(roomId: '!b', name: 'Second'),
    ];
    await page.openSettled();
    page.source.gate = Completer();

    await page.tester.tap(find.text('Rejoin').first);
    await page.tester.pump();

    expect(page.rowActionsEnabled(), [false, true]);
    expect(page.enabled('Clear archive'), isFalse);
    page.source.gate!.complete();
    await page.tester.pumpAndSettle();
  });

  _pageTest('a room with a picture shows it', (page) async {
    page.source.records = const [
      ArchiveEntry(
        roomId: '!a',
        name: 'First',
        avatarUrl: 'mxc://example.org/a',
      ),
    ];
    await page.openSettled();

    expect(
      page.tester.widget<Avatar>(find.byType(Avatar)).mxContent,
      Uri.parse('mxc://example.org/a'),
    );
  });
}

void _dismissTests() {
  _pageTest('a rejoin finishing after the page was left opens nothing', (
    page,
  ) async {
    await page.openSettled();
    page.source.gate = Completer();

    await page.tester.tap(find.text('Rejoin'));
    await page.tester.pump();
    page.router.go('/elsewhere');
    await page.tester.pumpAndSettle();
    page.source.gate!.complete();
    await page.tester.pumpAndSettle();

    expect(find.text('chat !a'), findsNothing);
    expect(find.text('elsewhere'), findsOneWidget);
    expect(page.tester.takeException(), isNull);
  });

  _pageTest('a forget finishing after the page was left reports nothing', (
    page,
  ) async {
    page.source.waitError = null;
    page.source.forgetError = _failed;
    await page.openSettled();
    page.source.gate = Completer();

    await page.confirmForget();
    await page.tester.pump();
    page.router.go('/elsewhere');
    await page.tester.pumpAndSettle();
    page.source.gate!.complete();
    await page.tester.pumpAndSettle();

    expect(find.text(_somethingWentWrong), findsNothing);
    expect(page.tester.takeException(), isNull);
  });

  _pageTest('a clear finishing after the page was left reports nothing', (
    page,
  ) async {
    page.source.forgetError = _failed;
    await page.openSettled();
    page.source.gate = Completer();

    await page.confirmClear();
    await page.tester.pump();
    page.router.go('/elsewhere');
    await page.tester.pumpAndSettle();
    page.source.gate!.complete();
    await page.tester.pumpAndSettle();

    expect(find.text(_somethingWentWrong), findsNothing);
    expect(page.tester.takeException(), isNull);
  });
}

void _rejoinTests() {
  _pageTest('rejoin opens the same room', (page) async {
    await page.openSettled();

    await page.tap(find.text('Rejoin'));

    expect(find.text('chat !a'), findsOneWidget);
    expect(page.source.calls, contains('join !a'));
  });

  _pageTest('back from the rejoined room returns to the archive', (page) async {
    await page.openSettled();
    await page.tap(find.text('Rejoin'));

    page.router.pop();
    await page.tester.pumpAndSettle();

    expect(find.text("Here are the chats you've left."), findsOneWidget);
    expect(find.text(_longName), findsNothing);
  });

  _pageTest('a rejoin not synced yet says the chat shows soon, and stays', (
    page,
  ) async {
    page.source.waitError = const ArchivedRoomNotSyncedException();
    await page.openSettled();

    await page.tapAndSeeToast(find.text('Rejoin'));

    expect(
      find.text('You rejoined the chat. It will show in your chat list soon.'),
      findsOneWidget,
    );
    expect(find.byIcon(Icons.info), findsOneWidget);
    expect(find.text('chat !a'), findsNothing);
    expect(find.text(_longName), findsNothing);
    await page.letToastsGo();
  });

  _pageTest('a refused rejoin asks for a new invitation', (page) async {
    page.source.joinError = const ArchivedRoomInvitationRequiredException();
    await page.openSettled();

    await page.tapAndSeeToast(find.text('Rejoin'));

    expect(
      find.text('You need a new invitation to come back to this room.'),
      findsOneWidget,
    );
    expect(find.text(_longName), findsOneWidget);
    await page.letToastsGo();
  });
}

void _forgetTests() {
  _pageTest('forget asks first, and cancel changes nothing', (page) async {
    await page.openSettled();

    await page.tap(find.byTooltip('Forget'));
    expect(find.text('Forget $_longName?'), findsOneWidget);
    expect(
      find.text('The chat will be removed from your archive.'),
      findsOneWidget,
    );
    await page.tap(find.text('Cancel'));

    expect(page.source.calls, isEmpty);
    expect(find.text(_longName), findsOneWidget);
  });

  _pageTest('confirming forget removes the row', (page) async {
    await page.openSettled();

    await page.confirmForget();
    await page.tester.pumpAndSettle();

    expect(page.source.calls, ['forget !a', 'dropForgotten !a']);
    expect(find.text('Nothing here.'), findsOneWidget);
  });

  _pageTest('a failed forget says so and keeps the row', (page) async {
    page.source.forgetError = _failed;
    await page.openSettled();

    await page.confirmForget();
    await page.tester.pump();
    await page.tester.pump(const Duration(seconds: 1));

    expect(find.text(_somethingWentWrong), findsOneWidget);
    expect(find.text(_longName), findsOneWidget);
    await page.letToastsGo();
  });
}

void _clearTests() {
  _pageTest('clear asks first, and cancel changes nothing', (page) async {
    await page.openSettled();

    await page.tap(find.text('Clear archive'));
    expect(find.text('Are you sure?'), findsOneWidget);
    await page.tap(find.text('Cancel'));

    expect(page.source.calls, isEmpty);
    expect(find.text(_longName), findsOneWidget);
  });
}

void _clearReloadTests() {
  _pageTest('clear is off while a retry reloads the list', (page) async {
    page.source.serverError = _failed;
    await page.openSettled();
    expect(page.enabled('Clear archive'), isTrue);
    page.source
      ..serverError = null
      ..recordsGate = Completer();

    await page.tester.tap(find.text('Retry'));
    await page.tester.pump();
    await page.tester.pump();
    expect(find.byType(CenterLoadingIndicator), findsOneWidget);
    expect(page.enabled('Clear archive'), isFalse);

    page.source.recordsGate!.complete();
    await page.tester.pumpAndSettle();
    expect(page.enabled('Clear archive'), isTrue);
  });

  _pageTest('clear stays on while only the server archive loads', (page) async {
    page.source.serverGate = Completer();
    await page.open();
    await page.tester.pump();
    await page.tester.pump();

    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    expect(page.enabled('Clear archive'), isTrue);

    page.source.serverGate!.complete();
    await page.tester.pumpAndSettle();
  });
}

void _clearOutcomeTests() {
  _pageTest('a confirmed clear turns the actions off, then empties the list', (
    page,
  ) async {
    page.source.gate = Completer<void>();
    await page.openSettled();

    await page.confirmClear();
    await page.tester.pump();

    expect(page.enabled('Clear archive'), isFalse);
    expect(page.enabled('Rejoin'), isFalse);
    expect(page.enabled('Clear archive'), isFalse);
    expect(page.rowActionsEnabled(), [false]);

    page.source.gate!.complete();
    await page.tester.pumpAndSettle();

    expect(page.source.calls, contains('forget !a'));
    expect(find.text('Nothing here.'), findsOneWidget);
  });

  _pageTest('a failed clear says so and keeps the row', (page) async {
    page.source.forgetError = _failed;
    await page.openSettled();

    await page.confirmClear();
    await page.tester.pump();
    await page.tester.pump(const Duration(seconds: 1));

    expect(find.text(_somethingWentWrong), findsOneWidget);
    expect(find.text(_longName), findsOneWidget);
    expect(page.enabled('Clear archive'), isTrue);
    await page.letToastsGo();
  });
}

void main() {
  setUp(() => GetIt.I.registerSingleton<ResponsiveUtils>(ResponsiveUtils()));
  tearDown(GetIt.I.reset);

  _listTests();
  _loadTests();
  _serverArchiveTests();
  _serverFailureTests();
  _rejoinTests();
  _dismissTests();
  _inFlightTests();
  _forgetTests();
  _clearTests();
  _clearOutcomeTests();
  _clearReloadTests();
}
