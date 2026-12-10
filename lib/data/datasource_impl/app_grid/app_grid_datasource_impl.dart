import 'package:matrix/matrix.dart';
import 'package:twake_chat/config/app_config.dart';
import 'package:twake_chat/config/app_grid_config/app_config_loader.dart';
import 'package:twake_chat/data/datasource/app_grid/app_grid_datasource.dart';
import 'package:twake_chat/domain/model/app_grid/app_grid_configuration_parser.dart';
import 'package:twake_chat/domain/model/app_grid/linagora_applications.dart';

final class AppGridDatasourceImpl implements AppGridDatasource {
  const AppGridDatasourceImpl(this._appConfigLoader);

  final AppConfigLoader _appConfigLoader;

  @override
  Future<LinagoraApplications> getApplications() async {
    try {
      return await _appConfigLoader.load<LinagoraApplications>(
        AppConfig.appGridConfigurationPath,
        AppGridConfigurationParser(),
      );
    } on Exception catch (e, s) {
      Logs().e('AppGridDatasourceImpl::getApplications() failed', e, s);
      rethrow;
    }
  }
}
