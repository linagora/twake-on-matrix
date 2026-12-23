import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/presence/repositories/own_status_repository_impl.provider.dart';
import 'package:twake_chat/domain/account/entities/accounts_state.dart';
import 'package:twake_chat/providers/accounts_provider.dart';
import 'package:twake_chat/providers/active_user_id_provider.dart';

part 'do_not_disturb_provider.g.dart';

@Riverpod(keepAlive: true)
Stream<bool> activeDoNotDisturb(Ref ref) {
  final userId = ref.watch(activeUserIdProvider);
  if (userId == null) {
    final isSwitching = ref.watch(
      accountsProvider.select((state) => state is Switching),
    );
    return Stream.value(isSwitching);
  }
  return ref.watch(ownStatusRepositoryProvider(userId)).watchDoNotDisturb();
}
