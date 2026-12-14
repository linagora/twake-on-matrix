import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/domain/room_notifications/expired_mutes_lifter.dart';
import 'package:twake_chat/domain/room_notifications/repositories/timed_mute_repository.dart';
import 'package:twake_chat/domain/room_notifications/usecases/lift_expired_mutes_usecase.dart';

class _FakeTimedMuteRepository implements TimedMuteRepository {
  final Map<String, DateTime> ends = {};
  int reads = 0;
  bool isDown = false;
  Completer<void>? pending;

  @override
  Map<String, DateTime> muteEnds() {
    reads++;
    return Map.of(ends);
  }

  @override
  DateTime? muteEndOf(String roomId) => ends[roomId];

  @override
  Future<void> notifyEveryMessage(String roomId) async {
    await pending?.future;
    if (isDown) throw Exception('down');
  }

  @override
  Future<void> dropMuteEnd(String roomId, {DateTime? endingAt}) async =>
      ends.remove(roomId);
}

final _now = DateTime(2026, 12, 11, 14);

void main() {
  late _FakeTimedMuteRepository repository;
  late List<Object> failures;
  late ExpiredMutesLifter lifter;

  setUp(() {
    repository = _FakeTimedMuteRepository()
      ..ends['!a:x'] = _now.subtract(const Duration(minutes: 1));
    failures = [];
    lifter = ExpiredMutesLifter(
      LiftExpiredMutesUseCase(repository),
      onFailure: (e, _) => failures.add(e),
    );
  });

  test('skips a sync that comes while a lift is running', () async {
    repository.pending = Completer();

    final first = lifter.run(_now);
    await lifter.run(_now);
    repository.pending!.complete();
    await first;

    expect(repository.reads, 1);
    expect(repository.ends, isEmpty);
  });

  test('reports a failed lift', () async {
    repository.isDown = true;

    await lifter.run(_now);

    expect(failures, hasLength(1));
    expect(repository.ends.keys, ['!a:x']);
  });

  test('waits five minutes after a failure before trying again', () async {
    repository.isDown = true;
    await lifter.run(_now);
    repository.isDown = false;

    await lifter.run(_now.add(const Duration(minutes: 4)));
    expect(repository.ends.keys, ['!a:x']);

    await lifter.run(_now.add(const Duration(minutes: 5)));
    expect(repository.ends, isEmpty);
    expect(failures, hasLength(1));
  });
}
