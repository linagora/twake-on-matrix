import 'package:matrix/matrix.dart' show Device;
import 'package:twake_chat/data/datasource/device_settings/devices_datasource.dart';
import 'package:twake_chat/domain/repository/device_settings/devices_repository.dart';

class DevicesRepositoryImpl implements DevicesRepository<Device> {
  const DevicesRepositoryImpl(this._datasource);

  final DevicesDatasource _datasource;

  @override
  Future<List<Device>> fetchDevices() => _datasource.fetchDevices();

  @override
  Future<void> renameDevice(String deviceId, String displayName) =>
      _datasource.renameDevice(deviceId, displayName);

  @override
  Future<void> deleteDevices(List<String> deviceIds) =>
      _datasource.deleteDevices(deviceIds);
}
