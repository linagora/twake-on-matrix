import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/repository/device_settings/devices_repository.provider.dart';
import 'package:twake_chat/domain/device_settings/usecases/rename_device_usecase.dart';

part 'rename_device_usecase.provider.g.dart';

@riverpod
RenameDeviceUseCase renameDeviceUseCase(Ref ref) =>
    RenameDeviceUseCase(ref.watch(devicesRepositoryProvider));
