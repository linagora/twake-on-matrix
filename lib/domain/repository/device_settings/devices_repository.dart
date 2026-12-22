abstract interface class DevicesRepository<T> {
  Future<List<T>> fetchDevices();

  Future<void> renameDevice(String deviceId, String displayName);

  Future<void> deleteDevices(List<String> deviceIds);
}
