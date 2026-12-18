import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:twake_chat/config/go_routes/app_routes.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/shared_chats/providers/shared_chats_provider.dart';
import 'package:twake_chat/pages/shared_chats/widgets/shared_chats_section.dart';
import 'package:twake_chat/widgets/twake_cupertino_page.dart';

import 'shared_chat_fixture.dart';

const _bob = '@bob:example.org';

typedef _RightColumn = Widget Function(VoidCallback closeRightColumn);

Widget _memberProfileInGroupInfo(
  VoidCallback closeRightColumn, {
  bool wired = true,
}) => Navigator(
  onGenerateRoute: (settings) => MaterialPageRoute<void>(
    settings: settings,
    builder: (context) => Scaffold(
      body: TextButton(
        onPressed: () => Navigator.of(context).push(
          TwakeCupertinoPageRoute<void>(
            builder: (_) => Scaffold(
              body: SharedChatsSection(
                userId: _bob,
                onNewChatOpen: wired ? closeRightColumn : null,
              ),
            ),
          ),
        ),
        child: const Text('member'),
      ),
    ),
  ),
);

Widget _contactInfo(VoidCallback closeRightColumn) => Navigator(
  onGenerateRoute: (settings) => TwakeCupertinoPageRoute<void>(
    settings: settings,
    builder: (_) => Scaffold(
      body: SharedChatsSection(userId: _bob, onNewChatOpen: closeRightColumn),
    ),
  ),
);

class _RoomPage extends StatelessWidget {
  const _RoomPage({required this.roomId, required this.rightColumn});

  final String roomId;

  final _RightColumn rightColumn;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(
        children: [
          Text('room $roomId'),
          TextButton(
            onPressed: () => Navigator.of(context).push(
              TwakeCupertinoPageRoute<void>(
                builder: (_) => rightColumn(() => Navigator.of(context).pop()),
              ),
            ),
            child: const Text('info'),
          ),
        ],
      ),
    );
  }
}

GoRouter _router(_RightColumn rightColumn) => GoRouter(
  initialLocation: '/rooms/!a',
  routes: [
    ShellRoute(
      builder: (_, _, navigator) => navigator,
      routes: [
        GoRoute(
          path: '/rooms',
          pageBuilder: (_, state) => TwakeCupertinoPage<void>(
            key: state.pageKey,
            name: '/rooms',
            child: const Scaffold(body: Text('chat list')),
          ),
          routes: [
            GoRoute(
              path: ':roomid',
              pageBuilder: (_, state) {
                final roomId = state.pathParameters['roomid']!;
                return TwakeCupertinoPage<void>(
                  key: state.pageKey,
                  name: '${RoomRoute.pathPrefix}$roomId',
                  child: _RoomPage(roomId: roomId, rightColumn: rightColumn),
                );
              },
            ),
          ],
        ),
      ],
    ),
  ],
);

Future<void> _tapAndSettle(WidgetTester tester, String text) async {
  await tester.tap(find.text(text));
  await tester.pumpAndSettle();
}

Future<void> _openSectionFrom(WidgetTester tester, _RightColumn column) async {
  final router = _router(column);
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sharedChatsProvider(_bob).overrideWith(
          (ref) => Stream.value([
            sharedChatFixture(roomId: '!a', name: 'This room'),
            sharedChatFixture(roomId: '!b', name: 'Other room'),
          ]),
        ),
      ],
      child: MaterialApp.router(
        localizationsDelegates: L10n.localizationsDelegates,
        supportedLocales: L10n.supportedLocales,
        routerConfig: router,
      ),
    ),
  );
  await tester.pumpAndSettle();
  await _tapAndSettle(tester, 'info');
  if (find.text('member').evaluate().isNotEmpty) {
    await _tapAndSettle(tester, 'member');
  }
}

void main() {
  _openFromEachEntryTests();
  _tapGuardTests();
}

void _openFromEachEntryTests() {
  for (final (entry, column) in [
    ('a member profile in group info', _memberProfileInGroupInfo),
    ('contact info', _contactInfo),
  ]) {
    testWidgets('from $entry, a row opens its room and Back leaves it', (
      tester,
    ) async {
      await _openSectionFrom(tester, column);

      await _tapAndSettle(tester, 'Other room');

      expect(find.text('room !b'), findsOneWidget);
      expect(find.byType(SharedChatsSection), findsNothing);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('chat list'), findsOneWidget);
    });

    testWidgets('from $entry, the current room closes the column', (
      tester,
    ) async {
      await _openSectionFrom(tester, column);

      await _tapAndSettle(tester, 'This room');

      expect(find.text('room !a'), findsOneWidget);
      expect(find.byType(SharedChatsSection), findsNothing);
    });
  }
}

void _tapGuardTests() {
  testWidgets('a double tap closes the column and opens the room once', (
    tester,
  ) async {
    var closes = 0;
    await _openSectionFrom(
      tester,
      (close) => _contactInfo(() {
        closes++;
        close();
      }),
    );

    await tester.tap(find.text('Other room'));
    await tester.pump();
    await tester.tap(find.text('Other room'), warnIfMissed: false);
    await tester.pumpAndSettle();

    expect(closes, 1);
    expect(find.text('room !b'), findsOneWidget);
  });

  testWidgets('without a way to close its column, the rows do not open', (
    tester,
  ) async {
    await _openSectionFrom(
      tester,
      (close) => _memberProfileInGroupInfo(close, wired: false),
    );

    await _tapAndSettle(tester, 'Other room');
    await _tapAndSettle(tester, 'This room');

    expect(tester.takeException(), isNull);
    expect(find.text('Other room'), findsOneWidget);
    expect(
      tester
          .widget<InkWell>(
            find.ancestor(
              of: find.text('Other room'),
              matching: find.byType(InkWell),
            ),
          )
          .onTap,
      isNull,
    );
  });
}
