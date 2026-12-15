import 'package:twake_chat/domain/app_update/entities/installed_app.dart';
import 'package:twake_chat/domain/app_update/entities/store_release.dart';

abstract class AppUpdateRepository {
  Future<InstalledApp> installedApp();

  /// Null when the store has no answer. Throws when the lookup fails.
  Future<StoreRelease?> storeRelease();

  /// False when the server of the account turned the forced update off.
  Future<bool> isForcedUpdateOn();

  Future<void> openStore();
}
