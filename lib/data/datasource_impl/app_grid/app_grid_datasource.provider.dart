import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/config/app_grid_config/app_config_loader.dart';
import 'package:twake_chat/data/datasource/app_grid/app_grid_datasource.dart';
import 'package:twake_chat/data/datasource_impl/app_grid/app_grid_datasource_impl.dart';

part 'app_grid_datasource.provider.g.dart';

@riverpod
AppGridDatasource appGridDatasource(Ref ref) =>
    AppGridDatasourceImpl(AppConfigLoader());
