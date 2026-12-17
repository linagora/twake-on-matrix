import 'package:matrix/matrix.dart' show Device;

abstract interface class DevicesDatasource {
  Future<List<Device>> fetchDevices();

  Future<void> renameDevice(String deviceId, String displayName);

  Future<void> deleteDevices(List<String> deviceIds);
}
