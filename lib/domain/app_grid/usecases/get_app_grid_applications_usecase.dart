import 'package:twake_chat/domain/app_grid/exceptions/get_app_grid_applications_exception.dart';
import 'package:twake_chat/domain/model/app_grid/linagora_applications.dart';
import 'package:twake_chat/domain/repository/app_grid/app_grid_repository.dart';

class GetAppGridApplicationsUseCase {
  const GetAppGridApplicationsUseCase(this._repository);

  final AppGridRepository _repository;

  Future<LinagoraApplications> execute() async {
    try {
      return await _repository.getApplications();
    } catch (e, s) {
      Error.throwWithStackTrace(GetAppGridApplicationsException(e), s);
    }
  }
}
