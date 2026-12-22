import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/domain/room_notifications/repositories/timed_mute_repository.dart';
import 'package:twake_chat/domain/room_notifications/usecases/clear_mute_end_usecase.dart';

class _FakeTimedMuteRepository implements TimedMuteRepository {
  final List<String> calls = [];

  @override
  Map<String, DateTime> muteEnds() => const {};

  @override
  Future<DateTime?> muteEndOf(String roomId) async => null;

  @override
  Future<void> notifyEveryMessage(String roomId) async {}

  @override
  Future<bool> dropMuteEnd(String roomId, {DateTime? endingAt}) async {
    calls.add('drop $roomId');
    return true;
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

void main() {
  test('clears the end one at a time with the lifts', () async {
    final repository = _FakeTimedMuteRepository();

    await ClearMuteEndUseCase(repository).execute('!a:x');

    expect(repository.calls, ['lock', 'drop !a:x', 'unlock']);
  });
}
