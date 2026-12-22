import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:linagora_design_flutter/style/linagora_text_theme.dart';
import 'package:matrix/matrix.dart';
import 'package:provider/provider.dart' as provider;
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

// Cold start: the app no longer waits for `client.roomsLoading` before
// runApp, so the chat list is first drawn on an account whose rooms are still
// being read from the database. An account that has already synced (it has a
// prevBatch) but whose rooms are not loaded yet must not look like an account
// with no chat: no "start a chat" welcome, a loading state. Then the rooms
// appear by themselves once loaded.

/// An account that synced before, whose rooms the database has not yet given.
class _LoadingClient extends Client {
  _LoadingClient()
    : super('testclient', database: EventIdListDatabase(const []));

  @override
  String? get prevBatch => 's1';

  @override
  Future<void>? get accountDataLoading => null;
}

class _Fixture {
  _Fixture(this.client, this.loaded);

  final Client client;
  final Completer<void> loaded;

  /// The database gives the rooms: the client holds them and says so.
  Future<void> load(WidgetTester tester, int count) async {
    for (var i = 0; i < count; i++) {
      client.rooms.add(Room(id: '!room$i:fakeServer', client: client));
    }
    loaded.complete();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
  }
}

const _roomCount = 3;

Future<_Fixture> _pump(WidgetTester tester) async {
  tester.view.physicalSize = mobileSize;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  final client = (await tester.runAsync(() async {
    final c = _LoadingClient();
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
  }))!;
  final loaded = Completer<void>();
  client.roomsLoading = loaded.future;

  final matrix = FakeMatrixState(client);
  final controller = FakeChatListController(matrix, client);
  final entries = [
    for (var i = 0; i < _roomCount; i++)
      RoomListEntry(id: '!room$i:fakeServer', name: 'Room $i'),
  ];
  await tester.pumpWidget(
    provider.Provider<MatrixState>.value(
      value: matrix,
      child: UncontrolledProviderScope(
        container: ProviderContainer.test(
          overrides: [
            connectionLossProvider.overrideWith(
              (_) => Stream.value(ConnectionLoss.none),
            ),
            ...activeAccountOverrides(client),
            roomListContentProvider.overrideWith(
              (ref, _) => RoomListContent(
                visible: entries,
                foldedSpaceIds: const {},
                joinableBySpace: const {},
              ),
            ),
            roomListFoldersProvider.overrideWithValue(const []),
            foldedSpacesControllerProvider.overrideWith(_NoFold.new),
          ],
        ),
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
  // The skeleton shimmers for ever: no pumpAndSettle.
  await tester.pump(const Duration(milliseconds: 100));
  await tester.pump(const Duration(milliseconds: 100));
  return _Fixture(client, loaded);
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

  testWidgets('while the rooms are loading, the list shows its loading state', (
    tester,
  ) async {
    await _pump(tester);

    expect(find.byType(ChatListSkeleton), findsOneWidget);
    expect(headerVisible(tester), isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('while the rooms are loading, the list does not tell the user '
      'they have no chat yet', (tester) async {
    await _pump(tester);

    expect(find.textContaining('Start a chat, create a group'), findsNothing);
  });

  testWidgets('once the rooms are loaded, they appear and the loading state '
      'goes', (tester) async {
    final fixture = await _pump(tester);

    await fixture.load(tester, _roomCount);

    expect(find.byType(ChatListSkeleton), findsNothing);
    expect(find.byType(ChatListItem), findsWidgets);
    expect(tester.takeException(), isNull);
  });
}
