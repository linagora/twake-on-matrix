import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/app_update/repositories/app_update_repository_impl.provider.dart';
import 'package:twake_chat/domain/app_update/usecases/check_forced_update_usecase.dart';

part 'check_forced_update_usecase.provider.g.dart';

/// Kept alive: it remembers when the store was asked.
@Riverpod(keepAlive: true)
CheckForcedUpdateUseCase checkForcedUpdateUseCase(Ref ref) =>
    CheckForcedUpdateUseCase(ref.watch(appUpdateRepositoryProvider));
