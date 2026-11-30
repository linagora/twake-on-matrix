import 'package:matrix/matrix.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/utils/famedlysdk_store.dart';
import 'package:twake_chat/utils/famedlysdk_store.provider.dart';

part 'settings_flag_controller.g.dart';

@riverpod
class SettingsFlagController extends _$SettingsFlagController {
  Future<void> _writes = Future.value();

  @override
  Future<bool> build(String storeKey, bool defaultValue) =>
      ref.watch(storeProvider).getItemBool(storeKey, defaultValue);

  Future<bool> set(bool value) {
    final store = ref.read(storeProvider);
    final run = _writes.then((_) => _write(store, value));
    _writes = run.then((_) {}, onError: (_) {});
    return run;
  }

  Future<bool> _write(Store store, bool value) async {
    final previous = ref.mounted
        ? await future.onError((_, _) => defaultValue)
        : defaultValue;
    if (ref.mounted) state = AsyncData(value);
    try {
      await store.setItemBool(storeKey, value);
      return value;
    } on Exception catch (exception, stackTrace) {
      Logs().w('SettingsFlagController::set', exception, stackTrace);
      if (ref.mounted) state = AsyncData(previous);
      return previous;
    }
  }
}
