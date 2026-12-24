import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/domain/presence/entities/own_status.dart';
import 'package:twake_chat/domain/presence/entities/status_preset.dart';
import 'package:twake_chat/domain/presence/exceptions/own_status_exception.dart';
import 'package:twake_chat/domain/presence/usecases/load_own_status_usecase.dart';

import '../fake_own_status_repository.dart';

void main() {
  for (final (stored, isOn, shown) in [
    (StatusPreset.away, false, StatusPreset.away),
    (StatusPreset.away, true, StatusPreset.doNotDisturb),
    (StatusPreset.doNotDisturb, false, StatusPreset.available),
  ]) {
    test('${stored.name} with the rule $isOn shows ${shown.name}', () async {
      final repository = FakeOwnStatusRepository(
        message: 'Lunch',
        preset: stored,
        isDoNotDisturbOn: isOn,
      );

      final status = await LoadOwnStatusUseCase(repository).execute();

      expect(status, OwnStatus(preset: shown, message: 'Lunch'));
    });
  }

  test('a status that cannot be read reaches the caller', () async {
    final repository = FakeOwnStatusRepository()..isReadFailing = true;

    await expectLater(
      LoadOwnStatusUseCase(repository).execute(),
      throwsA(isA<OwnStatusReadException>()),
    );
  });
}
