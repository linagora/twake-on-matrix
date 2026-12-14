import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:twake_chat/data/room_notifications/datasources_impl/timed_mute_datasource_impl.dart';

import '../../datasource_impl/thread/thread_account.dart';

const _prefsType = 'app.twake.chat.room_notification_prefs';
const _prefsWrite = ServerRoute.put(
  'user/$threadOwner/account_data/$_prefsType',
);
const _otherRoomId = '!other:example.org';

late RecordingHomeserver _server;
late ThreadAccount _account;
late TimedMuteDatasourceImpl _datasource;

/// Another client wrote [content]: on the server, then synced here.
Future<void> _receivePrefs(Object? content) async {
  if (content is Map<String, Object?>) {
    await _account.setAccountData(threadOwner, _prefsType, content);
    _server.calls.clear();
  }
  await _receiveSyncedPrefs(content);
}

Future<void> _receiveSyncedPrefs(Object? content) => _account.receiveSync({
  'account_data': {
    'events': [
      {'type': _prefsType, 'content': content},
    ],
  },
});

const _end = 1765450800000;

/// The room holds only a timed mute ending at [_end].
Future<void> _receiveTimedMute() => _receivePrefs({
  'rooms': {
    teamRoomId: {'mute_until': _end},
  },
});

void _expectRoomsWritten(Map<String, Object?> rooms) =>
    expect(_server.callsTo(_prefsWrite).single.body, {'rooms': rooms});

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    _server = RecordingHomeserver();
    _account = ThreadAccount(_server);
    await _account.start();
    _datasource = TimedMuteDatasourceImpl(_account);
  });

  group('muteEnds', () {
    test('is empty without the account data', () {
      expect(_datasource.muteEnds(), isEmpty);
    });

    test('reads the end of each room, in epoch milliseconds', () async {
      await _receivePrefs({
        'rooms': {
          teamRoomId: {'mute_until': 1765450800000, 'desktop': false},
          _otherRoomId: {'follow_all_threads': true},
        },
      });

      expect(_datasource.muteEnds(), {
        teamRoomId: DateTime.fromMillisecondsSinceEpoch(1765450800000),
      });
    });

    test('ignores malformed values', () async {
      await _receivePrefs({
        'rooms': {
          teamRoomId: {'mute_until': 'tomorrow'},
          _otherRoomId: {'mute_until': -5},
          '!zero:example.org': {'mute_until': 0},
          '!list:example.org': ['mute_until'],
        },
      });

      expect(_datasource.muteEnds(), isEmpty);
    });

    test('reads the end of one room', () async {
      await _receiveTimedMute();

      expect(
        await _datasource.muteEndOf(teamRoomId),
        DateTime.fromMillisecondsSinceEpoch(_end),
      );
      expect(await _datasource.muteEndOf(_otherRoomId), isNull);
    });

    test(
      'reads the end of one room from the server, not a stale sync',
      () async {
        await _receiveSyncedPrefs({
          'rooms': {
            teamRoomId: {'mute_until': _end},
          },
        });

        expect(await _datasource.muteEndOf(teamRoomId), isNull);
      },
    );

    test('ignores rooms that are not a map', () async {
      await _receivePrefs({'rooms': 'nope'});

      expect(_datasource.muteEnds(), isEmpty);
    });
  });

  group('dropMuteEnd', () {
    test('removes only the end, keeping the other keys and rooms', () async {
      await _receivePrefs({
        'version': 2,
        'rooms': {
          teamRoomId: {'mute_until': 1765450800000, 'desktop': false},
          _otherRoomId: {'mute_until': 1765450800000},
        },
      });

      await _datasource.dropMuteEnd(teamRoomId);

      expect(_server.callsTo(_prefsWrite).single.body, {
        'version': 2,
        'rooms': {
          teamRoomId: {'desktop': false},
          _otherRoomId: {'mute_until': 1765450800000},
        },
      });
    });

    test('removes a room left with no key', () async {
      await _receiveTimedMute();

      await _datasource.dropMuteEnd(teamRoomId);

      _expectRoomsWritten({});
    });

    test('keeps the removal of a write not synced back yet', () async {
      await _receivePrefs({
        'rooms': {
          teamRoomId: {'mute_until': 1765450800000},
          _otherRoomId: {'mute_until': 1765450800000},
        },
      });

      await _datasource.dropMuteEnd(teamRoomId);
      await _datasource.dropMuteEnd(_otherRoomId);

      expect(_server.callsTo(_prefsWrite).last.body, {
        'rooms': <String, Object?>{},
      });
    });

    test('keeps an end renewed since it was read', () async {
      await _receiveTimedMute();

      final dropped = await _datasource.dropMuteEnd(
        teamRoomId,
        endingAt: DateTime.fromMillisecondsSinceEpoch(_end - 3600000),
      );

      expect(dropped, isFalse);
      expect(_server.callsTo(_prefsWrite), isEmpty);
    });

    test('removes the end it was given', () async {
      await _receiveTimedMute();

      final dropped = await _datasource.dropMuteEnd(
        teamRoomId,
        endingAt: DateTime.fromMillisecondsSinceEpoch(_end),
      );

      expect(dropped, isTrue);
      _expectRoomsWritten({});
    });

    test('removes an end another client wrote, not synced here yet', () async {
      await _account.setAccountData(threadOwner, _prefsType, {
        'rooms': {
          teamRoomId: {'mute_until': _end},
        },
      });
      _server.calls.clear();

      await _datasource.dropMuteEnd(teamRoomId);

      _expectRoomsWritten({});
    });

    test('writes nothing when the room has no end', () async {
      await _receivePrefs({
        'rooms': {
          teamRoomId: {'desktop': false},
        },
      });

      await _datasource.dropMuteEnd(teamRoomId);
      await _datasource.dropMuteEnd(_otherRoomId);

      expect(_server.callsTo(_prefsWrite), isEmpty);
    });
  });

  group('exclusively', () {
    test('runs the actions of one account one after another', () async {
      final calls = <String>[];
      final first = Completer<void>();

      final firstRun = _datasource.exclusively(() async {
        calls.add('first starts');
        await first.future;
        calls.add('first ends');
      });
      final secondRun = TimedMuteDatasourceImpl(
        _account,
      ).exclusively(() async => calls.add('second'));
      await Future<void>.delayed(Duration.zero);
      first.complete();
      await Future.wait([firstRun, secondRun]);

      expect(calls, ['first starts', 'first ends', 'second']);
    });

    test('runs the next action after one that failed', () async {
      final failed = _datasource.exclusively<void>(
        () async => throw Exception('down'),
      );

      await expectLater(failed, throwsException);
      expect(await _datasource.exclusively(() async => 'next'), 'next');
    });
  });

  group('notifyEveryMessage', () {
    const roomRule = ServerRoute.delete('pushrules/global/room/$teamRoomId');
    const overrideRule = ServerRoute.delete(
      'pushrules/global/override/$teamRoomId',
    );

    test('removes the rules that muted the room', () async {
      _server
        ..answer(roomRule, {})
        ..answer(overrideRule, {});

      await _datasource.notifyEveryMessage(teamRoomId);

      expect(_server.callsTo(roomRule), hasLength(1));
      expect(_server.callsTo(overrideRule), hasLength(1));
    });

    test('lets « @room » ring again when « Suppress @room » is on', () async {
      const suppressActions = ServerRoute.put(
        'pushrules/global/override/'
        'app.twake.chat.suppress_room_mention.$teamRoomId/actions',
      );

      await _datasource.notifyEveryMessage(teamRoomId);

      expect(_server.callsTo(suppressActions).single.body, {
        'actions': [
          'notify',
          {'set_tweak': 'sound', 'value': 'default'},
        ],
      });
    });

    test('succeeds when « Suppress @room » is off', () async {
      _server.fail(
        const ServerRoute.put(
          'pushrules/global/override/'
          'app.twake.chat.suppress_room_mention.$teamRoomId/actions',
        ),
        ServerError.notFound,
      );

      await _datasource.notifyEveryMessage(teamRoomId);
    });

    test('asks the server even when the room shows « notify » here', () async {
      await _account.receiveRoomState(const []);
      expect(
        _account.getRoomById(teamRoomId)!.pushRuleState,
        PushRuleState.notify,
      );
      _server.answer(roomRule, {});

      await _datasource.notifyEveryMessage(teamRoomId);

      expect(_server.callsTo(roomRule), hasLength(1));
    });

    test('succeeds when another client already removed the rules', () async {
      await _datasource.notifyEveryMessage(teamRoomId);

      expect(_server.callsTo(roomRule), hasLength(1));
    });

    test('fails when the server is down', () async {
      _server.fail(roomRule);

      await expectLater(
        _datasource.notifyEveryMessage(teamRoomId),
        throwsA(isA<MatrixException>()),
      );
    });
  });
}
