import 'package:twake_chat/domain/app_update/entities/installed_app.dart';
import 'package:twake_chat/domain/app_update/entities/store_release.dart';

abstract class StoreVersionDatasource {
  Future<InstalledApp> installedApp();

  /// Null outside the mobile apps, or when the store has no answer.
  Future<StoreRelease?> storeRelease();

  Future<void> openStore();
}
