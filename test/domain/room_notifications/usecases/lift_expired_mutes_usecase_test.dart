import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/domain/room_notifications/exceptions/expired_mutes_not_lifted_exception.dart';
import 'package:twake_chat/domain/room_notifications/repositories/timed_mute_repository.dart';
import 'package:twake_chat/domain/room_notifications/usecases/lift_expired_mutes_usecase.dart';

class _FakeTimedMuteRepository implements TimedMuteRepository {
  _FakeTimedMuteRepository(this.ends);

  final Map<String, DateTime> ends;
  final List<String> calls = [];
  Map<String, DateTime>? serverEnds;
  String? failingRoomId;
  int fullReads = 0;
  void Function(String roomId)? onNotify;

  @override
  Map<String, DateTime> muteEnds() {
    fullReads++;
    return Map.of(ends);
  }

  @override
  Future<DateTime?> muteEndOf(String roomId) async =>
      (serverEnds ?? ends)[roomId];

  @override
  Future<void> notifyEveryMessage(String roomId) async {
    calls.add('notify $roomId');
    onNotify?.call(roomId);
    if (roomId == failingRoomId) throw Exception('down');
  }

  @override
  Future<bool> dropMuteEnd(String roomId, {DateTime? endingAt}) async {
    calls.add('drop $roomId');
    if (endingAt != null && ends[roomId] != endingAt) return false;
    return ends.remove(roomId) != null;
  }

  @override
  Future<T> exclusively<T>(Future<T> Function() action) async {
    calls.add('lock');
    try {
      return await action();
    } finally {
      calls.add('unlock');
    }
  }
}

final _now = DateTime(2026, 12, 11, 14);

void main() {
  test(
    'sets an ended mute back to every message, then drops its end',
    () async {
      final repository = _FakeTimedMuteRepository({
        '!past:x': _now.subtract(const Duration(minutes: 1)),
        '!now:x': _now,
        '!later:x': _now.add(const Duration(minutes: 1)),
      });

      final lifted = await LiftExpiredMutesUseCase(repository).execute(_now);

      expect(lifted, ['!past:x', '!now:x']);
      expect(repository.calls, [
        'lock',
        'notify !past:x',
        'drop !past:x',
        'unlock',
        'lock',
        'notify !now:x',
        'drop !now:x',
        'unlock',
      ]);
      expect(repository.ends.keys, ['!later:x']);
    },
  );

  test(
    'lifts the other rooms, then reports the one it could not lift',
    () async {
      final repository = _FakeTimedMuteRepository({
        '!down:x': _now.subtract(const Duration(minutes: 2)),
        '!past:x': _now.subtract(const Duration(minutes: 1)),
      })..failingRoomId = '!down:x';

      await expectLater(
        LiftExpiredMutesUseCase(repository).execute(_now),
        throwsA(
          isA<ExpiredMutesNotLiftedException>().having(
            (e) => e.causes.keys,
            'rooms',
            ['!down:x'],
          ),
        ),
      );
      expect(repository.ends.keys, ['!down:x']);
    },
  );

  test('skips a room another client renewed meanwhile', () async {
    final renewed = _now.add(const Duration(hours: 1));
    final repository = _FakeTimedMuteRepository({
      '!a:x': _now.subtract(const Duration(minutes: 2)),
      '!b:x': _now.subtract(const Duration(minutes: 1)),
    });
    repository.onNotify = (roomId) {
      if (roomId == '!a:x') repository.ends['!b:x'] = renewed;
    };

    final lifted = await LiftExpiredMutesUseCase(repository).execute(_now);

    expect(lifted, ['!a:x']);
    expect(repository.calls, [
      'lock',
      'notify !a:x',
      'drop !a:x',
      'unlock',
      'lock',
      'unlock',
    ]);
    expect(repository.ends, {'!b:x': renewed});
  });

  test('leaves a room alone once the server no longer holds its end', () async {
    final repository = _FakeTimedMuteRepository({
      '!a:x': _now.subtract(const Duration(minutes: 1)),
    })..serverEnds = {};

    final lifted = await LiftExpiredMutesUseCase(repository).execute(_now);

    expect(lifted, isEmpty);
    expect(repository.calls, ['lock', 'unlock']);
  });

  test('skips the rooms it is told to skip', () async {
    final repository = _FakeTimedMuteRepository({
      '!a:x': _now.subtract(const Duration(minutes: 2)),
      '!b:x': _now.subtract(const Duration(minutes: 1)),
    });

    final lifted = await LiftExpiredMutesUseCase(
      repository,
    ).execute(_now, skipping: {'!a:x'});

    expect(lifted, ['!b:x']);
    expect(repository.ends.keys, ['!a:x']);
  });

  test('does not count a room renewed during its own lift', () async {
    final renewed = _now.add(const Duration(hours: 1));
    final repository = _FakeTimedMuteRepository({
      '!a:x': _now.subtract(const Duration(minutes: 1)),
    });
    repository.onNotify = (roomId) => repository.ends[roomId] = renewed;

    final lifted = await LiftExpiredMutesUseCase(repository).execute(_now);

    expect(lifted, isEmpty);
    expect(repository.ends, {'!a:x': renewed});
  });

  test('reads every end once, whatever the number of rooms', () async {
    final repository = _FakeTimedMuteRepository({
      for (var i = 0; i < 50; i++)
        '!room$i:x': _now.add(Duration(minutes: i + 1)),
      '!past:x': _now.subtract(const Duration(minutes: 1)),
    });

    await LiftExpiredMutesUseCase(repository).execute(_now);

    expect(repository.fullReads, 1);
  });
}
