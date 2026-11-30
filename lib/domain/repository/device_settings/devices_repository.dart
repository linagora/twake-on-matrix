abstract interface class DevicesRepository<T> {
  Future<List<T>> fetchDevices();
}
