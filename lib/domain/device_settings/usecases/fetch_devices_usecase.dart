import 'package:twake_chat/domain/device_settings/exceptions/device_settings_exception.dart';
import 'package:twake_chat/domain/repository/device_settings/devices_repository.dart';

class FetchDevicesUseCase<T> {
  const FetchDevicesUseCase(this._repository);

  final DevicesRepository<T> _repository;

  Future<List<T>> execute() async {
    try {
      return await _repository.fetchDevices();
    } on Exception catch (e, s) {
      Error.throwWithStackTrace(FetchDevicesException(e), s);
    }
  }
}
