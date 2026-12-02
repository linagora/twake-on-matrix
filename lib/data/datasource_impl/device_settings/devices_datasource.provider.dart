import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/datasource/device_settings/devices_datasource.dart';
import 'package:twake_chat/data/datasource_impl/device_settings/devices_datasource_impl.dart';
import 'package:twake_chat/providers/matrix_client_provider.dart';

part 'devices_datasource.provider.g.dart';

@riverpod
DevicesDatasource devicesDatasource(Ref ref) =>
    DevicesDatasourceImpl(ref.watch(matrixClientProvider));
