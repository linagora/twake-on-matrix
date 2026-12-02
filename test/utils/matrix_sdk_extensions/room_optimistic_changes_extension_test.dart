// ignore_for_file: depend_on_referenced_packages

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:http/http.dart' as http;
import 'package:matrix/matrix.dart';
import 'package:twake_chat/config/app_config.dart';
import 'package:twake_chat/domain/model/room/room_extension.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/room_optimistic_changes_extension.dart';
import 'package:twake_chat/utils/optimistic_action.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:twake_chat/widgets/twake_components/twake_toast/twake_toast.dart';

import '../../fake_client.dart';
import '../../lenient_database.dart';

/// Answers the writes of the chat list actions itself, and refuses them on demand.
class _Server extends http.BaseClient {
  final http.Client _matrix = FakeMatrixApi();
  bool refuse = false;
  final List<String> writes = [];

  static final _writePaths = RegExp(
    r'/(tags|pushrules|account_data|read_markers|receipt)/',
  );

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    if (request.method == 'GET' || !_writePaths.hasMatch(request.url.path)) {
      return _matrix.send(request);
    }
    writes.add('${request.method} ${request.url.path}');
    return http.StreamedResponse(
      Stream.value(
        (refuse ? '{"errcode":"M_UNKNOWN","error":"down"}' : '{}').codeUnits,
      ),
      refuse ? 500 : 200,
      headers: {'content-type': 'application/json'},
    );
  }
}

void main() {
  late _Server server;
  late Client client;
  late Room room;
  late bool threadsBefore;

  setUp(() {
    threadsBefore = AppConfig.threadsEnabled;
    AppConfig.threadsEnabled = false;
    GetIt.instance.registerSingleton(ResponsiveUtils());
  });

  tearDown(() async {
    AppConfig.threadsEnabled = threadsBefore;
    await GetIt.instance.reset();
  });

  Future<BuildContext> pumpApp(WidgetTester tester) async {
    await tester.runAsync(() async {
      server = _Server();
      client = await getClient(database: LenientDatabase(), httpClient: server);
      room = Room(
        id: '!optimistic:example.com',
        membership: Membership.join,
        client: client,
      );
      client.rooms.add(room);
    });
    addTearDown(() => tester.runAsync(() => client.dispose()));
    await tester.pumpWidget(
      const MaterialApp(
        locale: Locale('en'),
        localizationsDelegates: L10n.localizationsDelegates,
        supportedLocales: L10n.supportedLocales,
        home: Scaffold(body: SizedBox.expand()),
      ),
    );
    return tester.element(find.byType(SizedBox).last);
  }

  /// Runs [change] and answers its request only after the test looked at it.
  Future<void> runRefused(
    WidgetTester tester,
    BuildContext context,
    OptimisticChange change, {
    required void Function() whileSending,
  }) async {
    server.refuse = true;
    await tester.runAsync(
      () => runOptimistic(context, [
        OptimisticChange(
          apply: change.apply,
          send: () {
            whileSending();
            return change.send();
          },
          rollback: change.rollback,
        ),
      ]),
    );
    await tester.pumpAndSettle();
  }

  Future<void> retryAccepted(WidgetTester tester) async {
    server.refuse = false;
    await tester.tap(find.byKey(TwakeToast.actionKey));
    await tester.runAsync(() => Future.delayed(Duration.zero));
    await tester.pumpAndSettle();
  }

  Finder errorToast() => find.text('The change could not be saved.');

  group('favouriteChange', () {
    testWidgets('pins at once, unpins when refused, pins again on Retry', (
      tester,
    ) async {
      final context = await pumpApp(tester);
      bool? pinnedWhileSending;

      await runRefused(
        tester,
        context,
        room.favouriteChange(true),
        whileSending: () => pinnedWhileSending = room.isFavourite,
      );

      expect(pinnedWhileSending, isTrue);
      expect(room.isFavourite, isFalse);
      expect(errorToast(), findsOneWidget);

      await retryAccepted(tester);

      expect(room.isFavourite, isTrue);
      expect(errorToast(), findsNothing);
      expect(
        server.writes.where((write) => write.contains('/tags/m.favourite')),
        hasLength(2),
      );
    });
  });

  group('pushRuleChange', () {
    testWidgets('mutes at once, unmutes when refused, mutes again on Retry', (
      tester,
    ) async {
      final context = await pumpApp(tester);
      bool? mutedWhileSending;

      await runRefused(
        tester,
        context,
        room.pushRuleChange(PushRuleState.mentionsOnly),
        whileSending: () => mutedWhileSending = room.isMuted,
      );

      expect(mutedWhileSending, isTrue);
      expect(room.pushRuleState, PushRuleState.notify);
      expect(errorToast(), findsOneWidget);

      await retryAccepted(tester);

      expect(room.pushRuleState, PushRuleState.mentionsOnly);
      expect(server.writes.last, startsWith('PUT'));
      expect(server.writes.last, contains('/pushrules/global/room/'));
    });

    testWidgets('unmutes a room that notified nothing at all', (tester) async {
      final context = await pumpApp(tester);
      await tester.runAsync(
        () => room.pushRuleChange(PushRuleState.dontNotify).apply(),
      );
      expect(room.pushRuleState, PushRuleState.dontNotify);
      final change = room.pushRuleChange(PushRuleState.notify);

      await runRefused(tester, context, change, whileSending: () {});

      expect(room.pushRuleState, PushRuleState.dontNotify);
      await retryAccepted(tester);
      expect(room.pushRuleState, PushRuleState.notify);
      expect(server.writes.last, startsWith('DELETE'));
      expect(server.writes.last, contains('/pushrules/global/override/'));
    });
  });

  group('unreadChange', () {
    testWidgets('marks unread at once, undoes it when refused, Retry', (
      tester,
    ) async {
      final context = await pumpApp(tester);
      bool? unreadWhileSending;

      await runRefused(
        tester,
        context,
        room.unreadChange(),
        whileSending: () => unreadWhileSending = room.markedUnread,
      );

      expect(unreadWhileSending, isTrue);
      expect(room.markedUnread, isFalse);
      expect(errorToast(), findsOneWidget);

      await retryAccepted(tester);

      expect(room.markedUnread, isTrue);
      expect(server.writes.last, contains('/account_data/m.marked_unread'));
    });
  });

  group('readChange', () {
    testWidgets('clears the counters at once, restores them when refused', (
      tester,
    ) async {
      final context = await pumpApp(tester);
      await tester.runAsync(() async {
        await room.unreadChange().apply();
        room.notificationCount = 3;
        room.highlightCount = 1;
      });
      bool? unreadWhileSending;

      await runRefused(
        tester,
        context,
        room.readChange(),
        whileSending: () => unreadWhileSending = room.isUnread,
      );

      expect(unreadWhileSending, isFalse);
      expect(room.notificationCount, 3);
      expect(room.highlightCount, 1);
      expect(room.markedUnread, isTrue);
      expect(errorToast(), findsOneWidget);

      await retryAccepted(tester);

      expect(room.isUnread, isFalse);
      expect(server.writes.last, contains('/account_data/m.marked_unread'));
    });
  });

  testWidgets('an invite is not turned into a joined room by the echo', (
    tester,
  ) async {
    await pumpApp(tester);
    final invite = Room(
      id: '!invite:example.com',
      membership: Membership.invite,
      client: client,
    );
    client.rooms.add(invite);

    await tester.runAsync(() => invite.favouriteChange(true).apply());

    expect(invite.membership, Membership.invite);
  });
}
