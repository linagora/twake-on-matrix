import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/app_update/datasources_impl/forced_update_switch.provider.dart';
import 'package:twake_chat/data/app_update/datasources_impl/store_version_datasource_impl.provider.dart';
import 'package:twake_chat/data/app_update/repositories/app_update_repository_impl.dart';
import 'package:twake_chat/domain/app_update/repositories/app_update_repository.dart';

part 'app_update_repository_impl.provider.g.dart';

@Riverpod(keepAlive: true)
AppUpdateRepository appUpdateRepository(Ref ref) => AppUpdateRepositoryImpl(
  ref.watch(storeVersionDatasourceProvider),
  ref.watch(forcedUpdateSwitchProvider),
);
