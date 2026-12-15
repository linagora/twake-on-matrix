import 'package:twake_chat/data/datasource/app_grid/app_grid_datasource.dart';
import 'package:twake_chat/domain/model/app_grid/linagora_applications.dart';
import 'package:twake_chat/domain/app_grid/repositories/app_grid_repository.dart';

final class AppGridRepositoryImpl implements AppGridRepository {
  const AppGridRepositoryImpl(this._datasource);

  final AppGridDatasource _datasource;

  @override
  Future<LinagoraApplications> getApplications() =>
      _datasource.getApplications();
}
