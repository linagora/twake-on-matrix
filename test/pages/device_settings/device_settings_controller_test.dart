import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';

import 'package:twake_chat/domain/device_settings/exceptions/device_settings_exception.dart';
import 'package:twake_chat/domain/device_settings/usecases/delete_devices_usecase.dart';
import 'package:twake_chat/domain/device_settings/usecases/delete_devices_usecase.provider.dart';
import 'package:twake_chat/domain/device_settings/usecases/fetch_devices_usecase.dart';
import 'package:twake_chat/domain/device_settings/usecases/fetch_devices_usecase.provider.dart';
import 'package:twake_chat/domain/device_settings/usecases/rename_device_usecase.dart';
import 'package:twake_chat/domain/device_settings/usecases/rename_device_usecase.provider.dart';
import 'package:twake_chat/pages/device_settings/device_settings_controller.dart';
import 'package:twake_chat/pages/device_settings/device_settings_state.dart';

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

class _FakeRenameDeviceUseCase extends Fake implements RenameDeviceUseCase {
  _FakeRenameDeviceUseCase({this.gate, this.failing = false});

  final Completer<void>? gate;
  final bool failing;

  @override
  Future<void> execute({
    required String deviceId,
    required String displayName,
  }) async {
    await gate?.future;
    if (failing) throw RenameDeviceException(Exception('network error'));
  }
}

class _FakeDeleteDevicesUseCase extends Fake implements DeleteDevicesUseCase {
  _FakeDeleteDevicesUseCase({this.gate, this.failing = false});

  final Completer<void>? gate;
  final bool failing;
  final deleted = <List<String>>[];

  @override
  Future<void> execute(List<String> deviceIds) async {
    await gate?.future;
    if (failing) {
      throw DeleteDevicesException(Exception('Request has been canceled'));
    }
    deleted.add(deviceIds);
  }
}

ProviderContainer _container(
  _FakeFetchDevicesUseCase useCase, {
  RenameDeviceUseCase? rename,
  DeleteDevicesUseCase? delete,
}) {
  return ProviderContainer.test(
    retry: (_, _) => null,
    overrides: [
      fetchDevicesUseCaseProvider.overrideWithValue(useCase),
      renameDeviceUseCaseProvider.overrideWithValue(
        rename ?? _FakeRenameDeviceUseCase(),
      ),
      deleteDevicesUseCaseProvider.overrideWithValue(
        delete ?? _FakeDeleteDevicesUseCase(),
      ),
    ],
  );
}

final _androidDevice = Device(deviceId: 'QBUAZIFURK', displayName: 'android');
final _iosDevice = Device(deviceId: 'IOSDEVICE', displayName: 'ios');

Future<void> _softReloadFailurePreservesLoadedDevices(_) async {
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

  await notifier.renameDevice(deviceId: 'QBUAZIFURK', displayName: 'New name');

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
        'a successful rename must keep the new name even when the '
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
  _KeysClient({this.failing = false});

  final bool failing;

  @override
  Future<void> updateUserDeviceKeys({Set<String>? additionalUsers}) async {
    if (failing) throw Exception('network error');
  }
}

Future<void> _disposeWhileRenamingLeavesStateUntouched(_) async {
  final gate = Completer<void>();
  final container = _container(
    _FakeFetchDevicesUseCase([
      _success([_androidDevice]),
    ]),
    rename: _FakeRenameDeviceUseCase(gate: gate),
  );
  final notifier = container.read(devicesSettingsControllerProvider.notifier);
  await notifier.loadUserDevices();

  final rename = notifier.renameDevice(
    deviceId: 'QBUAZIFURK',
    displayName: 'New name',
  );
  container.dispose();
  gate.complete();

  await expectLater(rename, completes);
}

Future<void> _renameFailureKeepsTheOldName(_) async {
  final container = _container(
    _FakeFetchDevicesUseCase([
      _success([_androidDevice]),
    ]),
    rename: _FakeRenameDeviceUseCase(failing: true),
  );
  final notifier = container.read(devicesSettingsControllerProvider.notifier);
  await notifier.loadUserDevices();

  await expectLater(
    notifier.renameDevice(deviceId: 'QBUAZIFURK', displayName: 'New name'),
    throwsA(isA<RenameDeviceException>()),
  );
  expect(
    container.read(devicesSettingsControllerProvider),
    DevicesSettingsState.loaded(devices: [_androidDevice]),
  );
}

Future<void> _deleteRemovesTheDevices(_) async {
  final delete = _FakeDeleteDevicesUseCase();
  final container = _container(
    _FakeFetchDevicesUseCase([
      _success([_androidDevice, _iosDevice]),
    ]),
    delete: delete,
  );
  final notifier = container.read(devicesSettingsControllerProvider.notifier);
  await notifier.loadUserDevices();

  await notifier.deleteDevices(['IOSDEVICE']);

  expect(delete.deleted, [
    ['IOSDEVICE'],
  ]);
  expect(
    container.read(devicesSettingsControllerProvider),
    DevicesSettingsState.loaded(devices: [_androidDevice]),
  );
}

Future<void> _deleteInFlightShowsDeleting(_) async {
  final gate = Completer<void>();
  final container = _container(
    _FakeFetchDevicesUseCase([
      _success([_androidDevice, _iosDevice]),
    ]),
    delete: _FakeDeleteDevicesUseCase(gate: gate),
  );
  final notifier = container.read(devicesSettingsControllerProvider.notifier);
  await notifier.loadUserDevices();

  final delete = notifier.deleteDevices(['IOSDEVICE']);

  expect(
    container.read(devicesSettingsControllerProvider),
    isA<DevicesSettingsDeletingDevices>(),
  );
  gate.complete();
  await delete;
}

Future<void> _deleteFailureKeepsTheDevices(_) async {
  final container = _container(
    _FakeFetchDevicesUseCase([
      _success([_androidDevice, _iosDevice]),
    ]),
    delete: _FakeDeleteDevicesUseCase(failing: true),
  );
  final notifier = container.read(devicesSettingsControllerProvider.notifier);
  await notifier.loadUserDevices();

  await notifier.deleteDevices(['IOSDEVICE']);

  expect(
    container.read(devicesSettingsControllerProvider),
    DevicesSettingsState.loaded(devices: [_androidDevice, _iosDevice]),
  );
}

Future<void> _disposeWhileDeletingLeavesStateUntouched(_) async {
  final gate = Completer<void>();
  final container = _container(
    _FakeFetchDevicesUseCase([
      _success([_androidDevice]),
    ]),
    delete: _FakeDeleteDevicesUseCase(gate: gate),
  );
  final notifier = container.read(devicesSettingsControllerProvider.notifier);
  await notifier.loadUserDevices();

  final delete = notifier.deleteDevices(['QBUAZIFURK']);
  container.dispose();
  gate.complete();

  await expectLater(delete, completes);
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
    'a failed rename throws and keeps the old name',
    () => _renameFailureKeepsTheOldName(null),
  );

  test(
    'deleting devices removes them from the list',
    () => _deleteRemovesTheDevices(null),
  );

  test(
    'the list is in the deleting state while the deletion is in flight',
    () => _deleteInFlightShowsDeleting(null),
  );

  test(
    'a failed or cancelled deletion keeps every device in the list',
    () => _deleteFailureKeepsTheDevices(null),
  );

  test(
    'disposing the controller while a deletion is in flight does not throw',
    () => _disposeWhileDeletingLeavesStateUntouched(null),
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
