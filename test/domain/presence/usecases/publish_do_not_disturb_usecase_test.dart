import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/domain/presence/entities/person_presence.dart';
import 'package:twake_chat/domain/presence/repositories/presence_repository.dart';
import 'package:twake_chat/domain/presence/usecases/publish_do_not_disturb_usecase.dart';

class _FakePresenceRepository implements PresenceRepository {
  final published = <bool>[];

  @override
  Stream<PersonPresence?> watchPresence(
    String userId, {
    required bool readFromServer,
  }) => const Stream.empty();

  @override
  Future<void> publishDoNotDisturb({required bool isOn}) async =>
      published.add(isOn);
}

void main() {
  test('publishes Do not disturb when all notifications are muted', () async {
    final repository = _FakePresenceRepository();

    await PublishDoNotDisturbUseCase(repository).execute(isOn: true);
    await PublishDoNotDisturbUseCase(repository).execute(isOn: false);

    expect(repository.published, [true, false]);
  });
}
