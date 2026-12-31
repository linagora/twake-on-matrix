import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:linagora_design_flutter/style/linagora_text_theme.dart';
import 'package:matrix/matrix.dart';
import 'package:provider/provider.dart' as provider;
import 'package:twake_chat/domain/activity/usecases/watch_unread_mention_count_use_case.provider.dart';
import 'package:twake_chat/domain/connection/entities/connection_loss.dart';
import 'package:twake_chat/domain/spaces/room_list_entry.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat_list/chat_list_item.dart';
import 'package:twake_chat/pages/chat_list/chat_list_skeleton.dart';
import 'package:twake_chat/pages/chat_list/chat_list_view.dart';
import 'package:twake_chat/providers/connection_loss_provider.dart';
import 'package:twake_chat/providers/room_list/folded_spaces_controller.dart';
import 'package:twake_chat/providers/room_list/folders_controller.dart';
import 'package:twake_chat/providers/room_list/room_list_providers.dart';
import 'package:twake_chat/widgets/matrix.dart';
import 'package:visibility_detector/visibility_detector.dart';

import '../../fake_client.dart';
import '../../providers/fake_active_account.dart';
import 'chat_list_header_test_harness.dart';

// The room list of an account that synced before is drawn while the database
// still gives the rooms and the account data (the folders, which chats are
// direct). Until BOTH are in, the list says it loads: the real
// `roomListContentProvider` has nothing to show before the account data
// arrives, so a list that only waits for the rooms is a blank list. And a
// failed read never turns the account into one with no chat.

class _SyncedClient extends Client {
  _SyncedClient(super.clientName)
    : super(database: EventIdListDatabase(const []));

  @override
  String? get prevBatch => 's1';

  Future<void>? pendingAccountData;

  @override
  Future<void>? get accountDataLoading => pendingAccountData;
}

class _Screen {
  _Screen(this.client, this.container);

  final Client client;
  final ProviderContainer container;
  final rooms = Completer<void>();
  final accountData = Completer<void>();

  /// What the real provider shows: nothing until the account data is in.
  var showsEntries = false;

  Future<void> give(WidgetTester tester, {required int roomCount}) async {
    for (var i = 0; i < roomCount; i++) {
      client.rooms.add(Room(id: '!room$i:fakeServer', client: client));
    }
  }
}

Future<_SyncedClient> _syncedClient(
  WidgetTester tester, {
  String name = 'testclient',
}) async {
  final client = await tester.runAsync(() async {
    final c = _SyncedClient(name);
    FakeMatrixApi.client = c;
    c.httpClient = FakeMatrixApi();
    await c.checkHomeserver(
      Uri.parse('https://fakeServer.notExisting'),
      checkWellKnown: false,
    );
    await c.init(
      newToken: 'abcd',
      newUserID: '@admin:fakeServer',
      newHomeserver: c.homeserver,
      newDeviceName: 'Text Matrix Client',
      newDeviceID: 'GHTYAJCE',
    );
    c.rooms.clear();
    return c;
  });
  return client!;
}

ProviderContainer _container(
  Client client,
  _Screen Function() screen,
  int roomCount,
) => ProviderContainer.test(
  overrides: [
    connectionLossProvider.overrideWith(
      (_) => Stream.value(ConnectionLoss.none),
    ),
    ...activeAccountOverrides(client),
    roomListContentProvider.overrideWith(
      (ref, _) => RoomListContent(
        visible: screen().showsEntries
            ? [
                for (var i = 0; i < roomCount; i++)
                  RoomListEntry(id: '!room$i:fakeServer', name: 'Room $i'),
              ]
            : const [],
        foldedSpaceIds: const {},
        joinableBySpace: const {},
      ),
    ),
    roomListFoldersProvider.overrideWithValue(const []),
    foldedSpacesControllerProvider.overrideWith(_NoFold.new),
    unreadMentionCountProvider.overrideWith((_) => const Stream<int>.empty()),
  ],
);

/// Mounts the room list; calling it again mounts a new one, as when the phone
/// search closes or the account changes.
Future<void> _mount(WidgetTester tester, _Screen screen) async {
  final matrix = FakeMatrixState(screen.client);
  final controller = FakeChatListController(matrix, screen.client);
  await tester.pumpWidget(
    provider.Provider<MatrixState>.value(
      value: matrix,
      child: UncontrolledProviderScope(
        container: screen.container,
        child: MaterialApp(
          theme: ThemeData(extensions: [LinagoraTextThemeExtension.material()]),
          locale: const Locale('en'),
          localizationsDelegates: L10n.localizationsDelegates,
          supportedLocales: L10n.supportedLocales,
          home: ChatListView(
            controller: controller,
            onTapBottomNavigation: (_) {},
          ),
        ),
      ),
    ),
  );
}

Future<_Screen> _pump(WidgetTester tester, {int roomCount = 3}) async {
  tester.view.physicalSize = mobileSize;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  final client = await _syncedClient(tester);
  late final _Screen screen;
  screen = _Screen(client, _container(client, () => screen, roomCount));
  client.roomsLoading = screen.rooms.future;
  client.pendingAccountData = screen.accountData.future;

  await _mount(tester, screen);
  await _settle(tester);
  return screen;
}

/// The skeleton shimmers for ever: no pumpAndSettle.
Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
  await tester.pump(const Duration(milliseconds: 100));
}

class _NoFold extends FoldedSpacesController {
  @override
  Future<Set<String>> build() async => <String>{};
}

void main() {
  setUpHeaderTests();
  setUpAll(
    () => VisibilityDetectorController.instance.updateInterval = Duration.zero,
  );
  _blankListWhileAccountData();
  _roomsReplaceLoading();
  _remountShowsRooms();
  _roomsStillLoading();
  _failedReadNoWelcome();
  _noChatWelcome();
  _changedUnderAnotherPage();
}

void _blankListWhileAccountData() {
  testWidgets('rooms loaded but the account data still loading: the list '
      'shows its loading state, not a blank list', (tester) async {
    final screen = await _pump(tester);

    await screen.give(tester, roomCount: 3);
    screen.rooms.complete();
    await _settle(tester);

    expect(find.byType(ChatListSkeleton), findsOneWidget);
    expect(find.byType(ChatListItem), findsNothing);
    expect(find.textContaining('Start a chat, create a group'), findsNothing);
  });
}

void _roomsReplaceLoading() {
  testWidgets('once the account data is also loaded, the rooms replace the '
      'loading state', (tester) async {
    final screen = await _pump(tester);
    await screen.give(tester, roomCount: 3);
    screen.rooms.complete();
    await _settle(tester);

    screen.accountData.complete();
    screen.showsEntries = true;
    screen.container.invalidate(roomListContentProvider);
    await _settle(tester);

    expect(find.byType(ChatListSkeleton), findsNothing);
    expect(find.byType(ChatListItem), findsWidgets);
  });
}

void _remountShowsRooms() {
  testWidgets('a list mounted again once the rooms and the account data are '
      'loaded shows the rooms at once, never the skeleton', (tester) async {
    final screen = await _pump(tester);
    await screen.give(tester, roomCount: 3);
    screen.client.accountData['m.direct'] = BasicEvent(
      type: 'm.direct',
      content: {},
    );
    screen.rooms.complete();
    screen.accountData.complete();
    screen.showsEntries = true;
    screen.container.invalidate(roomListContentProvider);
    await _settle(tester);
    expect(find.byType(ChatListItem), findsWidgets);

    // The phone search opens and closes: the list is built again.
    await tester.pumpWidget(const SizedBox());
    await _mount(tester, screen); // its first frame, no further pump

    expect(find.byType(ChatListSkeleton), findsNothing);
    expect(find.byType(ChatListItem), findsWidgets);
  });
}

void _roomsStillLoading() {
  testWidgets('account data loaded but the rooms still loading: the list '
      'keeps its loading state', (tester) async {
    final screen = await _pump(tester);

    screen.accountData.complete();
    await _settle(tester);

    expect(find.byType(ChatListSkeleton), findsOneWidget);
    expect(find.textContaining('Start a chat, create a group'), findsNothing);
  });
}

void _failedReadNoWelcome() {
  testWidgets('an account that synced never sees the "start a chat" welcome '
      'when reading its rooms failed', (tester) async {
    final screen = await _pump(tester);

    screen.rooms.completeError(Exception('database unreadable'));
    screen.accountData.complete();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await _settle(tester);

    expect(find.textContaining('Start a chat, create a group'), findsNothing);
    expect(find.textContaining('Welcome to Twake'), findsNothing);
    // The loading state stays, or an error shows: never a list that looks
    // like one with no chat.
    final staysLoading = find.byType(ChatListSkeleton).evaluate().isNotEmpty;
    final saysError = find
        .textContaining(RegExp('error|try again|retry', caseSensitive: false))
        .evaluate()
        .isNotEmpty;
    expect(staysLoading || saysError, isTrue);
  });
}

void _noChatWelcome() {
  testWidgets('guard: an account with really no chat, fully loaded, gets '
      'the welcome', (tester) async {
    final screen = await _pump(tester);

    screen.rooms.complete();
    screen.accountData.complete();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await _settle(tester);

    expect(find.byType(ChatListSkeleton), findsNothing);
    expect(find.textContaining('Start a chat, create a group'), findsOneWidget);
  });
}

/// Every way the chats screen changes under a page that covers it.
void _changedUnderAnotherPage() {
  final changes = <String, Future<void> Function(WidgetTester, _Screen)>{
    'another account still loading': (tester, screen) async {
      final other = await _syncedClient(tester, name: 'other');
      other.roomsLoading = Completer<void>().future;
      await _mount(tester, _Screen(other, screen.container));
    },
    'the last account logged out': (tester, screen) async {
      screen.client.rooms.clear();
      await _mount(tester, screen);
    },
  };
  for (final MapEntry(key: change, value: apply) in changes.entries) {
    testWidgets('$change, under another page: the chats screen is drawn once '
        'back', (tester) async {
      final screen = await _pump(tester);
      await screen.give(tester, roomCount: 3);
      screen.rooms.complete();
      screen.accountData.complete();
      screen.showsEntries = true;
      screen.container.invalidate(roomListContentProvider);
      await _settle(tester);
      expect(find.byType(ChatListItem), findsWidgets);

      final navigator = tester.state<NavigatorState>(find.byType(Navigator));
      unawaited(
        navigator.push(
          MaterialPageRoute<void>(builder: (_) => const Scaffold()),
        ),
      );
      await tester.pumpAndSettle();
      await apply(tester, screen);
      navigator.pop();
      await _settle(tester);
      await tester.pump(const Duration(seconds: 1));

      expect(tester.takeException(), isNull);
      expect(headerFinder, findsOneWidget);
    });
  }
}
