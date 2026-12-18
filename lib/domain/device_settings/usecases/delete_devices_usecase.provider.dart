import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/repository/device_settings/devices_repository.provider.dart';
import 'package:twake_chat/domain/device_settings/usecases/delete_devices_usecase.dart';

part 'delete_devices_usecase.provider.g.dart';

@riverpod
DeleteDevicesUseCase deleteDevicesUseCase(Ref ref) =>
    DeleteDevicesUseCase(ref.watch(devicesRepositoryProvider));
