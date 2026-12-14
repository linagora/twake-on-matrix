import 'package:twake_chat/domain/app_update/entities/installed_app.dart';
import 'package:twake_chat/domain/app_update/entities/store_release.dart';
import 'package:twake_chat/domain/app_update/entities/store_update.dart';
import 'package:twake_chat/domain/app_update/forced_update.dart';
import 'package:twake_chat/domain/app_update/repositories/app_update_repository.dart';

/// The update the user must install, or null. Asks the store at most once an
/// hour; a lookup that failed or had no answer is not remembered. The switch of
/// the server is read each time an update would block.
class CheckForcedUpdateUseCase {
  CheckForcedUpdateUseCase(
    this._repository, {
    DateTime Function() now = DateTime.now,
  }) : _now = now;

  static const _storeCheckEvery = Duration(hours: 1);

  final AppUpdateRepository _repository;
  final DateTime Function() _now;

  DateTime? _checkedAt;
  StoreUpdate? _update;

  /// The lookup in progress: the calls made meanwhile wait for the same one.
  Future<StoreUpdate?>? _lookup;

  Future<StoreUpdate?> execute() async {
    final update = await _storeUpdate();
    if (update == null) return null;
    return await _repository.isForcedUpdateOn() ? update : null;
  }

  Future<StoreUpdate?> _storeUpdate() async {
    final checkedAt = _checkedAt;
    if (checkedAt != null && _now().difference(checkedAt) < _storeCheckEvery) {
      return _update;
    }
    return _lookup ??= _askStore().whenComplete(() => _lookup = null);
  }

  Future<StoreUpdate?> _askStore() async {
    final app = await _repository.installedApp();
    if (!app.isFromStore) return null;
    final release = await _repository.storeRelease();
    if (release == null) return null;
    _update = _forcedBy(app, release);
    _checkedAt = _now();
    return _update;
  }

  StoreUpdate? _forcedBy(InstalledApp app, StoreRelease release) {
    if (!isUpdateForced(installed: app.version, store: release.version)) {
      return null;
    }
    if (_osTooOld(app.osVersion, release.minimumOsVersion)) return null;
    return StoreUpdate(
      version: release.version,
      openStore: _repository.openStore,
    );
  }
}

/// True when [device] is below [minimum]; an unreadable version never blocks.
bool _osTooOld(String device, String? minimum) {
  if (minimum == null) return false;
  final have = _numbers(device);
  final need = _numbers(minimum);
  if (have == null || need == null) return true;
  for (var i = 0; i < have.length || i < need.length; i++) {
    final a = i < have.length ? have[i] : 0;
    final b = i < need.length ? need[i] : 0;
    if (a != b) return a < b;
  }
  return false;
}

List<int>? _numbers(String version) {
  final parts = version.split('.').map(int.tryParse).toList();
  return parts.contains(null) ? null : parts.cast<int>();
}
