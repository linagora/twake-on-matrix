import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/datasource_impl/app_grid/app_grid_datasource.provider.dart';
import 'package:twake_chat/data/repository/app_grid/app_grid_repository_impl.dart';
import 'package:twake_chat/domain/app_grid/repositories/app_grid_repository.dart';

part 'app_grid_repository.provider.g.dart';

@riverpod
AppGridRepository appGridRepository(Ref ref) =>
    AppGridRepositoryImpl(ref.watch(appGridDatasourceProvider));
