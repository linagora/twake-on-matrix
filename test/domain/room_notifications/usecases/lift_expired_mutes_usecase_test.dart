import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/domain/room_notifications/repositories/timed_mute_repository.dart';
import 'package:twake_chat/domain/room_notifications/usecases/lift_expired_mutes_usecase.dart';

class _FakeTimedMuteRepository implements TimedMuteRepository {
  _FakeTimedMuteRepository(this.ends);

  final Map<String, DateTime> ends;
  final List<String> calls = [];
  String? failingRoomId;
  void Function(String roomId)? onNotify;

  @override
  Map<String, DateTime> muteEnds() => Map.of(ends);

  @override
  Future<void> notifyEveryMessage(String roomId) async {
    calls.add('notify $roomId');
    onNotify?.call(roomId);
    if (roomId == failingRoomId) throw Exception('down');
  }

  @override
  Future<void> dropMuteEnd(String roomId, {DateTime? endingAt}) async {
    calls.add('drop $roomId');
    if (endingAt != null && ends[roomId] != endingAt) return;
    ends.remove(roomId);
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
        'notify !past:x',
        'drop !past:x',
        'notify !now:x',
        'drop !now:x',
      ]);
      expect(repository.ends.keys, ['!later:x']);
    },
  );

  test('keeps the end of a room whose level could not be saved', () async {
    final repository = _FakeTimedMuteRepository({
      '!down:x': _now.subtract(const Duration(minutes: 2)),
      '!past:x': _now.subtract(const Duration(minutes: 1)),
    })..failingRoomId = '!down:x';

    final lifted = await LiftExpiredMutesUseCase(repository).execute(_now);

    expect(lifted, ['!past:x']);
    expect(repository.ends.keys, ['!down:x']);
  });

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
    expect(repository.calls, ['notify !a:x', 'drop !a:x']);
    expect(repository.ends, {'!b:x': renewed});
  });
}
