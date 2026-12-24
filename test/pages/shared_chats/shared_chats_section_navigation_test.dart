import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:twake_chat/config/go_routes/app_routes.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/shared_chats/providers/shared_chats_provider.dart';
import 'package:twake_chat/pages/shared_chats/widgets/shared_chats_section.dart';
import 'package:twake_chat/utils/platform_infos.dart';
import 'package:twake_chat/widgets/twake_cupertino_page.dart';

import 'shared_chat_fixture.dart';

const _bob = '@bob:example.org';

Widget _section({VoidCallback? onNewChatOpen}) => Scaffold(
  body: SharedChatsSection(userId: _bob, onNewChatOpen: onNewChatOpen),
);

class _RoomState extends StatefulWidget {
  const _RoomState();

  @override
  State<_RoomState> createState() => _RoomStateState();
}

class _RoomStateState extends State<_RoomState> {
  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}

class _RoomPage extends StatelessWidget {
  const _RoomPage({required this.roomId, required this.onDialogClose});

  final String roomId;

  final VoidCallback onDialogClose;

  void _push(BuildContext context, WidgetBuilder builder) => Navigator.of(
    context,
  ).push(TwakeCupertinoPageRoute<void>(builder: builder));

  Widget _groupInfo(BuildContext infoContext) => Scaffold(
    body: TextButton(
      onPressed: () => _push(infoContext, (_) => _section()),
      child: const Text('member'),
    ),
  );

  void _showDialog(BuildContext context, {required bool wired}) => showDialog(
    context: context,
    useRootNavigator: true,
    builder: (dialogContext) => _section(
      onNewChatOpen: wired
          ? () {
              onDialogClose();
              Navigator.of(dialogContext).pop();
            }
          : null,
    ),
  );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(
        children: [
          Text('room $roomId'),
          const _RoomState(),
          TextButton(
            onPressed: () => _push(
              context,
              (_) => _section(onNewChatOpen: () => Navigator.of(context).pop()),
            ),
            child: const Text('contact info'),
          ),
          TextButton(
            onPressed: () => _push(context, _groupInfo),
            child: const Text('group info'),
          ),
          TextButton(
            onPressed: () => _showDialog(context, wired: true),
            child: const Text('member dialog'),
          ),
          TextButton(
            onPressed: () => _showDialog(context, wired: false),
            child: const Text('unwired dialog'),
          ),
        ],
      ),
    );
  }
}

class _Harness {
  final visits = <String>[];

  var dialogCloses = 0;

  int visitsTo(String path) => visits.where((visit) => visit == path).length;

  Page<void> _page(GoRouterState state, String name, String roomId) =>
      TwakeCupertinoPage<void>(
        key: state.pageKey,
        name: name,
        child: _RoomPage(roomId: roomId, onDialogClose: () => dialogCloses++),
      );

  GoRouter router(String initialLocation) => GoRouter(
    initialLocation: initialLocation,
    redirect: (_, state) {
      visits.add(state.uri.path);
      return null;
    },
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
                path: 'draft',
                pageBuilder: (_, state) =>
                    _page(state, '/rooms/draft', 'draft'),
              ),
              GoRoute(
                path: ':roomid',
                pageBuilder: (_, state) {
                  final roomId = state.pathParameters['roomid']!;
                  return _page(state, '${RoomRoute.pathPrefix}$roomId', roomId);
                },
              ),
            ],
          ),
        ],
      ),
    ],
  );
}

Future<void> _tapAndSettle(WidgetTester tester, String text) async {
  await tester.tap(find.text(text));
  await tester.pumpAndSettle();
}

Future<_Harness> _openSectionThrough(
  WidgetTester tester,
  List<String> steps, {
  String from = '/rooms/!a',
}) async {
  final harness = _Harness();
  final router = harness.router(from);
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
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
  for (final step in steps) {
    await _tapAndSettle(tester, step);
  }
  return harness;
}

Future<void> _expectBackLeadsToChatList(WidgetTester tester) async {
  await tester.binding.handlePopRoute();
  await tester.pumpAndSettle();
  expect(find.text('chat list'), findsOneWidget);
}

InkWell _rowInkWell(WidgetTester tester, String name) => tester.widget<InkWell>(
  find.ancestor(of: find.text(name), matching: find.byType(InkWell)),
);

void main() {
  group('on a phone', () {
    setUp(() => PlatformInfos.isTestingForIOS = true);
    tearDown(() => PlatformInfos.isTestingForIOS = false);

    _openFromEachPhoneEntryTests();
    _phoneDoubleTapTest();
  });
  group('off a phone', _dialogTests);
}

void _openFromEachPhoneEntryTests() {
  for (final (entry, from, steps) in [
    ('contact info', '/rooms/!a', ['contact info']),
    ('a member profile in group info', '/rooms/!a', ['group info', 'member']),
    ('the contact info of a draft chat', '/rooms/draft', ['contact info']),
  ]) {
    testWidgets('from $entry, a row opens its room and Back leaves it', (
      tester,
    ) async {
      await _openSectionThrough(tester, steps, from: from);

      await _tapAndSettle(tester, 'Other room');

      expect(tester.takeException(), isNull);
      expect(find.text('room !b'), findsOneWidget);
      expect(find.text('member'), findsNothing);
      expect(find.byType(SharedChatsSection), findsNothing);
      await _expectBackLeadsToChatList(tester);
    });
  }

  testWidgets('from a member profile, the current room is kept as it was', (
    tester,
  ) async {
    await _openSectionThrough(tester, ['group info', 'member']);
    final room = tester.state(find.byType(_RoomState, skipOffstage: false));

    await _tapAndSettle(tester, 'This room');

    expect(find.text('member'), findsNothing);
    expect(find.byType(SharedChatsSection), findsNothing);
    expect(tester.state(find.byType(_RoomState)), same(room));
    await _expectBackLeadsToChatList(tester);
  });
}

void _phoneDoubleTapTest() {
  testWidgets('a double tap goes to the room once', (tester) async {
    final harness = await _openSectionThrough(tester, ['group info', 'member']);

    await tester.tap(find.text('Other room'));
    await tester.pump();
    await tester.tap(find.text('Other room'), warnIfMissed: false);
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(harness.visitsTo('/rooms/!b'), 1);
    expect(find.text('room !b'), findsOneWidget);
    await _expectBackLeadsToChatList(tester);
  });
}

void _dialogTests() {
  testWidgets(
    'from a profile dialog, a row closes it once and opens the room',
    (tester) async {
      final harness = await _openSectionThrough(tester, ['member dialog']);

      await tester.tap(find.text('Other room'));
      await tester.pump();
      await tester.tap(find.text('Other room'), warnIfMissed: false);
      await tester.pumpAndSettle();

      expect(harness.dialogCloses, 1);
      expect(harness.visitsTo('/rooms/!b'), 1);
      expect(find.text('room !b'), findsOneWidget);
      expect(find.byType(SharedChatsSection), findsNothing);
    },
  );

  testWidgets('without a way to close the dialog, the rows do not open', (
    tester,
  ) async {
    await _openSectionThrough(tester, ['unwired dialog']);

    await _tapAndSettle(tester, 'Other room');

    expect(tester.takeException(), isNull);
    expect(find.text('room !a'), findsOneWidget);
    expect(_rowInkWell(tester, 'Other room').onTap, isNull);
  });
}
