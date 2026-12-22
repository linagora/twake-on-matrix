import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/domain/device_settings/exceptions/device_settings_exception.dart';
import 'package:twake_chat/domain/device_settings/usecases/rename_device_usecase.dart';

import 'fake_devices_repository.dart';

void main() {
  test('execute_renamesTheDevice', () async {
    final repository = FakeDevicesRepository();

    await RenameDeviceUseCase(
      repository,
    ).execute(deviceId: 'QBUAZIFURK', displayName: 'Laptop');

    expect(repository.renamed, [('QBUAZIFURK', 'Laptop')]);
  });

  test('execute_whenTheServerFails_throwsRenameDeviceException', () async {
    final error = Exception('network error');
    final useCase = RenameDeviceUseCase(FakeDevicesRepository(error: error));

    await expectLater(
      useCase.execute(deviceId: 'QBUAZIFURK', displayName: 'Laptop'),
      throwsA(
        isA<RenameDeviceException>().having((e) => e.cause, 'cause', error),
      ),
    );
  });
}
