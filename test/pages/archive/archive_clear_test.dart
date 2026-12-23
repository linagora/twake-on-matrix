import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:linagora_design_flutter/style/linagora_text_theme.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/data/archived_rooms/datasources_impl/archived_rooms_datasource_impl.dart';
import 'package:twake_chat/data/archived_rooms/sources/archived_rooms_keeper.dart';
import 'package:twake_chat/data/archived_rooms/sources/archived_rooms_sessions.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/archive/archive.dart';
import 'package:twake_chat/providers/archived_rooms_keeper_provider.dart';
import 'package:twake_chat/providers/matrix_client_provider.dart';
import 'package:twake_chat/widgets/twake_app.dart';

import '../../fixtures/fake_archive_client.dart';

class _Client extends FakeArchiveClient {
  @override
  Future<List<Room>> loadArchive() async => [];
}

class _Keeper extends ArchivedRoomsKeeper {
  _Keeper()
    : super(
        (client) =>
            ArchivedRoomsDatasourceImpl(client, ArchivedRoomsSessions()),
      );

  final List<String> forgotten = [];
  final Set<String> refused = {};
  Future<void>? gate;

  @override
  Future<void> forgetAndDrop(Room room) async {
    await gate;
    if (refused.contains(room.id)) throw Exception('refused');
    forgotten.add(room.id);
  }
}

class _Harness {
  late _Client client;
  late _Keeper keeper;

  Future<void> openArchive(WidgetTester tester) async {
    client = _Client();
    keeper = _Keeper();
    TwakeApp.routerKey = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          matrixClientProvider.overrideWithValue(client),
          archivedRoomsKeeperProvider.overrideWithValue(keeper),
        ],
        child: MaterialApp(
          navigatorKey: TwakeApp.routerKey,
          theme: ThemeData(extensions: [LinagoraTextThemeExtension.material()]),
          locale: const Locale('en'),
          localizationsDelegates: L10n.localizationsDelegates,
          supportedLocales: L10n.supportedLocales,
          home: const Archive(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> clearArchive(WidgetTester tester) async {
    tester.state<ArchiveController>(find.byType(Archive))
      ..archive = [
        FakeArchiveRoom('!a', client, membership: Membership.leave),
        FakeArchiveRoom('!b', client, membership: Membership.leave),
      ]
      ..forgetAllAction();
    await tester.pumpAndSettle();
    await tester.tap(find.text('YES'));
  }

  Future<void> clearingTheArchiveForgetsEachRoomThrough(
    WidgetTester tester,
  ) async {
    await openArchive(tester);

    await clearArchive(tester);
    await tester.pumpAndSettle();

    expect(keeper.forgotten, ['!b', '!a']);
  }

  Future<void> aForgetRefusedWhileClearingKeeps(WidgetTester tester) async {
    await openArchive(tester);
    keeper.refused.add('!a');

    await clearArchive(tester);
    await tester.pumpAndSettle();

    expect(find.text('Close'), findsOneWidget);
    expect(keeper.forgotten, ['!b']);
    expect(
      tester
          .state<ArchiveController>(find.byType(Archive))
          .archive
          ?.map((room) => room.id),
      ['!a'],
    );
  }

  Future<void> anArchiveClosedWhileItIsCleared(WidgetTester tester) async {
    await openArchive(tester);
    final forgetting = Completer<void>();
    keeper.gate = forgetting.future;

    await clearArchive(tester);
    await tester.pump();
    await tester.pumpWidget(const SizedBox());
    forgetting.complete();
    await tester.pumpAndSettle();

    expect(keeper.forgotten, ['!b', '!a']);
  }
}

void main() {
  final harness = _Harness();
  testWidgets(
    'clearing the archive forgets each room through the keeper',
    harness.clearingTheArchiveForgetsEachRoomThrough,
  );
  testWidgets(
    'a forget refused while clearing keeps the rooms left',
    harness.aForgetRefusedWhileClearingKeeps,
  );
  testWidgets(
    'an archive closed while it is cleared finishes quietly',
    harness.anArchiveClosedWhileItIsCleared,
  );
}
