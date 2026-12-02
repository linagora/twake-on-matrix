import 'package:matrix/matrix.dart' show Device;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/datasource_impl/device_settings/devices_datasource.provider.dart';
import 'package:twake_chat/data/repository/device_settings/devices_repository_impl.dart';
import 'package:twake_chat/domain/repository/device_settings/devices_repository.dart';

part 'devices_repository.provider.g.dart';

@riverpod
DevicesRepository<Device> devicesRepository(Ref ref) =>
    DevicesRepositoryImpl(ref.watch(devicesDatasourceProvider));
