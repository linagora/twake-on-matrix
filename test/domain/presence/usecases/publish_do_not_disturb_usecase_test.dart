import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/domain/presence/entities/person_presence.dart';
import 'package:twake_chat/domain/presence/repositories/presence_repository.dart';
import 'package:twake_chat/domain/presence/usecases/publish_do_not_disturb_usecase.dart';
import 'package:twake_chat/domain/presence/usecases/publish_do_not_disturb_usecase.provider.dart';
import 'package:twake_chat/providers/active_matrix_client_provider.dart';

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

class _AccountClient extends Fake implements Client {
  _AccountClient(this.userID);

  @override
  final String userID;
  final writes = <String>[];

  @override
  Future<Map<String, Object?>> setProfileField(
    String userId,
    String keyName,
    Map<String, Object?> body,
  ) async {
    writes.add('field $userId');
    return {};
  }

  @override
  Future<GetPresenceResponse> getPresence(String userId) async =>
      GetPresenceResponse(presence: PresenceType.online);

  @override
  Future<void> setPresence(
    String userId,
    PresenceType presence, {
    String? statusMsg,
  }) async => writes.add('presence $userId ${presence.name}');
}

void main() {
  test('publishes Do not disturb when all notifications are muted', () async {
    final repository = _FakePresenceRepository();

    await PublishDoNotDisturbUseCase(repository).execute(isOn: true);
    await PublishDoNotDisturbUseCase(repository).execute(isOn: false);

    expect(repository.published, [true, false]);
  });

  test('publishes for the active account', () async {
    final active = _AccountClient('@active:server');
    final container = ProviderContainer.test(
      retry: (_, _) => null,
      overrides: [activeMatrixClientProvider.overrideWithValue(active)],
    );

    await container
        .read(publishDoNotDisturbUseCaseProvider)
        .execute(isOn: true);

    expect(active.writes, [
      'field @active:server',
      'presence @active:server unavailable',
    ]);
  });
}
