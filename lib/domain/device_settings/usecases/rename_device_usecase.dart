import 'package:twake_chat/domain/device_settings/exceptions/device_settings_exception.dart';
import 'package:twake_chat/domain/repository/device_settings/devices_repository.dart';

class RenameDeviceUseCase {
  const RenameDeviceUseCase(this._repository);

  final DevicesRepository<Object?> _repository;

  Future<void> execute({
    required String deviceId,
    required String displayName,
  }) async {
    try {
      await _repository.renameDevice(deviceId, displayName);
    } on Exception catch (e, s) {
      Error.throwWithStackTrace(RenameDeviceException(e), s);
    }
  }
}
