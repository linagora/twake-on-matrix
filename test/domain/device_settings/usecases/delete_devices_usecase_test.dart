import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/domain/device_settings/exceptions/device_settings_exception.dart';
import 'package:twake_chat/domain/device_settings/usecases/delete_devices_usecase.dart';

import 'fake_devices_repository.dart';

void main() {
  test('execute_deletesTheDevices', () async {
    final repository = FakeDevicesRepository();

    await DeleteDevicesUseCase(repository).execute(['A', 'B']);

    expect(repository.deleted, [
      ['A', 'B'],
    ]);
  });

  test('execute_whenTheServerFails_throwsDeleteDevicesException', () async {
    final error = Exception('Request has been canceled');
    final useCase = DeleteDevicesUseCase(FakeDevicesRepository(error: error));

    await expectLater(
      useCase.execute(['A']),
      throwsA(
        isA<DeleteDevicesException>().having((e) => e.cause, 'cause', error),
      ),
    );
  });
}
