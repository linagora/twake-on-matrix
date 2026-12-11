import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/utils/share_targets.dart';

import '../fake_client.dart';

/// Need: the system share sheet lists the recent chats of Twake Chat as direct
/// targets (at most 5, all accounts); a pick opens that room with the file
/// ready. Android shortcut ids are "<roomId> <userId>", iOS gives a bare
/// roomId.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final now = DateTime.utc(2026, 12, 11, 12);
  late Client alice;
  late Client bob;

  setUp(() async {
    alice = await getClient();
    bob = _Account('@bob:other.org');
  });

  /// Adds a room to [client]; [lastActivity] null = no message at all.
  Room addRoom(
    Client client,
    String id, {
    String name = 'A room',
    DateTime? lastActivity,
    Membership membership = Membership.join,
    bool isSpace = false,
    bool favourite = false,
    Uri? avatar,
  }) {
    final room = Room(
      id: id,
      client: client,
      membership: membership,
      roomAccountData: favourite
          ? {
              'm.tag': BasicEvent(
                type: 'm.tag',
                content: {
                  'tags': {'m.favourite': <String, Object?>{}},
                },
              ),
            }
          : null,
    );
    void state(String type, Map<String, Object?> content) => room.setState(
      Event(
        eventId: '\$$type$id',
        stateKey: '',
        type: type,
        content: content,
        room: room,
        senderId: '@x:example.org',
        originServerTs: lastActivity ?? now,
      ),
    );
    state(EventTypes.RoomName, {'name': name});
    if (isSpace) state(EventTypes.RoomCreate, {'type': 'm.space'});
    if (avatar != null) {
      state(EventTypes.RoomAvatar, {'url': avatar.toString()});
    }
    if (lastActivity != null) {
      room.lastEvent = Event(
        eventId: '\$msg$id',
        type: EventTypes.Message,
        content: {'msgtype': 'm.text', 'body': 'hi'},
        room: room,
        senderId: '@x:example.org',
        originServerTs: lastActivity,
      );
    }
    client.rooms.add(room);
    return room;
  }

  List<String> ids(List<ShareTarget> targets) =>
      targets.map((t) => t.roomId).toList();

  group('pickShareTargets', () {
    test('offers a joined room with its name, avatar and account', () {
      final avatar = Uri.parse('mxc://example.org/abc');
      addRoom(
        alice,
        '!a:example.org',
        name: 'Team',
        lastActivity: now.subtract(const Duration(hours: 1)),
        avatar: avatar,
      );

      final targets = pickShareTargets([alice], now);

      expect(targets, hasLength(1));
      expect(targets.single.roomId, '!a:example.org');
      expect(targets.single.userId, alice.userID);
      expect(targets.single.name, 'Team');
      expect(targets.single.avatarUrl, avatar);
    });

    test('a room without avatar has a null avatarUrl', () {
      addRoom(alice, '!a:example.org', lastActivity: now);

      expect(pickShareTargets([alice], now).single.avatarUrl, isNull);
    });

    test('offers at most 5 targets, the most recent ones', () {
      for (var i = 0; i < 8; i++) {
        addRoom(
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
      addRoom(alice, '!recent:example.org', lastActivity: now);
      addRoom(
        alice,
        '!fav:example.org',
        lastActivity: now.subtract(const Duration(days: 3)),
        favourite: true,
      );

      expect(ids(pickShareTargets([alice], now)), [
        '!fav:example.org',
        '!recent:example.org',
      ]);
    });

    test('never offers a space', () {
      addRoom(alice, '!space:example.org', lastActivity: now, isSpace: true);
      addRoom(alice, '!room:example.org', lastActivity: now);

      expect(ids(pickShareTargets([alice], now)), ['!room:example.org']);
    });

    test('never offers an invitation not yet accepted', () {
      addRoom(
        alice,
        '!invite:example.org',
        lastActivity: now,
        membership: Membership.invite,
      );

      expect(pickShareTargets([alice], now), isEmpty);
    });

    test('never offers a room quiet for more than 30 days', () {
      addRoom(
        alice,
        '!old:example.org',
        lastActivity: now.subtract(const Duration(days: 31)),
      );
      addRoom(
        alice,
        '!fresh:example.org',
        lastActivity: now.subtract(const Duration(days: 29)),
      );

      expect(ids(pickShareTargets([alice], now)), ['!fresh:example.org']);
    });

    test('a favourite quiet for more than 30 days is not offered either', () {
      addRoom(
        alice,
        '!oldfav:example.org',
        lastActivity: now.subtract(const Duration(days: 45)),
        favourite: true,
      );

      expect(pickShareTargets([alice], now), isEmpty);
    });

    test('offers nothing without any account or room', () {
      expect(pickShareTargets(const [], now), isEmpty);
      expect(pickShareTargets([alice], now), isEmpty);
    });

    test('merges the accounts by last activity and keeps each user id', () {
      addRoom(
        alice,
        '!a1:example.org',
        lastActivity: now.subtract(const Duration(hours: 1)),
      );
      addRoom(
        alice,
        '!a2:example.org',
        lastActivity: now.subtract(const Duration(hours: 5)),
      );
      addRoom(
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
        addRoom(
          alice,
          '!a$i:example.org',
          lastActivity: now.subtract(Duration(hours: 2 * i + 1)),
        );
        addRoom(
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
      final room = addRoom(bob, '!r:example.org');

      final found = resolveShareTarget('!r:example.org ${bob.userID}', [
        alice,
        bob,
      ], alice);

      expect(found?.client, same(bob));
      expect(found?.room, same(room));
    });

    test('a compound id never falls back to another account with the room', () {
      addRoom(alice, '!r:example.org');

      expect(
        resolveShareTarget('!r:example.org ${bob.userID}', [alice, bob], alice),
        isNull,
      );
    });

    test('a bare room id (iOS) opens on the active account when it has it', () {
      final room = addRoom(alice, '!r:example.org');
      addRoom(bob, '!r:example.org');

      final found = resolveShareTarget('!r:example.org', [bob, alice], alice);

      expect(found?.client, same(alice));
      expect(found?.room, same(room));
    });

    test('a bare room id opens on the other account that has it', () {
      final room = addRoom(bob, '!r:example.org');

      final found = resolveShareTarget('!r:example.org', [alice, bob], alice);

      expect(found?.client, same(bob));
      expect(found?.room, same(room));
    });

    test('a bare room id without active account takes the first holder', () {
      final room = addRoom(alice, '!r:example.org');

      final found = resolveShareTarget('!r:example.org', [alice, bob], null);

      expect(found?.room, same(room));
    });

    test('a room the account is not in any more resolves to nothing', () {
      addRoom(alice, '!r:example.org', membership: Membership.leave);
      addRoom(alice, '!i:example.org', membership: Membership.invite);

      expect(
        resolveShareTarget('!r:example.org ${alice.userID}', [alice], alice),
        isNull,
      );
      expect(resolveShareTarget('!i:example.org', [alice], alice), isNull);
    });

    test('an unknown room resolves to nothing', () {
      addRoom(alice, '!other:example.org');

      expect(
        resolveShareTarget('!r:example.org ${alice.userID}', [alice], alice),
        isNull,
      );
      expect(resolveShareTarget('!r:example.org', [alice, bob], alice), isNull);
    });

    test('an account that is not logged in resolves to nothing', () {
      addRoom(alice, '!r:example.org');

      expect(
        resolveShareTarget('!r:example.org @ghost:example.org', [alice], alice),
        isNull,
      );
    });

    test('no id, an empty id or garbage resolves to nothing', () {
      addRoom(alice, '!r:example.org');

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

/// A signed-in account that never syncs: only its user id and rooms matter.
class _Account extends Client {
  _Account(this._id) : super('account-$_id', database: MockDatabase());
  final String _id;

  @override
  String? get userID => _id;
}
