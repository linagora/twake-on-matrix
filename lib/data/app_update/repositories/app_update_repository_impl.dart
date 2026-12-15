import 'package:matrix/matrix.dart';
import 'package:twake_chat/data/app_update/datasources/forced_update_switch_datasource.dart';
import 'package:twake_chat/data/app_update/datasources/store_version_datasource.dart';
import 'package:twake_chat/domain/app_update/entities/installed_app.dart';
import 'package:twake_chat/domain/app_update/entities/store_release.dart';
import 'package:twake_chat/domain/app_update/repositories/app_update_repository.dart';

class AppUpdateRepositoryImpl implements AppUpdateRepository {
  const AppUpdateRepositoryImpl(this._datasource, this._switch);

  final StoreVersionDatasource _datasource;
  final ForcedUpdateSwitchDatasource _switch;

  @override
  Future<InstalledApp> installedApp() =>
      _logged('installedApp', _datasource.installedApp);

  @override
  Future<StoreRelease?> storeRelease() =>
      _logged('storeRelease', _datasource.storeRelease);

  @override
  Future<bool> isForcedUpdateOn() => _logged('isForcedUpdateOn', _switch.isOn);

  @override
  Future<void> openStore() => _logged('openStore', _datasource.openStore);

  Future<T> _logged<T>(String what, Future<T> Function() run) async {
    try {
      return await run();
    } catch (error, stackTrace) {
      Logs().w('AppUpdateRepository::$what', error, stackTrace);
      rethrow;
    }
  }
}
