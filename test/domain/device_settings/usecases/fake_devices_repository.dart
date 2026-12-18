import 'package:twake_chat/domain/repository/device_settings/devices_repository.dart';

class FakeDevicesRepository implements DevicesRepository<String> {
  FakeDevicesRepository({this.error});

  final Exception? error;
  final renamed = <(String, String)>[];
  final deleted = <List<String>>[];

  @override
  Future<List<String>> fetchDevices() async => [];

  @override
  Future<void> renameDevice(String deviceId, String displayName) async {
    if (error case final error?) throw error;
    renamed.add((deviceId, displayName));
  }

  @override
  Future<void> deleteDevices(List<String> deviceIds) async {
    if (error case final error?) throw error;
    deleted.add(deviceIds);
  }
}
