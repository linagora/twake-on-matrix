sealed class DeviceSettingsException implements Exception {
  const DeviceSettingsException(this.cause);

  final Object cause;
}

class FetchDevicesException extends DeviceSettingsException {
  const FetchDevicesException(super.cause);

  @override
  String toString() => 'FetchDevicesException: $cause';
}

class RenameDeviceException extends DeviceSettingsException {
  const RenameDeviceException(super.cause);

  @override
  String toString() => 'RenameDeviceException: $cause';
}

class DeleteDevicesException extends DeviceSettingsException {
  const DeleteDevicesException(super.cause);

  @override
  String toString() => 'DeleteDevicesException: $cause';
}
