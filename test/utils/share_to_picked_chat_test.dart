import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/config/go_routes/app_routes.dart';
import 'package:twake_chat/utils/share_to_target.dart';
import 'package:twake_chat/widgets/layouts/agruments/switch_active_account_body_args.dart';
import 'package:twake_chat/widgets/set_active_client_state.dart';

import '../fake_client.dart';
import 'share_test_support.dart';

/// Need (PR #4072, review of the share to a picked chat): the chat picked in
/// the share sheet gets the share only when that is safe, else the picker
/// opens (the function answers null).
/// - with an app PIN set nothing is sent nor opened: the lock page only covers
///   the app, which keeps running behind it;
/// - no such chat, a chat the user cannot post in, the app away from its
///   rooms, a failed account switch: the picker too;
/// - a chat of another account makes that account active, and the caller is
///   told (so that the shell follows); the same account is not switched.
/// - a launcher shortcut opens the room on its account and sends nothing; a
///   room that is gone opens nothing and switches nothing.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Client alice;
  late Client bob;
  late List<Client> switched;

  setUp(() async {
    alice = await getClient();
    bob = FakeAccount('@bob:other.org');
    switched = [];
  });

  Future<SetActiveClientState> switcher(Client client) async {
    switched.add(client);
    return SetActiveClientState.success;
  }

  ShareAccounts accounts([
    Future<SetActiveClientState> Function(Client)? setActive,
  ]) => ShareAccounts(
    clients: [alice, bob],
    activeClient: alice,
    setActiveClient: setActive ?? switcher,
  );

  Future<TargetRoute?> pick(
    String? rawId, {
    PendingShare? share,
    bool onRoomsPage = true,
    bool pin = false,
    Future<SetActiveClientState> Function(Client)? setActive,
  }) => accounts(setActive).shareToPickedChat(
    rawId: rawId,
    share: share ?? text('hello'),
    onRoomsPage: onRoomsPage,
    hasAppPin: () async => pin,
  );

  group('a share to a picked chat', () {
    test('goes to that chat on the active account, without a switch', () async {
      final room = addRecordingRoom(alice, '!a:example.org');

      final target = await pick('!a:example.org ${alice.userID}');

      expect(bodies(room), ['hello']);
      expect(target?.route.roomid, '!a:example.org');
      expect(target?.switchedTo, isNull);
      expect(switched, isEmpty);
    });

    test('to a chat of another account makes it active and says so', () async {
      final room = addRecordingRoom(bob, '!b:other.org');

      final target = await pick('!b:other.org ${bob.userID}');

      expect(switched, [bob]);
      expect(bodies(room), ['hello']);
      expect(target?.switchedTo, same(bob));
    });

    test('with files opens the room with them, sending nothing', () async {
      final room = addRecordingRoom(alice, '!a:example.org');

      final target = await pick(
        '!a:example.org ${alice.userID}',
        share: file('a.pdf'),
      );

      expect(room.sent, isEmpty);
      expect(fileNames(target?.route), ['a.pdf']);
    });

    test('with an app PIN set sends no text: the picker opens', () async {
      final room = addRecordingRoom(alice, '!a:example.org');

      final target = await pick('!a:example.org ${alice.userID}', pin: true);

      expect(target, isNull);
      expect(room.sent, isEmpty);
    });

    test('with an app PIN set opens no room with files: the picker', () async {
      addRecordingRoom(alice, '!a:example.org');

      final target = await pick(
        '!a:example.org ${alice.userID}',
        share: file('a.pdf'),
        pin: true,
      );

      expect(target, isNull);
    });

    test(
      'with an app PIN set sends nothing to another account either',
      () async {
        final room = addRecordingRoom(bob, '!b:other.org');

        final target = await pick('!b:other.org ${bob.userID}', pin: true);

        expect(target, isNull);
        expect(room.sent, isEmpty);
        expect(switched, isEmpty);
      },
    );

    test('to an unknown room opens the picker', () async {
      expect(await pick('!gone:example.org ${alice.userID}'), isNull);
    });

    test('to a room the user cannot post in opens the picker', () async {
      final room = addRecordingRoom(alice, '!a:example.org');
      makeReadOnly(room);

      final target = await pick('!a:example.org ${alice.userID}');

      expect(target, isNull);
      expect(room.sent, isEmpty);
    });

    test(
      'to a room of another account the user cannot post in: no switch',
      () async {
        makeReadOnly(addRecordingRoom(bob, '!b:other.org'));

        final target = await pick('!b:other.org ${bob.userID}');

        expect(target, isNull);
        expect(switched, isEmpty);
      },
    );

    test('to an upgraded room opens the picker', () async {
      final room = addRecordingRoom(alice, '!a:example.org');
      makeUpgraded(room);

      expect(await pick('!a:example.org ${alice.userID}'), isNull);
      expect(room.sent, isEmpty);
    });

    test('away from the rooms page opens the picker', () async {
      final room = addRecordingRoom(alice, '!a:example.org');

      final target = await pick(
        '!a:example.org ${alice.userID}',
        onRoomsPage: false,
      );

      expect(target, isNull);
      expect(room.sent, isEmpty);
    });

    test('away from the rooms page switches no account', () async {
      final room = addRecordingRoom(bob, '!b:other.org');

      final target = await pick(
        '!b:other.org ${bob.userID}',
        onRoomsPage: false,
      );

      expect(target, isNull);
      expect(switched, isEmpty);
      expect(room.sent, isEmpty);
    });

    test(
      'when the account switch throws opens the picker, sends nothing',
      () async {
        final room = addRecordingRoom(bob, '!b:other.org');

        final target = await pick(
          '!b:other.org ${bob.userID}',
          setActive: (_) async => throw StateError('boom'),
        );

        expect(target, isNull);
        expect(room.sent, isEmpty);
      },
    );

    test(
      'when the account switch fails opens the picker, sends nothing',
      () async {
        final room = addRecordingRoom(bob, '!b:other.org');

        final target = await pick(
          '!b:other.org ${bob.userID}',
          setActive: (_) async => SetActiveClientState.unavailable,
        );

        expect(target, isNull);
        expect(room.sent, isEmpty);
      },
    );
  });

  group('a launcher shortcut', () {
    Future<TargetRoute?> open(String? rawId) =>
        accounts().routeOfShortcut(rawId);

    test('opens the room of the active account, no switch, no send', () async {
      final room = addRecordingRoom(alice, '!a:example.org');

      final target = await open('!a:example.org ${alice.userID}');

      expect(target?.route.roomid, '!a:example.org');
      expect(target?.route.$extra, isNull);
      expect(target?.switchedTo, isNull);
      expect(switched, isEmpty);
      expect(room.sent, isEmpty);
    });

    test('of another account makes it active and says so', () async {
      final room = addRecordingRoom(bob, '!b:other.org');

      final target = await open('!b:other.org ${bob.userID}');

      expect(switched, [bob]);
      expect(target?.route.roomid, '!b:other.org');
      expect(target?.switchedTo, same(bob));
      expect(room.sent, isEmpty);
    });

    test('whose room is gone opens nothing and switches nothing', () async {
      addRecordingRoom(alice, '!a:example.org');

      final target = await open('!a:example.org ${bob.userID}');

      expect(target, isNull);
      expect(switched, isEmpty);
    });

    test('whose account does not become active opens nothing', () async {
      addRecordingRoom(bob, '!b:other.org');

      final target = await accounts(
        (_) async => SetActiveClientState.superseded,
      ).routeOfShortcut('!b:other.org ${bob.userID}');

      expect(target, isNull);
    });

    test('without an id opens nothing', () async {
      expect(await open(null), isNull);
    });
  });

  group('opening the route of a share', () {
    late List<(String, Object?)> visited;

    void go(String location, {Object? extra}) => visited.add((location, extra));

    setUp(() => visited = []);

    testWidgets('after a switch, the chat list first with the new account, '
        'then the room', (tester) async {
      final room = addRecordingRoom(bob, '!b:other.org');
      final target = (
        route: RoomRoute(roomid: room.id),
        switchedTo: bob as Client?,
      );

      final opening = openTargetRoute(target, go);
      await tester.pump();
      await opening;

      expect(visited, hasLength(2));
      expect(visited.first.$1, const RoomsRoute().location);
      final args = visited.first.$2 as SwitchActiveAccountBodyArgs;
      expect(args.newActiveClient, same(bob));
      expect(visited.last.$1, RoomRoute(roomid: room.id).location);
    });

    testWidgets('on the same account, one navigation only', (tester) async {
      const route = RoomRoute(roomid: '!a:example.org');

      await openTargetRoute((route: route, switchedTo: null), go);

      expect(visited.map((v) => v.$1), [route.location]);
    });
  });

  group('the logs of a share', () {
    test('hold neither the text nor the file names', () {
      Logs().level = Level.verbose;
      Logs().outputEvents.clear();
      final room = addRecordingRoom(alice, '!a:example.org');

      shareToRoom(room, text('my secret text'));
      shareToRoom(room, file('secret-name.pdf'));

      final logged = Logs().outputEvents.map(
        (e) => '${e.title} ${e.exception}',
      );
      expect(logged, isNotEmpty);
      expect(logged, everyElement(isNot(contains('secret'))));
    });
  });
}
