import 'package:collection/collection.dart';
import 'package:twake_chat/domain/device_settings/exceptions/device_settings_exception.dart';
import 'package:twake_chat/domain/device_settings/usecases/delete_devices_usecase.provider.dart';
import 'package:twake_chat/domain/device_settings/usecases/fetch_devices_usecase.provider.dart';
import 'package:twake_chat/domain/device_settings/usecases/rename_device_usecase.provider.dart';
import 'package:twake_chat/pages/device_settings/device_settings_state.dart';
import 'package:matrix/matrix.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'device_settings_controller.g.dart';

@riverpod
class DevicesSettingsController extends _$DevicesSettingsController {
  Future<void>? _loadInFlight;

  @override
  DevicesSettingsState build() {
    return const DevicesSettingsState.initial();
  }

  bool _isOwnDevice(Device userDevice, Client client) =>
      userDevice.deviceId == client.deviceID;

  List<Device>? get _devices => switch (state) {
    DevicesSettingsLoaded(:final devices) => devices,
    DevicesSettingsDeletingDevices(:final devices) => devices,
    _ => null,
  };

  VerificationBannerVisibility get _bannerVisibility => switch (state) {
    DevicesSettingsLoaded(:final bannerVisibility) => bannerVisibility,
    DevicesSettingsDeletingDevices(:final bannerVisibility) => bannerVisibility,
    _ => VerificationBannerVisibility.shown,
  };

  int get _keysRevision => switch (state) {
    DevicesSettingsLoaded(:final keysRevision) => keysRevision,
    DevicesSettingsDeletingDevices(:final keysRevision) => keysRevision,
    _ => 0,
  };

  void _transition({
    List<Device>? devices,
    VerificationBannerVisibility? bannerVisibility,
    int? keysRevision,
    bool deleting = false,
  }) {
    final resolvedDevices = devices ?? _devices;
    if (resolvedDevices == null) return;
    final resolvedBannerVisibility = bannerVisibility ?? _bannerVisibility;
    final resolvedKeysRevision = keysRevision ?? _keysRevision;
    if (deleting) {
      state = DevicesSettingsState.deletingDevices(
        devices: resolvedDevices,
        bannerVisibility: resolvedBannerVisibility,
        keysRevision: resolvedKeysRevision,
      );
    } else {
      state = DevicesSettingsState.loaded(
        devices: resolvedDevices,
        bannerVisibility: resolvedBannerVisibility,
        keysRevision: resolvedKeysRevision,
      );
    }
  }

  Device? thisDevice(Client client) =>
      _devices?.firstWhereOrNull((d) => _isOwnDevice(d, client));

  List<Device> notThisDevice(Client client) => List<Device>.from(_devices ?? [])
    ..removeWhere((d) => _isOwnDevice(d, client))
    ..sort((a, b) => (b.lastSeenTs ?? 0).compareTo(a.lastSeenTs ?? 0));

  bool showVerificationBanner(Client client) {
    final devices = _devices;
    if (devices == null) return false;
    if (_bannerVisibility == VerificationBannerVisibility.dismissed) {
      return false;
    }
    if (devices.isEmpty) return false;
    final deviceKeys = client.userDeviceKeys[client.userID]?.deviceKeys;
    return devices.any(
      (device) => deviceKeys?[device.deviceId]?.encryptToDevice == false,
    );
  }

  void dismissVerificationBanner() {
    _transition(bannerVisibility: VerificationBannerVisibility.dismissed);
  }

  Future<void> loadUserDevices() {
    if (_devices != null) return Future.value();
    return _loadInFlight ??= _loadUserDevices().whenComplete(() {
      _loadInFlight = null;
    });
  }

  Future<void> _loadUserDevices({bool preserveStateOnFailure = false}) async {
    final fetchDevices = ref.read(fetchDevicesUseCaseProvider);
    try {
      final devices = await fetchDevices.execute();
      if (!ref.mounted) return;
      state = DevicesSettingsState.loaded(devices: devices);
    } on DeviceSettingsException catch (e, s) {
      Logs().e('DevicesSettingsController::_loadUserDevices', e, s);
      if (!ref.mounted || preserveStateOnFailure) return;
      state = DevicesSettingsState.error(exception: e);
    }
  }

  Future<void> reload() {
    state = const DevicesSettingsState.initial();
    return _loadInFlight ??= _loadUserDevices().whenComplete(() {
      _loadInFlight = null;
    });
  }

  Future<void> _softReload() {
    return _loadInFlight ??= _loadUserDevices(preserveStateOnFailure: true)
        .whenComplete(() {
          _loadInFlight = null;
        });
  }

  Future<void> renameDevice({
    required String deviceId,
    required String displayName,
  }) async {
    await ref
        .read(renameDeviceUseCaseProvider)
        .execute(deviceId: deviceId, displayName: displayName);
    if (!ref.mounted) return;
    // Keep the new name if soft-reload fails with preserveStateOnFailure.
    _applyLocalDisplayName(deviceId, displayName);
    await _softReload();
  }

  void _applyLocalDisplayName(String deviceId, String displayName) {
    final devices = _devices;
    if (devices == null) return;
    _transition(
      devices: [
        for (final device in devices)
          if (device.deviceId == deviceId)
            Device(
              deviceId: device.deviceId,
              displayName: displayName,
              lastSeenIp: device.lastSeenIp,
              lastSeenTs: device.lastSeenTs,
            )
          else
            device,
      ],
    );
  }

  Future<void> deleteDevices(List<String> deviceIds) async {
    final deleteDevices = ref.read(deleteDevicesUseCaseProvider);
    _transition(deleting: true);
    try {
      await deleteDevices.execute(deviceIds);
      if (!ref.mounted) return;
      _removeDevices(deviceIds);
    } on DeleteDevicesException catch (e, s) {
      Logs().w('DevicesSettingsController::deleteDevices', e, s);
    } finally {
      if (ref.mounted && state is DevicesSettingsDeletingDevices) _transition();
    }
  }

  void _removeDevices(List<String> deviceIds) {
    final devices = _devices;
    if (devices == null) return;
    final idsToRemove = deviceIds.toSet();
    _transition(
      devices: devices.where((d) => !idsToRemove.contains(d.deviceId)).toList(),
    );
  }

  void refreshDeviceKeys() {
    if (_devices == null) return;
    _transition(keysRevision: _keysRevision + 1);
  }

  /// Device keys may be outdated locally when the list is drawn: refetch them,
  /// then rebuild the rows.
  Future<void> syncDeviceKeys(Client client) async {
    try {
      await client.updateUserDeviceKeys();
    } catch (e, s) {
      Logs().w('Unable to refresh the device keys', e, s);
      return;
    }
    if (ref.mounted) refreshDeviceKeys();
  }
}
