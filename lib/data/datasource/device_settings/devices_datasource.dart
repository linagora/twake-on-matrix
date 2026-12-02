import 'package:matrix/matrix.dart' show Device;

abstract interface class DevicesDatasource {
  Future<List<Device>> fetchDevices();
}
