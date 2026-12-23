import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/assistant_consent/models/room_assistant_consent_reader.provider.dart';
import 'package:twake_chat/data/datasource/spaces/space_datasource.dart';
import 'package:twake_chat/data/datasource_impl/spaces/space_datasource_impl.dart';
import 'package:twake_chat/providers/active_matrix_client_provider.dart';
import 'package:twake_chat/providers/archived_rooms_keeper_provider.dart';
import 'package:twake_chat/utils/thread_unread/thread_unread_store.provider.dart';

part 'space_datasource.provider.g.dart';

@riverpod
SpaceDatasource spaceDatasource(Ref ref) {
  final client = ref.watch(activeMatrixClientProvider);
  return SpaceDatasourceImpl(
    client,
    threadUnread: ref.watch(threadUnreadStoreProvider(client)),
    assistantConsent: ref.watch(roomAssistantConsentReaderProvider),
    onForgotten: ref.watch(archivedRoomsKeeperProvider).dropForgotten,
  );
}
