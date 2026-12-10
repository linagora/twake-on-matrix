import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/repository/app_grid/app_grid_repository.provider.dart';
import 'package:twake_chat/domain/app_grid/usecases/get_app_grid_applications_usecase.dart';

part 'get_app_grid_applications_usecase.provider.g.dart';

@riverpod
GetAppGridApplicationsUseCase getAppGridApplicationsUseCase(Ref ref) =>
    GetAppGridApplicationsUseCase(ref.watch(appGridRepositoryProvider));
