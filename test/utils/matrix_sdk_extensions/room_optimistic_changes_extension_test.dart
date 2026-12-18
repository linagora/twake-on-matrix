// ignore_for_file: depend_on_referenced_packages

import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:http/http.dart' as http;
import 'package:matrix/matrix.dart';
import 'package:twake_chat/config/app_config.dart';
import 'package:twake_chat/domain/model/room/room_extension.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/room_local_echo_extension.dart';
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
  String? refuseOnly;
  final List<String> writes = [];
  final Map<String, String> bodies = {};
  final Set<String> _deleted = {};
  Completer<void>? holdNext;
  final Completer<void> held = Completer();

  static final _writePaths = RegExp(
    r'/(tags|pushrules|account_data|read_markers|receipt)(/|$)',
  );

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    if (request.method == 'GET' || !_writePaths.hasMatch(request.url.path)) {
      return _matrix.send(request);
    }
    final write = '${request.method} ${request.url.path}';
    writes.add(write);
    if (request is http.Request) bodies[write] = request.body;
    final hold = holdNext;
    if (hold != null) {
      holdNext = null;
      held.complete();
      await hold.future;
    }
    if (refuse || write.contains(refuseOnly ?? '\u0000')) {
      return _answer(500, '{"errcode":"M_UNKNOWN","error":"down"}');
    }
    if (request.method == 'DELETE' && !_deleted.add(request.url.path)) {
      return _answer(404, '{"errcode":"M_NOT_FOUND","error":"no rule"}');
    }
    return _answer(200, '{}');
  }

  http.StreamedResponse _answer(int status, String body) =>
      http.StreamedResponse(
        Stream.value(body.codeUnits),
        status,
        headers: {'content-type': 'application/json'},
      );
}

extension on OptimisticChange {
  Future<void> applyAndSend() async {
    await apply();
    await send();
  }

  Future<void> sendRefused() async {
    try {
      await send();
    } catch (_) {
      await rollback();
      return;
    }
    fail('The server accepted the change');
  }
}

class _FailingEchoDatabase extends LenientDatabase {
  bool failEchoes = false;

  @override
  Future<void> transaction(Future<void> Function() action) =>
      failEchoes ? Future.error(StateError('store closed')) : action();
}

void main() {
  late _Server server;
  late _FailingEchoDatabase database;
  late Client client;
  late Room room;
  late bool threadsBefore;

  setUp(() {
    threadsBefore = AppConfig.threadsEnabled;
    AppConfig.threadsEnabled = false;
    GetIt.instance.registerSingleton(ResponsiveUtils());
  });

  tearDown(() async {
    resetOptimisticQueue();
    AppConfig.threadsEnabled = threadsBefore;
    await GetIt.instance.reset();
  });

  Future<BuildContext> pumpApp(WidgetTester tester) async {
    await tester.runAsync(() async {
      server = _Server();
      database = _FailingEchoDatabase();
      client = await getClient(database: database, httpClient: server);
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
      () => runOptimistic(
        context,
        [
          OptimisticChange(
            apply: change.apply,
            send: () {
              whileSending();
              return change.send();
            },
            rollback: change.rollback,
          ),
        ],
        client: client,
        canRetry: () => true,
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> retryAccepted(WidgetTester tester) async {
    server.refuse = false;
    server.refuseOnly = null;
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
        () => room.pushRuleChange(PushRuleState.dontNotify).applyAndSend(),
      );
      server.writes.clear();
      expect(room.pushRuleState, PushRuleState.dontNotify);
      final change = room.pushRuleChange(PushRuleState.notify);

      await runRefused(tester, context, change, whileSending: () {});

      expect(room.pushRuleState, PushRuleState.dontNotify);
      await retryAccepted(tester);
      expect(room.pushRuleState, PushRuleState.notify);
      expect(server.writes.last, startsWith('DELETE'));
      expect(server.writes.last, contains('/pushrules/global/override/'));
    });

    testWidgets('a refused new rule leaves the old one in place', (
      tester,
    ) async {
      final context = await pumpApp(tester);
      await tester.runAsync(
        () => room.pushRuleChange(PushRuleState.dontNotify).applyAndSend(),
      );
      server.writes.clear();
      server.refuseOnly = 'PUT';

      await tester.runAsync(
        () => runOptimistic(
          context,
          [room.pushRuleChange(PushRuleState.mentionsOnly)],
          client: client,
          canRetry: () => true,
        ),
      );
      await tester.pumpAndSettle();

      expect(room.pushRuleState, PushRuleState.dontNotify);
      expect(server.writes, hasLength(1));
      expect(server.writes.single, startsWith('PUT'));

      await retryAccepted(tester);

      expect(room.pushRuleState, PushRuleState.mentionsOnly);
      expect(errorToast(), findsNothing);
      expect(server.writes[1], startsWith('PUT'));
      expect(server.writes[1], contains('/pushrules/global/room/'));
      expect(server.writes.last, startsWith('DELETE'));
      expect(server.writes.last, contains('/pushrules/global/override/'));
    });

    testWidgets('Retry finishes a mute whose new rule already landed', (
      tester,
    ) async {
      final context = await pumpApp(tester);
      await tester.runAsync(
        () => room.pushRuleChange(PushRuleState.dontNotify).applyAndSend(),
      );
      server.writes.clear();
      server.refuseOnly = 'DELETE';

      await tester.runAsync(
        () => runOptimistic(
          context,
          [room.pushRuleChange(PushRuleState.mentionsOnly)],
          client: client,
          canRetry: () => true,
        ),
      );
      await tester.pumpAndSettle();
      expect(room.pushRuleState, PushRuleState.dontNotify);

      await retryAccepted(tester);

      expect(room.pushRuleState, PushRuleState.mentionsOnly);
      expect(errorToast(), findsNothing);
      expect(server.writes.last, startsWith('DELETE'));
      expect(server.writes.last, contains('/pushrules/global/override/'));
    });
  });

  group('pushRuleChange with the Suppress @room rule', () {
    const suppressPath =
        '/pushrules/global/override/'
        'app.twake.chat.suppress_room_mention.';

    Future<void> seedSuppressRule(
      WidgetTester tester, {
      required List<Object?> actions,
      bool mentionsOnly = false,
    }) => tester.runAsync(() async {
      final suppressRule = {
        'rule_id': 'app.twake.chat.suppress_room_mention.${room.id}',
        'actions': actions,
        'default': false,
        'enabled': true,
        'conditions': [
          {'kind': 'event_match', 'key': 'content.body', 'pattern': '@room'},
        ],
      };
      await client.handleSync(
        SyncUpdate(
          nextBatch: '',
          accountData: [
            BasicEvent(
              type: EventTypes.PushRules,
              content: {
                'global': {
                  'override': [suppressRule],
                  if (mentionsOnly)
                    'room': [
                      {
                        'rule_id': room.id,
                        'actions': <Object?>[],
                        'default': false,
                        'enabled': true,
                      },
                    ],
                },
              },
            ),
          ],
        ),
      );
    });

    Future<void> change(WidgetTester tester, PushRuleState state) async {
      await tester.runAsync(() => room.pushRuleChange(state).applyAndSend());
    }

    Iterable<String> suppressWrites() =>
        server.writes.where((write) => write.contains(suppressPath));

    Object? suppressActions() =>
        jsonDecode(server.bodies[suppressWrites().single]!)['actions'];

    const notifyActions = [
      'notify',
      {'set_tweak': 'sound', 'value': 'default'},
    ];

    testWidgets('Mentions only removes the actions of a notifying rule', (
      tester,
    ) async {
      await pumpApp(tester);
      await seedSuppressRule(tester, actions: notifyActions);

      await change(tester, PushRuleState.mentionsOnly);

      expect(suppressWrites().single, startsWith('PUT'));
      expect(suppressWrites().single, endsWith('/actions'));
      expect(suppressActions(), isEmpty);
    });

    testWidgets('Nothing removes the actions of a notifying rule', (
      tester,
    ) async {
      await pumpApp(tester);
      await seedSuppressRule(tester, actions: notifyActions);

      await change(tester, PushRuleState.dontNotify);

      expect(suppressActions(), isEmpty);
    });

    testWidgets('All makes a silent rule notify with the default sound', (
      tester,
    ) async {
      await pumpApp(tester);
      await seedSuppressRule(tester, actions: const [], mentionsOnly: true);
      expect(room.pushRuleState, PushRuleState.mentionsOnly);

      await change(tester, PushRuleState.notify);

      expect(suppressActions(), notifyActions);
    });

    testWidgets(
      'a refused rule write rolls the level back and Retry redoes it',
      (tester) async {
        final context = await pumpApp(tester);
        await seedSuppressRule(tester, actions: notifyActions);
        server.refuseOnly = 'suppress_room_mention';

        await tester.runAsync(
          () => runOptimistic(
            context,
            [room.pushRuleChange(PushRuleState.mentionsOnly)],
            client: client,
            canRetry: () => true,
          ),
        );
        await tester.pumpAndSettle();

        expect(room.pushRuleState, PushRuleState.notify);
        expect(errorToast(), findsOneWidget);

        server.writes.clear();
        await retryAccepted(tester);

        expect(room.pushRuleState, PushRuleState.mentionsOnly);
        expect(errorToast(), findsNothing);
        expect(suppressActions(), isEmpty);
      },
    );

    testWidgets('Retry rewrites the rule after sync brought the level back', (
      tester,
    ) async {
      final context = await pumpApp(tester);
      await seedSuppressRule(tester, actions: notifyActions);
      server.refuseOnly = 'suppress_room_mention';
      await tester.runAsync(
        () => runOptimistic(
          context,
          [room.pushRuleChange(PushRuleState.mentionsOnly)],
          client: client,
          canRetry: () => true,
        ),
      );
      await tester.pumpAndSettle();

      await tester.runAsync(
        () => room.echoPushRuleState(PushRuleState.mentionsOnly),
      );
      server.writes.clear();
      await retryAccepted(tester);

      expect(suppressActions(), isEmpty);
    });

    testWidgets('a level set from the room info screen rewrites the rule', (
      tester,
    ) async {
      await pumpApp(tester);
      await seedSuppressRule(tester, actions: notifyActions);

      await tester.runAsync(
        () => room.changePushRuleState(PushRuleState.mentionsOnly),
      );

      expect(suppressActions(), isEmpty);
    });

    testWidgets('writes nothing for the rule when it does not exist', (
      tester,
    ) async {
      await pumpApp(tester);

      await change(tester, PushRuleState.mentionsOnly);
      await change(tester, PushRuleState.dontNotify);
      await change(tester, PushRuleState.notify);

      expect(suppressWrites(), isEmpty);
    });

    testWidgets('the rule is not read as the level of the room', (
      tester,
    ) async {
      await pumpApp(tester);

      await seedSuppressRule(tester, actions: const []);

      expect(room.pushRuleState, PushRuleState.notify);
      expect(room.isMuted, isFalse);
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

  group('readChange send', () {
    Event lastEventFrom(String sender) => Event(
      content: {'msgtype': 'm.text', 'body': 'hi'},
      type: EventTypes.Message,
      eventId: r'$last',
      senderId: sender,
      originServerTs: DateTime.now(),
      room: room,
    );

    Iterable<String> receipts() =>
        server.writes.where((write) => write.contains('/read_markers'));

    testWidgets('a room without a last event only clears marked unread', (
      tester,
    ) async {
      await pumpApp(tester);
      await tester.runAsync(() async {
        await room.unreadChange().apply();
        await room.readChange().applyAndSend();
      });

      expect(receipts(), isEmpty);
      expect(server.writes.last, contains('/account_data/m.marked_unread'));
    });

    testWidgets('an unread room gets a receipt on its last event', (
      tester,
    ) async {
      await pumpApp(tester);
      room.lastEvent = lastEventFrom('@bob:example.com');
      room.notificationCount = 1;

      await tester.runAsync(() => room.readChange().applyAndSend());

      expect(receipts(), hasLength(1));
    });

    testWidgets('a manually unread room with an own last event gets one too', (
      tester,
    ) async {
      await pumpApp(tester);
      room.lastEvent = lastEventFrom(client.userID!);
      await tester.runAsync(() => room.unreadChange().apply());

      await tester.runAsync(() => room.readChange().applyAndSend());

      expect(receipts(), hasLength(1));
      expect(server.writes.last, contains('/account_data/m.marked_unread'));
    });
  });

  group('readChange', () {
    testWidgets('keeps the counters cleared once the receipt landed', (
      tester,
    ) async {
      final context = await pumpApp(tester);
      room.lastEvent = Event(
        content: {'msgtype': 'm.text', 'body': 'hi'},
        type: EventTypes.Message,
        eventId: r'$last',
        senderId: '@bob:example.com',
        originServerTs: DateTime.now(),
        room: room,
      );
      await tester.runAsync(() async {
        await room.unreadChange().applyAndSend();
        room.notificationCount = 2;
      });
      server.refuseOnly = 'm.marked_unread';

      await tester.runAsync(
        () => runOptimistic(
          context,
          [room.readChange()],
          client: client,
          canRetry: () => true,
        ),
      );
      await tester.pumpAndSettle();

      expect(
        server.writes.where((write) => write.contains('/read_markers')),
        hasLength(1),
      );
      expect(room.notificationCount, 0);
      expect(room.markedUnread, isTrue);
      expect(errorToast(), findsOneWidget);
    });

    testWidgets('clears the counters at once, restores them when refused', (
      tester,
    ) async {
      final context = await pumpApp(tester);
      await tester.runAsync(() async {
        await room.unreadChange().applyAndSend();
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

  group('three changes in flight', () {
    testWidgets('pin, unpin, pin: first refused, rest accepted, stays pinned', (
      tester,
    ) async {
      await pumpApp(tester);
      final changes = [
        room.favouriteChange(true),
        room.favouriteChange(false),
        room.favouriteChange(true),
      ];

      await tester.runAsync(() async {
        for (final change in changes) {
          await change.apply();
        }
        server.refuse = true;
        await changes[0].sendRefused();
        server.refuse = false;
        await changes[1].send();
        await changes[2].send();
      });

      expect(room.isFavourite, isTrue);
    });

    testWidgets('unread, read, unread: first refused, rest accepted, unread', (
      tester,
    ) async {
      await pumpApp(tester);
      final changes = [
        room.unreadChange(),
        room.readChange(),
        room.unreadChange(),
      ];

      await tester.runAsync(() async {
        for (final change in changes) {
          await change.apply();
        }
        server.refuse = true;
        await changes[0].sendRefused();
        server.refuse = false;
        await changes[1].send();
        await changes[2].send();
      });

      expect(room.markedUnread, isTrue);
    });
  });

  testWidgets('a read whose rollback echo failed lets the next one roll back', (
    tester,
  ) async {
    await pumpApp(tester);
    await tester.runAsync(() => room.unreadChange().applyAndSend());
    room.notificationCount = 2;
    final read = room.readChange();
    final nextRead = room.readChange();

    await tester.runAsync(() async {
      await read.apply();
      server.refuse = true;
      await expectLater(read.send(), throwsA(anything));
      database.failEchoes = true;
      await expectLater(read.rollback(), throwsA(anything));
      database.failEchoes = false;
      server.refuse = false;
      await room.unreadChange().applyAndSend();
      await nextRead.apply();
      server.refuse = true;
      await nextRead.sendRefused();
    });

    expect(room.markedUnread, isTrue);
  });

  testWidgets('runOptimistic answers a second run only after the first one', (
    tester,
  ) async {
    final context = await pumpApp(tester);
    server.refuseOnly = 'PUT';

    await tester.runAsync(() async {
      final release = server.holdNext = Completer<void>();
      final first = runOptimistic(
        context,
        [room.favouriteChange(true)],
        client: client,
        canRetry: () => true,
      );
      await server.held.future;
      final second = runOptimistic(
        context,
        [room.favouriteChange(false)],
        client: client,
        canRetry: () => true,
      );
      await Future.delayed(const Duration(milliseconds: 50));
      expect(server.writes, hasLength(1));
      release.complete();
      await Future.wait([first, second]);
    });
    await tester.pumpAndSettle();

    expect(server.writes, [startsWith('PUT'), startsWith('DELETE')]);
    expect(room.isFavourite, isFalse);
    expect(errorToast(), findsOneWidget);
  });

  testWidgets('a retried read rolls back to the counts of the retry', (
    tester,
  ) async {
    await pumpApp(tester);
    final change = room.readChange();
    room.notificationCount = 1;

    await tester.runAsync(() async {
      await change.apply();
      await change.rollback();
    });
    expect(room.notificationCount, 1);

    room.notificationCount = 2;
    await tester.runAsync(() async {
      await change.apply();
      await change.rollback();
    });
    expect(room.notificationCount, 2);
  });

  testWidgets('a refused mark unread keeps a room that was already unread', (
    tester,
  ) async {
    await pumpApp(tester);
    await tester.runAsync(() => room.unreadChange().apply());
    final change = room.unreadChange();

    await tester.runAsync(() async {
      await change.apply();
      await change.rollback();
    });

    expect(room.markedUnread, isTrue);
  });

  group('two changes in flight', () {
    Future<void> applyBoth(
      WidgetTester tester,
      OptimisticChange first,
      OptimisticChange second,
    ) => tester.runAsync(() async {
      await first.apply();
      await second.apply();
    });

    testWidgets('pin then unpin, both refused, leaves the room unpinned', (
      tester,
    ) async {
      await pumpApp(tester);
      final pin = room.favouriteChange(true);
      final unpin = room.favouriteChange(false);
      await applyBoth(tester, pin, unpin);
      server.refuse = true;

      await tester.runAsync(() async {
        await pin.sendRefused();
        await unpin.sendRefused();
      });

      expect(room.isFavourite, isFalse);
    });

    testWidgets('pin lands, unpin refused, leaves the room pinned', (
      tester,
    ) async {
      await pumpApp(tester);
      final pin = room.favouriteChange(true);
      final unpin = room.favouriteChange(false);
      await applyBoth(tester, pin, unpin);

      await tester.runAsync(() async {
        await pin.send();
        server.refuse = true;
        await unpin.sendRefused();
      });

      expect(room.isFavourite, isTrue);
    });

    testWidgets('mute then unmute, both refused, leaves the room notifying', (
      tester,
    ) async {
      await pumpApp(tester);
      final mute = room.pushRuleChange(PushRuleState.mentionsOnly);
      final unmute = room.pushRuleChange(PushRuleState.notify);
      await applyBoth(tester, mute, unmute);
      server.refuse = true;

      await tester.runAsync(() async {
        await mute.sendRefused();
        await unmute.sendRefused();
      });

      expect(room.pushRuleState, PushRuleState.notify);
    });

    testWidgets('read then unread, both refused, leaves the room unread', (
      tester,
    ) async {
      await pumpApp(tester);
      await tester.runAsync(() => room.unreadChange().applyAndSend());
      final read = room.readChange();
      final unread = room.unreadChange();
      await applyBoth(tester, read, unread);
      server.refuse = true;

      await tester.runAsync(() async {
        await read.sendRefused();
        await unread.sendRefused();
      });

      expect(room.markedUnread, isTrue);
    });

    testWidgets('unread then read, both refused, leaves the room read', (
      tester,
    ) async {
      await pumpApp(tester);
      final unread = room.unreadChange();
      final read = room.readChange();
      await applyBoth(tester, unread, read);
      server.refuse = true;

      await tester.runAsync(() async {
        await unread.sendRefused();
        await read.sendRefused();
      });

      expect(room.markedUnread, isFalse);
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
