import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/datasource/activity/activity_mentions_datasource.dart';
import 'package:twake_chat/data/datasource_impl/activity/activity_mentions_datasource_impl.dart';
import 'package:twake_chat/providers/active_matrix_client_provider.dart';
import 'package:twake_chat/utils/thread_unread/thread_unread_store.provider.dart';

part 'activity_mentions_datasource.provider.g.dart';

@riverpod
ActivityMentionsDatasource activityMentionsDatasource(Ref ref) {
  final client = ref.watch(activeMatrixClientProvider);
  return ActivityMentionsDatasourceImpl(
    client,
    threadUnread: ref.watch(threadUnreadStoreProvider(client)),
  );
}
