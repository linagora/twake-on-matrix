import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/domain/app_update/entities/store_update.dart';
import 'package:twake_chat/domain/app_update/usecases/check_forced_update_usecase.provider.dart';
import 'package:twake_chat/providers/active_matrix_client_provider.dart';

part 'forced_store_update.provider.g.dart';

/// A failed check never blocks: the repository has logged it.
@riverpod
Future<StoreUpdate?> forcedStoreUpdate(Ref ref) async {
  // The server of each account has its own switch.
  ref.watch(activeMatrixClientProvider);
  try {
    return await ref.watch(checkForcedUpdateUseCaseProvider).execute();
  } catch (_) {
    return null;
  }
}
