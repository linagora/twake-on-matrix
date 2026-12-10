import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/domain/private_receipts/usecases/set_private_receipts_usecase.provider.dart';
import 'package:twake_chat/domain/private_receipts/usecases/watch_private_receipts_usecase.provider.dart';
import 'package:twake_chat/pages/settings_dashboard/settings_security/states/private_receipts_state.dart';

part 'private_receipts_controller.g.dart';

@riverpod
class PrivateReceiptsController extends _$PrivateReceiptsController {
  bool? _stored;
  int _generation = 0;
  int _storedCount = 0;

  @override
  PrivateReceiptsState build() {
    _generation++;
    _stored = null;
    final subscription = ref
        .watch(watchPrivateReceiptsUseCaseProvider)
        .execute()
        .listen(_onStored);
    ref.onDispose(subscription.cancel);
    return const PrivateReceiptsState();
  }

  void _onStored(bool enabled) {
    _stored = enabled;
    _storedCount++;
    if (!state.saving) state = PrivateReceiptsState(enabled: enabled);
  }

  Future<void> save({required bool enabled}) async {
    if (!state.canChange) return;
    final setPrivateReceipts = ref.read(setPrivateReceiptsUseCaseProvider);
    final generation = _generation;
    final storedCount = _storedCount;
    state = PrivateReceiptsState(enabled: enabled, saving: true);
    try {
      await setPrivateReceipts.execute(enabled: enabled);
      if (generation == _generation && storedCount == _storedCount) {
        _stored = enabled;
      }
    } finally {
      if (ref.mounted && generation == _generation) {
        state = PrivateReceiptsState(enabled: _stored);
      }
    }
  }
}
