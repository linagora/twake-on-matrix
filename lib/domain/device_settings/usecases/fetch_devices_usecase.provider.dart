import 'package:matrix/matrix.dart' show Device;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/repository/device_settings/devices_repository.provider.dart';
import 'package:twake_chat/domain/device_settings/usecases/fetch_devices_usecase.dart';

part 'fetch_devices_usecase.provider.g.dart';

@riverpod
FetchDevicesUseCase<Device> fetchDevicesUseCase(Ref ref) =>
    FetchDevicesUseCase(ref.watch(devicesRepositoryProvider));
