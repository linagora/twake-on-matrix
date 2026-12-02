import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';

import 'package:twake_chat/domain/device_settings/exceptions/device_settings_exception.dart';
import 'package:twake_chat/domain/device_settings/usecases/fetch_devices_usecase.dart';
import 'package:twake_chat/domain/device_settings/usecases/fetch_devices_usecase.provider.dart';
import 'package:twake_chat/pages/device_settings/device_settings_controller.dart';
import 'package:twake_chat/pages/device_settings/device_settings_state.dart';

import '../../fake_client.dart';

typedef _FetchResult = Future<List<Device>> Function();

class _FakeFetchDevicesUseCase extends Fake
    implements FetchDevicesUseCase<Device> {
  _FakeFetchDevicesUseCase(this._results);

  final List<_FetchResult> _results;
  var callCount = 0;

  @override
  Future<List<Device>> execute() {
    final result = _results[callCount.clamp(0, _results.length - 1)];
    callCount++;
    return result();
  }
}

_FetchResult _success(List<Device> devices) =>
    () async => devices;

_FetchResult _failure() =>
    () async => throw FetchDevicesException(Exception('network error'));

_FetchResult _pending(Completer<List<Device>> gate) =>
    () => gate.future;

ProviderContainer _container(_FakeFetchDevicesUseCase useCase) {
  return ProviderContainer.test(
    retry: (_, _) => null,
    overrides: [fetchDevicesUseCaseProvider.overrideWithValue(useCase)],
  );
}

final _androidDevice = Device(deviceId: 'QBUAZIFURK', displayName: 'android');

Future<void> _softReloadFailurePreservesLoadedDevices(_) async {
  final client = await getClient();
  final useCase = _FakeFetchDevicesUseCase([
    _success([_androidDevice]),
    _failure(),
  ]);
  final container = _container(useCase);
  final notifier = container.read(devicesSettingsControllerProvider.notifier);

  await notifier.loadUserDevices();
  expect(
    container.read(devicesSettingsControllerProvider),
    isA<DevicesSettingsLoaded>(),
  );

  await notifier.renameDevice(
    client: client,
    deviceId: 'QBUAZIFURK',
    displayName: 'New name',
  );

  final state = container.read(devicesSettingsControllerProvider);
  expect(
    state,
    isA<DevicesSettingsLoaded>(),
    reason:
        'a soft-reload failure after a successful rename must not blank the '
        'list into an error state',
  );
  expect(
    (state as DevicesSettingsLoaded).devices.single.displayName,
    'New name',
    reason:
        'a successful updateDevice must keep the new name even when the '
        'follow-up fetch fails',
  );
}

Future<void> _initialLoadFailureSetsErrorState(_) async {
  final container = _container(_FakeFetchDevicesUseCase([_failure()]));
  final notifier = container.read(devicesSettingsControllerProvider.notifier);

  await notifier.loadUserDevices();

  expect(
    container.read(devicesSettingsControllerProvider),
    isA<DevicesSettingsError>().having(
      (state) => state.exception,
      'exception',
      isA<FetchDevicesException>(),
    ),
  );
}

Future<void> _noDevicesLoadsAnEmptyList(_) async {
  final container = _container(_FakeFetchDevicesUseCase([_success([])]));
  final notifier = container.read(devicesSettingsControllerProvider.notifier);

  await notifier.loadUserDevices();

  expect(
    container.read(devicesSettingsControllerProvider),
    const DevicesSettingsState.loaded(devices: []),
  );
}

Future<void> _disposeWhileFetchingLeavesStateUntouched(_) async {
  final gate = Completer<List<Device>>();
  final container = _container(_FakeFetchDevicesUseCase([_pending(gate)]));
  final notifier = container.read(devicesSettingsControllerProvider.notifier);

  final load = notifier.loadUserDevices();
  container.dispose();
  gate.complete([_androidDevice]);

  await expectLater(load, completes);
}

class _KeysClient extends Fake implements Client {
  _KeysClient({this.failing = false, this.updateDeviceGate});

  final bool failing;
  final Completer<void>? updateDeviceGate;

  @override
  Future<void> updateUserDeviceKeys({Set<String>? additionalUsers}) async {
    if (failing) throw Exception('network error');
  }

  @override
  Future<void> updateDevice(String deviceId, {String? displayName}) async {
    await updateDeviceGate?.future;
  }
}

Future<void> _disposeWhileRenamingLeavesStateUntouched(_) async {
  final container = _container(
    _FakeFetchDevicesUseCase([
      _success([_androidDevice]),
    ]),
  );
  final notifier = container.read(devicesSettingsControllerProvider.notifier);
  await notifier.loadUserDevices();
  final gate = Completer<void>();

  final rename = notifier.renameDevice(
    client: _KeysClient(updateDeviceGate: gate),
    deviceId: 'QBUAZIFURK',
    displayName: 'New name',
  );
  container.dispose();
  gate.complete();

  await expectLater(rename, completes);
}

Future<int> _keysRevisionAfterSync({required bool failing}) async {
  final container = _container(
    _FakeFetchDevicesUseCase([
      _success([_androidDevice]),
    ]),
  );
  final notifier = container.read(devicesSettingsControllerProvider.notifier);
  final client = _KeysClient(failing: failing);
  await notifier.loadUserDevices();

  await notifier.syncDeviceKeys(client);

  final state = container.read(devicesSettingsControllerProvider);
  return (state as DevicesSettingsLoaded).keysRevision;
}

void main() {
  test(
    'soft reload failure after renameDevice preserves the loaded devices '
    '(does not blank the list into an error state)',
    () => _softReloadFailurePreservesLoadedDevices(null),
  );

  test(
    'initial load failure surfaces an error state with the fetch exception',
    () => _initialLoadFailureSetsErrorState(null),
  );

  test(
    'no devices on the server loads an empty list',
    () => _noDevicesLoadsAnEmptyList(null),
  );

  test(
    'disposing the controller while the devices load does not throw',
    () => _disposeWhileFetchingLeavesStateUntouched(null),
  );

  test(
    'disposing the controller while a rename is in flight does not throw',
    () => _disposeWhileRenamingLeavesStateUntouched(null),
  );

  test(
    'syncDeviceKeys rebuilds the rows once the device keys are refetched',
    () async => expect(await _keysRevisionAfterSync(failing: false), 1),
  );

  test(
    'syncDeviceKeys keeps the list as it is when the refetch fails',
    () async => expect(await _keysRevisionAfterSync(failing: true), 0),
  );
}
