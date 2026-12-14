import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/utils/share_targets.dart';

import '../fake_client.dart';
import 'share_test_support.dart';

/// Need (PR #4072, review): the share sheet offers only chats a share can go
/// to, and stays true to the accounts.
/// - at most 5 chats; one the user cannot post in (read-only, upgraded) takes
///   no slot; a chat of two accounts shows once, on the active account unless
///   only the other can post;
/// - the sheet is emptied (Android and iOS, logout and pause, with and without
///   account) or published to; on iOS a chat the user left is removed;
/// - a launcher shortcut link carries the whole "<roomId> <userId>" id.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Client alice;
  late Client bob;
  final recent = testNow.subtract(const Duration(hours: 1));

  setUp(() async {
    alice = await getClient();
    bob = FakeAccount('@bob:other.org');
  });

  List<String> ids(Iterable<ShareTarget> targets) =>
      targets.map((t) => t.roomId).toList();

  group('the chats offered', () {
    test('a room the user cannot post in takes no slot of the 5', () {
      makeReadOnly(
        addTestRoom(alice, '!ro:example.org', lastActivity: testNow),
      );
      for (var i = 0; i < 5; i++) {
        addTestRoom(
          alice,
          '!r$i:example.org',
          lastActivity: testNow.subtract(Duration(hours: i + 1)),
        );
      }

      final offered = ids(pickShareTargets([alice], testNow));

      expect(offered, hasLength(5));
      expect(offered, isNot(contains('!ro:example.org')));
    });

    test('an upgraded room takes no slot', () {
      makeUpgraded(
        addTestRoom(alice, '!old:example.org', lastActivity: testNow),
      );
      addTestRoom(alice, '!new:example.org', lastActivity: recent);

      expect(ids(pickShareTargets([alice], testNow)), ['!new:example.org']);
    });

    test('a room of two accounts shows once, on the active account', () {
      addTestRoom(alice, '!both:example.org', lastActivity: recent);
      addTestRoom(bob, '!both:example.org', lastActivity: recent);

      for (final clients in [
        [alice, bob],
        [bob, alice],
      ]) {
        final targets = pickShareTargets(clients, testNow, activeClient: bob);

        expect(ids(targets), ['!both:example.org']);
        expect(targets.single.userId, bob.userID);
      }
    });

    test('a room of two accounts takes one slot only', () {
      addTestRoom(alice, '!both:example.org', lastActivity: recent);
      addTestRoom(bob, '!both:example.org', lastActivity: recent);
      for (var i = 0; i < 4; i++) {
        addTestRoom(
          alice,
          '!r$i:example.org',
          lastActivity: testNow.subtract(Duration(hours: i + 2)),
        );
      }

      final offered = ids(
        pickShareTargets([alice, bob], testNow, activeClient: alice),
      );

      expect(offered, hasLength(5));
      expect(offered, contains('!r3:example.org'));
    });

    test('a room only the other account can post in goes to that account', () {
      makeReadOnly(
        addTestRoom(alice, '!both:example.org', lastActivity: recent),
      );
      addTestRoom(bob, '!both:example.org', lastActivity: recent);

      final targets = pickShareTargets(
        [alice, bob],
        testNow,
        activeClient: alice,
      );

      expect(ids(targets), ['!both:example.org']);
      expect(targets.single.userId, bob.userID);
    });
  });

  group('emptying or publishing the share sheet', () {
    bool clear({
      bool accounts = true,
      bool targets = true,
      bool loggedOut = false,
      required bool ios,
    }) => shouldClearShareTargets(
      hasAccounts: accounts,
      hasTargets: targets,
      loggedOut: loggedOut,
      isIOS: ios,
    );

    for (final ios in [false, true]) {
      final platform = ios ? 'iOS' : 'Android';

      test('$platform: no account left empties it', () {
        expect(clear(accounts: false, targets: false, ios: ios), isTrue);
        expect(
          clear(accounts: false, targets: false, loggedOut: true, ios: ios),
          isTrue,
        );
      });

      test('$platform: the chats of an account are published, not cleared', () {
        expect(clear(ios: ios), isFalse);
      });
    }

    test('Android: an account with nothing to offer empties it', () {
      expect(clear(targets: false, ios: false), isTrue);
    });

    test('iOS: rooms still loading do not empty it', () {
      expect(clear(targets: false, ios: true), isFalse);
    });

    test('Android: a logout republishes the accounts that stay', () {
      expect(clear(loggedOut: true, ios: false), isFalse);
    });

    test('iOS: a logout empties it, whatever stays', () {
      expect(clear(loggedOut: true, ios: true), isTrue);
    });
  });

  group('a chat the user left', () {
    SyncUpdate sync(Map<String, Object?> rooms) =>
        SyncUpdate.fromJson({'next_batch': 'b', 'rooms': rooms});

    test('is named by its id, with the account that left it', () {
      final update = sync({
        'leave': {'!gone:example.org': <String, Object?>{}},
        'join': {'!kept:example.org': <String, Object?>{}},
      });

      expect(leftShareTargetIds(update, '@me:example.org'), [
        '!gone:example.org @me:example.org',
      ]);
    });

    test('nothing left, nothing to remove', () {
      expect(
        leftShareTargetIds(SyncUpdate(nextBatch: 'b'), '@me:x.org'),
        isEmpty,
      );
    });
  });

  group('the link of a launcher shortcut', () {
    test('gives back the whole id, as Android encodes it', () {
      const link =
          'twake.chat://shareTarget?id=%21room%3Aexample.org%20%40me%3Aexample.org';

      expect(isShortcutLink(link), isTrue);
      expect(shortcutLinkTargetId(link), '!room:example.org @me:example.org');
    });

    test('is none for a matrix.to link, a web link or a text', () {
      for (final other in [
        'https://matrix.to/#/!room:example.org',
        'https://example.org',
        'hello twake.chat://shareTarget?id=x',
      ]) {
        expect(isShortcutLink(other), isFalse);
        expect(shortcutLinkTargetId(other), isNull);
      }
    });
  });
}
