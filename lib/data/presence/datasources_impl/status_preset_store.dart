import 'package:matrix/matrix.dart' show Logs;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:twake_chat/domain/presence/entities/status_preset.dart';
import 'package:twake_chat/domain/presence/exceptions/own_status_exception.dart';

extension type const StatusPresetOwner(String userId) {}

class StatusPresetStore {
  const StatusPresetStore();

  static const _keyPrefix = 'chat.twake.status_preset.';

  Future<StatusPreset> read(StatusPresetOwner owner) async {
    try {
      final store = await SharedPreferences.getInstance();
      return _presetOf(store.get('$_keyPrefix${owner.userId}'));
    } on Exception catch (e, s) {
      Logs().w('Failed to read the status preset', e, s);
      return StatusPreset.available;
    }
  }

  StatusPreset _presetOf(Object? stored) {
    final preset = StatusPreset.values.asNameMap()[stored];
    if (preset == null && stored != null) {
      Logs().w('Read an unreadable status preset as Available');
    }
    return preset ?? StatusPreset.available;
  }

  Future<void> save(StatusPresetOwner owner, StatusPreset preset) async {
    final bool isSaved;
    try {
      final store = await SharedPreferences.getInstance();
      isSaved = await _replace(
        store,
        '$_keyPrefix${owner.userId}',
        preset.name,
      );
    } on Exception catch (e) {
      Logs().w('Failed to save the status preset', e);
      throw OwnStatusSaveException(e);
    }
    if (isSaved) return;
    Logs().w('The disk refused the status preset');
    throw const OwnStatusSaveException('refused');
  }

  Future<bool> _replace(
    SharedPreferences store,
    String key,
    String name,
  ) async {
    final kept = store.get(key);
    var isSaved = false;
    try {
      return isSaved = await store.setString(key, name);
    } finally {
      if (!isSaved) await _putBack(store, key, kept);
    }
  }

  Future<void> _putBack(
    SharedPreferences store,
    String key,
    Object? kept,
  ) async {
    try {
      await (kept is String ? store.setString(key, kept) : store.remove(key));
    } on Exception catch (e) {
      Logs().w('Failed to put the status preset back', e);
    }
  }
}
