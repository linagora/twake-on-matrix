import 'package:twake_chat/domain/app_update/entities/installed_app.dart';
import 'package:twake_chat/domain/app_update/entities/store_release.dart';
import 'package:twake_chat/domain/app_update/repositories/app_update_repository.dart';

class FakeAppUpdateRepository implements AppUpdateRepository {
  FakeAppUpdateRepository({
    this.installed = const InstalledApp(
      version: '3.0.0',
      osVersion: '17.0',
      isFromStore: true,
    ),
    this.release = const StoreRelease(version: '3.1.0'),
  });

  InstalledApp installed;

  /// What the store lookup gives, null when the store has no answer.
  StoreRelease? release;

  /// What the server switch says: false when the server turned it off.
  bool isOn = true;

  /// Thrown by the store lookup when set.
  Object? lookupError;

  var lookups = 0;
  var opened = 0;
  var switchReads = 0;

  @override
  Future<InstalledApp> installedApp() async => installed;

  @override
  Future<StoreRelease?> storeRelease() async {
    lookups++;
    final error = lookupError;
    if (error != null) throw error;
    return release;
  }

  @override
  Future<bool> isForcedUpdateOn() async {
    switchReads++;
    return isOn;
  }

  @override
  Future<void> openStore() async => opened++;
}
