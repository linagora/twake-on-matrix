import 'package:matrix/matrix.dart' show Client, Device;
import 'package:twake_chat/data/datasource/device_settings/devices_datasource.dart';

class DevicesDatasourceImpl implements DevicesDatasource {
  const DevicesDatasourceImpl(this._client);

  final Client _client;

  @override
  Future<List<Device>> fetchDevices() async =>
      await _client.getDevices() ?? <Device>[];

  @override
  Future<void> renameDevice(String deviceId, String displayName) =>
      _client.updateDevice(deviceId, displayName: displayName);

  @override
  Future<void> deleteDevices(List<String> deviceIds) =>
      _client.uiaRequestBackground(
        (auth) => _client.deleteDevices(deviceIds, auth: auth),
      );
}
