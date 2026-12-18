import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/presence/repositories/own_status_repository_impl.provider.dart';
import 'package:twake_chat/providers/active_user_id_provider.dart';

part 'do_not_disturb_provider.g.dart';

@Riverpod(keepAlive: true)
Stream<bool> activeDoNotDisturb(Ref ref) {
  final userId = ref.watch(activeUserIdProvider);
  if (userId == null) return Stream.value(false);
  return ref.watch(ownStatusRepositoryProvider(userId)).watchDoNotDisturb();
}
