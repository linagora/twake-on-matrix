import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:linagora_design_flutter/style/linagora_text_theme.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/data/archived_rooms/datasources_impl/archived_rooms_datasource_impl.dart';
import 'package:twake_chat/data/archived_rooms/sources/archived_rooms_keeper.dart';
import 'package:twake_chat/data/archived_rooms/sources/archived_rooms_sessions.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/presentation/mixins/leave_chat_mixin.dart';
import 'package:twake_chat/providers/archived_rooms_keeper_provider.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/client_room_list_extension.dart';
import 'package:twake_chat/widgets/twake_app.dart';

import '../../fixtures/fake_archive_client.dart';

class _Keeper extends ArchivedRoomsKeeper {
  _Keeper()
    : super(
        (client) =>
            ArchivedRoomsDatasourceImpl(client, ArchivedRoomsSessions()),
      );

  @override
  Future<void> dropForgotten(Client client, String roomId) async =>
      (client as FakeArchiveClient).calls.add('drop $roomId');
}

class _UnsyncedRoom extends FakeArchiveRoom {
  _UnsyncedRoom(super.id, super.client, {super.membership})
    : super(isDirectChat: true);

  @override
  Event? get lastEvent => null;

  @override
  Future<void> leave() async => calls.add('leave');

  void syncDeparture() {
    membership = Membership.leave;
    client.onSync.add(SyncUpdate(nextBatch: ''));
  }
}

class _LeaveButton extends StatelessWidget with LeaveChatMixin {
  const _LeaveButton(this.room);

  final Room room;

  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: () => leaveChat(context, room),
    child: const Text('start'),
  );
}

Future<void> _leave(WidgetTester tester, Room room) async {
  TwakeApp.routerKey = GlobalKey<NavigatorState>();
  final router = GoRouter(
    navigatorKey: TwakeApp.routerKey,
    routes: [
      GoRoute(
        path: '/',
        builder: (_, _) => Scaffold(body: _LeaveButton(room)),
      ),
      GoRoute(path: '/rooms', builder: (_, _) => const Text('chat list')),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [archivedRoomsKeeperProvider.overrideWithValue(_Keeper())],
      child: MaterialApp.router(
        routerConfig: router,
        theme: ThemeData(extensions: [LinagoraTextThemeExtension.material()]),
        locale: const Locale('en'),
        localizationsDelegates: L10n.localizationsDelegates,
        supportedLocales: L10n.supportedLocales,
      ),
    ),
  );
  await tester.tap(find.text('start'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Leave'));
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
}

void main() {
  late FakeArchiveClient client;

  setUp(() => client = FakeArchiveClient());

  testWidgets('leaving a direct chat keeps it for the archive', (tester) async {
    final room = FakeArchiveRoom('!dm', client, isDirectChat: true);
    client.rooms.add(room);

    await _leave(tester, room);
    await tester.pumpAndSettle();

    expect(room.calls, ['leave']);
    expect(client.calls, isEmpty);
    expect(client.rooms, [room]);
    expect(find.text('chat list'), findsOneWidget);
  });

  testWidgets('the chat list opens once a left direct chat is out of it', (
    tester,
  ) async {
    final room = _UnsyncedRoom('!dm', client);
    client.rooms.add(room);

    await _leave(tester, room);
    client.onSync.add(SyncUpdate(nextBatch: ''));
    await tester.pump(const Duration(seconds: 1));

    expect(client.listedRooms, [room]);
    expect(find.text('chat list'), findsNothing);

    room.syncDeparture();
    await tester.pumpAndSettle();

    expect(client.listedRooms, isEmpty);
    expect(find.text('chat list'), findsOneWidget);
  });

  testWidgets('a late sync does not turn a left direct chat into a failure', (
    tester,
  ) async {
    final room = _UnsyncedRoom('!dm', client);
    client.rooms.add(room);

    await _leave(tester, room);
    await tester.pump(const Duration(seconds: 10));
    await tester.pumpAndSettle();

    expect(find.text('chat list'), findsOneWidget);
    expect(find.byType(SnackBar), findsNothing);
    expect(client.calls, isEmpty);
  });

  testWidgets('a failed leave keeps the direct chat open', (tester) async {
    final room = FakeArchiveRoom('!dm', client, isDirectChat: true)
      ..leaveError = Exception('offline');
    client.rooms.add(room);

    await _leave(tester, room);

    expect(find.text('chat list'), findsNothing);
    expect(client.calls, isEmpty);
  });

  testWidgets('a rejected direct invitation is still forgotten', (
    tester,
  ) async {
    final room = _UnsyncedRoom('!dm', client, membership: Membership.invite);
    client.rooms.add(room);

    await _leave(tester, room);
    await tester.pumpAndSettle();

    expect(room.calls, ['leave']);
    expect(client.calls, ['forget !dm', 'drop !dm']);
    expect(find.text('chat list'), findsOneWidget);
  });

  testWidgets('leaving a group keeps it for the archive', (tester) async {
    final room = FakeArchiveRoom('!group', client);

    await _leave(tester, room);
    await tester.pumpAndSettle();

    expect(room.calls, ['leave']);
    expect(client.calls, isEmpty);
  });
}
