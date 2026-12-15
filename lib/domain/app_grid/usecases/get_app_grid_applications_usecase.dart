import 'package:twake_chat/domain/app_grid/exceptions/app_grid_exception.dart';
import 'package:twake_chat/domain/model/app_grid/linagora_applications.dart';
import 'package:twake_chat/domain/app_grid/repositories/app_grid_repository.dart';

final class GetAppGridApplicationsUseCase {
  const GetAppGridApplicationsUseCase(this._repository);

  final AppGridRepository _repository;

  Future<LinagoraApplications> execute() async {
    try {
      return await _repository.getApplications();
    } on Exception catch (e, s) {
      Error.throwWithStackTrace(GetAppGridApplicationsException(e), s);
    }
  }
}
