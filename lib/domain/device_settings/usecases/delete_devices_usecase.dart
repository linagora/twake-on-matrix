import 'package:twake_chat/domain/device_settings/exceptions/device_settings_exception.dart';
import 'package:twake_chat/domain/repository/device_settings/devices_repository.dart';

class DeleteDevicesUseCase {
  const DeleteDevicesUseCase(this._repository);

  final DevicesRepository<Object?> _repository;

  Future<void> execute(List<String> deviceIds) async {
    try {
      await _repository.deleteDevices(deviceIds);
    } on Exception catch (e, s) {
      Error.throwWithStackTrace(DeleteDevicesException(e), s);
    }
  }
}
