sealed class DeviceSettingsException implements Exception {
  const DeviceSettingsException(this.cause);

  final Object cause;
}

class FetchDevicesException extends DeviceSettingsException {
  const FetchDevicesException(super.cause);

  @override
  String toString() => 'FetchDevicesException: $cause';
}
