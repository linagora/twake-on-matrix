import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/domain/app_grid/usecases/get_app_grid_applications_usecase.provider.dart';
import 'package:twake_chat/domain/model/app_grid/linagora_applications.dart';

part 'app_grid_applications_provider.g.dart';

@riverpod
Future<LinagoraApplications> appGridApplications(Ref ref) =>
    ref.watch(getAppGridApplicationsUseCaseProvider).execute();
