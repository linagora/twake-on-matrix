import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/utils/share_targets.dart';

import '../fake_client.dart';
import 'share_test_support.dart';

/// Need: the system share sheet lists the recent chats of Twake Chat as direct
/// targets (at most 5, all accounts); a pick opens that room with the file
/// ready. Android shortcut ids are "<roomId> <userId>", iOS gives a bare
/// roomId.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final now = testNow;
  late Client alice;
  late Client bob;

  setUp(() async {
    alice = await getClient();
    bob = FakeAccount('@bob:other.org');
  });

  List<String> ids(List<ShareTarget> targets) =>
      targets.map((t) => t.roomId).toList();

  group('pickShareTargets', () {
    test('offers a joined room with its name, avatar and account', () {
      final avatar = Uri.parse('mxc://example.org/abc');
      final room = addTestRoom(
        alice,
        '!a:example.org',
        lastActivity: now.subtract(const Duration(hours: 1)),
      );
      setName(room, 'Team');
      setAvatar(room, avatar);

      final targets = pickShareTargets([alice], now);

      expect(targets, hasLength(1));
      expect(targets.single.roomId, '!a:example.org');
      expect(targets.single.userId, alice.userID);
      expect(targets.single.name, 'Team');
      expect(targets.single.avatarUrl, avatar);
    });

    test('a room without avatar has a null avatarUrl', () {
      addTestRoom(alice, '!a:example.org', lastActivity: now);

      expect(pickShareTargets([alice], now).single.avatarUrl, isNull);
    });

    test('offers at most 5 targets, the most recent ones', () {
      for (var i = 0; i < 8; i++) {
        addTestRoom(
          alice,
          '!r$i:example.org',
          lastActivity: now.subtract(Duration(hours: i + 1)),
        );
      }

      expect(ids(pickShareTargets([alice], now)), [
        '!r0:example.org',
        '!r1:example.org',
        '!r2:example.org',
        '!r3:example.org',
        '!r4:example.org',
      ]);
    });

    test('puts a favourite before a more recent room', () {
      addTestRoom(alice, '!recent:example.org', lastActivity: now);
      makeFavourite(
        addTestRoom(
          alice,
          '!fav:example.org',
          lastActivity: now.subtract(const Duration(days: 3)),
        ),
      );

      expect(ids(pickShareTargets([alice], now)), [
        '!fav:example.org',
        '!recent:example.org',
      ]);
    });

    test('never offers a space', () {
      makeSpace(addTestRoom(alice, '!space:example.org', lastActivity: now));
      addTestRoom(alice, '!room:example.org', lastActivity: now);

      expect(ids(pickShareTargets([alice], now)), ['!room:example.org']);
    });

    test('never offers an invitation not yet accepted', () {
      addTestRoom(
        alice,
        '!invite:example.org',
        lastActivity: now,
        membership: Membership.invite,
      );

      expect(pickShareTargets([alice], now), isEmpty);
    });

    test('never offers a room quiet for more than 30 days', () {
      addTestRoom(
        alice,
        '!old:example.org',
        lastActivity: now.subtract(const Duration(days: 31)),
      );
      addTestRoom(
        alice,
        '!fresh:example.org',
        lastActivity: now.subtract(const Duration(days: 29)),
      );

      expect(ids(pickShareTargets([alice], now)), ['!fresh:example.org']);
    });

    test('a favourite quiet for more than 30 days is not offered either', () {
      makeFavourite(
        addTestRoom(
          alice,
          '!oldfav:example.org',
          lastActivity: now.subtract(const Duration(days: 45)),
        ),
      );

      expect(pickShareTargets([alice], now), isEmpty);
    });

    test('offers nothing without any account or room', () {
      expect(pickShareTargets(const [], now), isEmpty);
      expect(pickShareTargets([alice], now), isEmpty);
    });

    test('merges the accounts by last activity and keeps each user id', () {
      addTestRoom(
        alice,
        '!a1:example.org',
        lastActivity: now.subtract(const Duration(hours: 1)),
      );
      addTestRoom(
        alice,
        '!a2:example.org',
        lastActivity: now.subtract(const Duration(hours: 5)),
      );
      addTestRoom(
        bob,
        '!b1:example.org',
        lastActivity: now.subtract(const Duration(hours: 3)),
      );

      final targets = pickShareTargets([alice, bob], now);

      expect(ids(targets), [
        '!a1:example.org',
        '!b1:example.org',
        '!a2:example.org',
      ]);
      expect(targets.map((t) => t.userId), [
        alice.userID,
        bob.userID,
        alice.userID,
      ]);
    });

    test('the cap of 5 holds across accounts', () {
      for (var i = 0; i < 4; i++) {
        addTestRoom(
          alice,
          '!a$i:example.org',
          lastActivity: now.subtract(Duration(hours: 2 * i + 1)),
        );
        addTestRoom(
          bob,
          '!b$i:example.org',
          lastActivity: now.subtract(Duration(hours: 2 * i + 2)),
        );
      }

      expect(
        ids(pickShareTargets([alice, bob], now)),
        ['!a0', '!b0', '!a1', '!b1', '!a2'].map((s) => '$s:example.org'),
      );
    });
  });

  group('resolveShareTarget', () {
    test('a compound id opens that room on the account named in it', () {
      final room = addTestRoom(bob, '!r:example.org');

      final found = resolveShareTarget('!r:example.org ${bob.userID}', [
        alice,
        bob,
      ], alice);

      expect(found?.client, same(bob));
      expect(found?.room, same(room));
    });

    test('a compound id never falls back to another account with the room', () {
      addTestRoom(alice, '!r:example.org');

      expect(
        resolveShareTarget('!r:example.org ${bob.userID}', [alice, bob], alice),
        isNull,
      );
    });

    test('a bare room id (iOS) opens on the active account when it has it', () {
      final room = addTestRoom(alice, '!r:example.org');
      addTestRoom(bob, '!r:example.org');

      final found = resolveShareTarget('!r:example.org', [bob, alice], alice);

      expect(found?.client, same(alice));
      expect(found?.room, same(room));
    });

    test('a bare room id opens on the other account that has it', () {
      final room = addTestRoom(bob, '!r:example.org');

      final found = resolveShareTarget('!r:example.org', [alice, bob], alice);

      expect(found?.client, same(bob));
      expect(found?.room, same(room));
    });

    test('a bare room id without active account takes the first holder', () {
      final room = addTestRoom(alice, '!r:example.org');

      final found = resolveShareTarget('!r:example.org', [alice, bob], null);

      expect(found?.room, same(room));
    });

    test('a room the account is not in any more resolves to nothing', () {
      addTestRoom(alice, '!r:example.org', membership: Membership.leave);
      addTestRoom(alice, '!i:example.org', membership: Membership.invite);

      expect(
        resolveShareTarget('!r:example.org ${alice.userID}', [alice], alice),
        isNull,
      );
      expect(resolveShareTarget('!i:example.org', [alice], alice), isNull);
    });

    test('an unknown room resolves to nothing', () {
      addTestRoom(alice, '!other:example.org');

      expect(
        resolveShareTarget('!r:example.org ${alice.userID}', [alice], alice),
        isNull,
      );
      expect(resolveShareTarget('!r:example.org', [alice, bob], alice), isNull);
    });

    test('an account that is not logged in resolves to nothing', () {
      addTestRoom(alice, '!r:example.org');

      expect(
        resolveShareTarget('!r:example.org @ghost:example.org', [alice], alice),
        isNull,
      );
    });

    test('no id, an empty id or garbage resolves to nothing', () {
      addTestRoom(alice, '!r:example.org');

      expect(resolveShareTarget(null, [alice], alice), isNull);
      expect(resolveShareTarget('', [alice], alice), isNull);
      expect(resolveShareTarget('garbage', [alice], alice), isNull);
      expect(resolveShareTarget('!r:example.org', const [], null), isNull);
    });
  });

  group('parseShareTargetId', () {
    test('a compound id gives the room and the account', () {
      final parsed = parseShareTargetId('!room:example.org @me:example.org');

      expect(parsed?.roomId, '!room:example.org');
      expect(parsed?.userId, '@me:example.org');
    });

    test('a bare room id (iOS) has no account', () {
      final parsed = parseShareTargetId('!room:example.org');

      expect(parsed?.roomId, '!room:example.org');
      expect(parsed?.userId, isNull);
    });

    test('null, empty or not a room id gives nothing', () {
      expect(parseShareTargetId(null), isNull);
      expect(parseShareTargetId(''), isNull);
      expect(parseShareTargetId('   '), isNull);
      expect(parseShareTargetId('garbage'), isNull);
      expect(parseShareTargetId('room:example.org @me:example.org'), isNull);
    });
  });

  group('shareTargetId', () {
    test('is the room id and the user id separated by a space', () {
      const target = ShareTarget(
        roomId: '!room:example.org',
        userId: '@me:example.org',
        name: 'Team',
      );

      expect(shareTargetId(target), '!room:example.org @me:example.org');
    });

    test('round-trips through parseShareTargetId', () {
      const target = ShareTarget(
        roomId: '!room:example.org',
        userId: '@me:example.org',
        name: 'Team',
      );

      final parsed = parseShareTargetId(shareTargetId(target));

      expect(parsed?.roomId, target.roomId);
      expect(parsed?.userId, target.userId);
    });
  });
}
