import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/domain/room_notifications/expired_mutes_lifter.dart';
import 'package:twake_chat/domain/room_notifications/repositories/timed_mute_repository.dart';
import 'package:twake_chat/domain/room_notifications/usecases/lift_expired_mutes_usecase.dart';

class _FakeTimedMuteRepository implements TimedMuteRepository {
  final Map<String, DateTime> ends = {};
  int reads = 0;
  final Set<String> downRooms = {};
  bool isBroken = false;
  void Function()? onNotify;
  Completer<void>? pending;

  @override
  Map<String, DateTime> muteEnds() {
    reads++;
    return Map.of(ends);
  }

  @override
  Future<DateTime?> muteEndOf(String roomId) async => ends[roomId];

  @override
  Future<void> notifyEveryMessage(String roomId) async {
    await pending?.future;
    onNotify?.call();
    if (isBroken) throw StateError('broken');
    if (downRooms.contains(roomId)) throw Exception('down');
  }

  @override
  Future<bool> dropMuteEnd(String roomId, {DateTime? endingAt}) async =>
      ends.remove(roomId) != null;

  @override
  Future<T> exclusively<T>(Future<T> Function() action) => action();
}

final _now = DateTime(2026, 12, 11, 14);

void main() {
  late _FakeTimedMuteRepository repository;
  late List<Object> failures;
  late ExpiredMutesLifter lifter;
  late DateTime time;

  Future<void> runAt(DateTime at) {
    time = at;
    return lifter.run();
  }

  setUp(() {
    repository = _FakeTimedMuteRepository()
      ..ends['!a:x'] = _now.subtract(const Duration(minutes: 1));
    failures = [];
    time = _now;
    lifter = ExpiredMutesLifter(
      LiftExpiredMutesUseCase(repository),
      onFailure: (e, _) => failures.add(e),
      clock: () => time,
    );
  });

  test('skips a sync that comes while a lift is running', () async {
    repository.pending = Completer();

    final first = runAt(_now);
    await runAt(_now);
    repository.pending!.complete();
    await first;

    expect(repository.reads, 1);
    expect(repository.ends, isEmpty);
  });

  test('reports a failed lift', () async {
    repository.downRooms.add('!a:x');

    await runAt(_now);

    expect(failures, hasLength(1));
    expect(repository.ends.keys, ['!a:x']);
  });

  test('waits five minutes after a failure before trying again', () async {
    repository.downRooms.add('!a:x');
    await runAt(_now);
    repository.downRooms.clear();

    await runAt(_now.add(const Duration(minutes: 4)));
    expect(repository.ends.keys, ['!a:x']);

    await runAt(_now.add(const Duration(minutes: 5)));
    expect(repository.ends, isEmpty);
    expect(failures, hasLength(1));
  });

  test('lifts another room while a failed one waits', () async {
    repository.downRooms.add('!a:x');
    await runAt(_now);
    repository.ends['!b:x'] = _now;

    await runAt(_now.add(const Duration(minutes: 1)));

    expect(repository.ends.keys, ['!a:x']);
    expect(failures, hasLength(1));
  });

  test('pauses every room a minute after an unexpected error', () async {
    repository.isBroken = true;
    await runAt(_now);

    await runAt(_now.add(const Duration(seconds: 30)));
    expect(failures, hasLength(1));

    await runAt(_now.add(const Duration(minutes: 1)));
    expect(failures, hasLength(2));
    expect(failures, everyElement(isA<StateError>()));
  });

  test('counts the waits from the end of a slow failed lift', () async {
    repository.downRooms.add('!a:x');
    repository.onNotify = () => time = time.add(const Duration(minutes: 2));
    await runAt(_now);
    repository
      ..downRooms.clear()
      ..onNotify = null;

    await runAt(_now.add(const Duration(minutes: 6)));
    expect(repository.ends.keys, ['!a:x']);

    await runAt(_now.add(const Duration(minutes: 7)));
    expect(repository.ends, isEmpty);
  });

  test('counts the pause from the end of a slow broken lift', () async {
    repository
      ..isBroken = true
      ..onNotify = () => time = time.add(const Duration(minutes: 2));
    await runAt(_now);

    await runAt(_now.add(const Duration(minutes: 2, seconds: 30)));
    expect(failures, hasLength(1));
  });
}
