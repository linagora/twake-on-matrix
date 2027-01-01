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
import 'package:twake_chat/widgets/twake_app.dart';

import '../../fixtures/fake_archive_client.dart';
import '../../fixtures/fake_retry_time.dart';

class _Keeper extends ArchivedRoomsKeeper {
  _Keeper()
    : super(
        (client) => ArchivedRoomsDatasourceImpl(
          client,
          ArchivedRoomsSessions(),
          FakeRetryTime().retry,
        ),
      );

  @override
  Future<void> dropForgotten(Client client, String roomId) async =>
      (client as FakeArchiveClient).calls.add('drop $roomId');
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
  await tester.pumpAndSettle();
}

void main() {
  late FakeArchiveClient client;

  setUp(() => client = FakeArchiveClient());

  testWidgets('leaving a direct chat drops its record once forgotten', (
    tester,
  ) async {
    final room = FakeArchiveRoom('!dm', client, isDirectChat: true);

    await _leave(tester, room);

    expect(room.calls, ['leave']);
    expect(client.calls, ['forget !dm', 'drop !dm']);
  });

  testWidgets('leaving a group keeps it for the archive', (tester) async {
    final room = FakeArchiveRoom('!group', client);

    await _leave(tester, room);

    expect(room.calls, ['leave']);
    expect(client.calls, isEmpty);
  });
}
